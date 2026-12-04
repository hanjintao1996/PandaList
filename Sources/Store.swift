import Foundation
import SwiftUI
import AppKit

// MARK: - 数据仓库

final class TaskStore: ObservableObject {

    // 数据
    @Published var tasks: [TodoTask] = [] { didSet { scheduleSave() } }
    @Published var lists: [TaskList] = [] { didSet { scheduleSave() } }
    @Published var anniversaries: [Anniversary] = [] { didSet { scheduleSave() } }

    // 界面状态
    @Published var selection: SidebarSelection = .matrix
    @Published var selectedTaskID: UUID?
    @Published var searchText: String = ""
    @Published var sortMode: SortMode = .dueDate
    @Published var groupMode: GroupMode = .none
    @Published var showCompleted: Bool = false
    @Published var searchFocusToken: Int = 0
    @Published var newTaskToken: Int = 0
    @Published var newListToken: Int = 0
    @Published var newAnniversaryToken: Int = 0
    /// 日历当前展示的月份（锚点日期）
    @Published var calendarMonth: Date = Date()
    @Published var toast: String? = nil
    @Published var isSidebarVisible: Bool = true
    @Published var isDetailVisible: Bool = true
    /// 设置面板开关（侧边栏左下角按钮与 ⌘, 菜单共用）
    @Published var isShowingSettings: Bool = false
    /// 界面字号倍率（跟随 FontZoom 档位），持久化到 store.json
    @Published var fontScale: CGFloat = FontZoom.standard.scale { didSet { scheduleSave() } }

    /// 外观模式：跟随系统 / 浅色 / 深色
    @Published var appearance: AppearanceMode = .system {
        didSet {
            applyAppearance()
            scheduleSave()
        }
    }

    /// 侧边栏智能清单的顺序（存 SmartItem 的 rawValue）。
    /// 用字符串数组而不是枚举数组，便于将来增删条目时旧数据仍能解码。
    @Published var sidebarOrder: [String] = SmartItem.defaultOrder.map(\.rawValue) {
        didSet { scheduleSave() }
    }

    /// 按用户拖拽后的顺序返回智能清单；新版本新增的条目自动补在末尾
    var orderedSmartItems: [SmartItem] {
        var items = sidebarOrder.compactMap { SmartItem(rawValue: $0) }
        for item in SmartItem.allCases where !items.contains(item) {
            items.append(item)
        }
        return items
    }

    /// 在侧边栏里隐藏的智能清单（存 rawValue）
    @Published var hiddenSmartItems: [String] = [] {
        didSet { scheduleSave() }
    }

    /// 侧边栏里真正要显示的智能清单：先按自定义顺序，再剔除被隐藏的
    var visibleSmartItems: [SmartItem] {
        orderedSmartItems.filter { !isSmartItemHidden($0) }
    }

    // MARK: 国家法定节假日

    /// 只存「放假的节日」与「调休补班日」，数据来自国务院办公厅每年发布的节假日安排
    @Published private(set) var holidays: [HolidayDay] = [] {
        didSet {
            holidayIndex = Dictionary(holidays.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        }
    }
    @Published private(set) var holidayLoading = false
    @Published private(set) var holidayError: String?
    /// 最近一次成功更新的时间
    @Published private(set) var holidayUpdatedAt: Date?

    private var holidayIndex: [String: HolidayDay] = [:]
    /// 每年最近一次抓取的时间（持久化），避免每次启动都联网
    private var holidayFetchedAt: [Int: Date] = [:]
    private var holidayTask: Task<Void, Never>?

    func holiday(on day: Date) -> HolidayDay? {
        holidayIndex[DateUtils.dayKey(day)]
    }

    /// 启动时调用：确保今年与明年的安排在手。
    /// 通知通常在 11 月发布，所以没拿到的年份每天重试一次，拿到后同样每天检查一次是否有修订。
    func ensureHolidays(force: Bool = false) {
        guard holidayTask == nil else { return }
        // 离屏渲染 / 自动化测试时不联网，保证截图内容可复现
        guard ProcessInfo.processInfo.environment["PANDALIST_OFFLINE"] != "1" else { return }

        let thisYear = Calendar.current.component(.year, from: Date())
        let targets = [thisYear, thisYear + 1].filter { year in
            if force { return true }
            guard let last = holidayFetchedAt[year] else { return true }
            return Date().timeIntervalSince(last) > 24 * 3600
        }
        guard !targets.isEmpty else { return }

        holidayLoading = true
        holidayError = nil
        holidayTask = Task { @MainActor [weak self] in
            guard let self else { return }
            var updated = false
            var attempted = false
            var failure: String?

            for year in targets {
                attempted = true
                do {
                    let days = try await HolidayService.fetch(year: year)
                    self.applyHolidays(days, year: year)
                    updated = true
                } catch HolidayService.FetchError.notPublished {
                    // 正常情况：明年的通知还没发布，过一天再问
                } catch {
                    failure = "节假日数据获取失败"
                }
                self.holidayFetchedAt[year] = Date()
            }

            if updated { self.holidayUpdatedAt = Date() }
            self.holidayError = failure
            self.holidayLoading = false
            self.holidayTask = nil
            if attempted { self.saveNow() }
        }
    }

    /// 用某一年的最新数据替换该年的旧数据（保留其他年份）
    private func applyHolidays(_ days: [HolidayDay], year: Int) {
        let prefix = "\(year)-"
        holidays = (holidays.filter { !$0.key.hasPrefix(prefix) } + days).sorted { $0.key < $1.key }
    }

    func isSmartItemHidden(_ item: SmartItem) -> Bool {
        hiddenSmartItems.contains(item.rawValue)
    }

    /// 显示 / 隐藏某个智能清单。至少保留一项，且当前选中的项被隐藏时自动跳到第一项
    func setSmartItemHidden(_ item: SmartItem, hidden: Bool) {
        if hidden {
            guard visibleSmartItems.count > 1 else {
                showToast("至少保留一项，无法再隐藏")
                return
            }
            if !hiddenSmartItems.contains(item.rawValue) {
                hiddenSmartItems.append(item.rawValue)
            }
            if selection == item.selection {
                selection = visibleSmartItems.first?.selection ?? .today
            }
            showToast("已隐藏「\(item.title)」，可在设置里恢复")
        } else {
            hiddenSmartItems.removeAll { $0 == item.rawValue }
            showToast("已显示「\(item.title)」")
        }
    }

    /// 纪念日的手动排序（存 UUID 顺序）。为空表示按剩余天数自动排序。
    @Published var anniversaryOrder: [UUID] = [] {
        didSet { scheduleSave() }
    }

    var hasCustomAnniversaryOrder: Bool { !anniversaryOrder.isEmpty }

    /// 应用拖拽后的顺序；未出现在 ids 里的纪念日按原有相对位置补在末尾
    func applyAnniversaryOrder(_ ids: [UUID]) {
        var next = ids
        for item in anniversaries where !next.contains(item.id) {
            next.append(item.id)
        }
        anniversaryOrder = next
    }

    func resetAnniversaryOrder() {
        guard !anniversaryOrder.isEmpty else { return }
        anniversaryOrder = []
        showToast("已改回按天数排序")
    }

    /// 把外观设置同步到 AppKit（影响窗口标题栏、侧边栏材质与系统控件配色）
    func applyAppearance() {
        // load() 在 NSApplication 建立之前就会跑，此时 NSApp 为 nil，跳过即可
        guard let app = NSApp else { return }
        app.appearance = appearance.nsAppearance
    }

    /// 数据目录（设置面板里「在 Finder 中显示」用）
    var storeDirectoryURL: URL { storeURL.deletingLastPathComponent() }

    var fontZoom: FontZoom { FontZoom.nearest(to: fontScale) }

    func setFontZoom(_ zoom: FontZoom) {
        guard zoom.scale != fontScale else { return }
        fontScale = zoom.scale
        showToast("字号：\(zoom.title)（\(Int((zoom.scale * 100).rounded()))%）")
    }

    func stepFontZoom(_ delta: Int) {
        let index = fontZoom.rawValue + delta
        guard let zoom = FontZoom(rawValue: min(max(index, 0), FontZoom.allCases.count - 1)) else { return }
        setFontZoom(zoom)
    }

    private var saveWorkItem: DispatchWorkItem?
    private let storeURL: URL
    private var isLoading = false

    // MARK: 初始化

    init() {
        let fm = FileManager.default
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        // 截图 / 测试时可用环境变量指定独立的数据目录，避免污染真实数据
        let override = ProcessInfo.processInfo.environment["PANDALIST_STORE_DIR"]
        let dir = override.map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? base.appendingPathComponent("PandaList", isDirectory: true)
        if override == nil {
            // 从旧版本（轻清单 / TickLite）迁移数据，只在首次启动且新目录不存在时执行
            let legacy = base.appendingPathComponent("TickLite", isDirectory: true)
            if !fm.fileExists(atPath: dir.path), fm.fileExists(atPath: legacy.path) {
                try? fm.moveItem(at: legacy, to: dir)
            }
        }
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        storeURL = dir.appendingPathComponent("store.json")
        load()
        // 启动时补齐今年与明年的国家法定节假日安排（失败不影响使用，日历照常显示）
        ensureHolidays()
    }

    // MARK: 持久化

    private struct Snapshot: Codable {
        var tasks: [TodoTask]
        var lists: [TaskList]
        /// 旧版本文件里没有这个字段，用可选保证向后兼容
        var fontScale: Double?
        var anniversaries: [Anniversary]?
        var sidebarOrder: [String]?
        var appearance: String?
        /// 侧边栏隐藏的智能清单
        var hiddenSmartItems: [String]?
        /// 纪念日手动排序（UUID 字符串）
        var anniversaryOrder: [String]?
        /// 国家法定节假日（放假 + 调休补班）
        var holidays: [HolidayDay]?
        /// 每年最近一次抓取时间：年 → 时间戳
        var holidayFetchedAt: [String: Double]?
    }

    func load() {
        isLoading = true
        defer { isLoading = false }

        guard let data = try? Data(contentsOf: storeURL),
              let snapshot = try? JSONDecoder.iso.decode(Snapshot.self, from: data) else {
            seed()
            return
        }
        tasks = snapshot.tasks
        lists = snapshot.lists.isEmpty ? TaskStore.defaultLists() : snapshot.lists
        fontScale = snapshot.fontScale.map { CGFloat($0) } ?? FontZoom.standard.scale
        // 旧版本文件没有纪念日字段：给几个示例，避免首次进入是空白页
        anniversaries = snapshot.anniversaries ?? TaskStore.defaultAnniversaries()
        sidebarOrder = snapshot.sidebarOrder ?? SmartItem.defaultOrder.map(\.rawValue)
        appearance = snapshot.appearance.flatMap { AppearanceMode(rawValue: $0) } ?? .system
        hiddenSmartItems = (snapshot.hiddenSmartItems ?? []).filter { SmartItem(rawValue: $0) != nil }
        anniversaryOrder = (snapshot.anniversaryOrder ?? []).compactMap { UUID(uuidString: $0) }
        holidays = snapshot.holidays ?? []
        var fetched: [Int: Date] = [:]
        for (key, timestamp) in snapshot.holidayFetchedAt ?? [:] {
            if let year = Int(key) { fetched[year] = Date(timeIntervalSince1970: timestamp) }
        }
        holidayFetchedAt = fetched
        holidayUpdatedAt = fetched.values.max()
        if !lists.contains(where: { $0.isInbox }) {
            lists.insert(TaskList(id: TaskList.inboxID, name: "收集箱", colorHex: "6B7280", icon: "tray", isInbox: true), at: 0)
        }

        // 早期版本把 emoji 存进图标字段，统一迁移成矢量图标
        for i in lists.indices {
            lists[i].icon = IconMigrator.normalize(lists[i].icon, fallback: "list.bullet")
        }
        for i in anniversaries.indices {
            anniversaries[i].symbol = IconMigrator.normalize(anniversaries[i].symbol,
                                                             fallback: Theme.anniversarySymbols[0])
        }
    }

    private func scheduleSave() {
        guard !isLoading else { return }
        saveWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.saveNow() }
        saveWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: item)
    }

    func saveNow() {
        let snapshot = Snapshot(tasks: tasks,
                                lists: lists,
                                fontScale: Double(fontScale),
                                anniversaries: anniversaries,
                                sidebarOrder: sidebarOrder,
                                appearance: appearance.rawValue,
                                hiddenSmartItems: hiddenSmartItems,
                                anniversaryOrder: anniversaryOrder.map(\.uuidString),
                                holidays: holidays,
                                holidayFetchedAt: Dictionary(uniqueKeysWithValues: holidayFetchedAt.map {
                                    (String($0.key), $0.value.timeIntervalSince1970)
                                }))
        guard let data = try? JSONEncoder.iso.encode(snapshot) else { return }
        try? data.write(to: storeURL, options: .atomic)
    }

    private static func defaultLists() -> [TaskList] {
        [
            TaskList(id: TaskList.inboxID, name: "收集箱", colorHex: "6B7280", icon: "tray", isInbox: true),
            TaskList(name: "工作", colorHex: "4B74F5", icon: "briefcase"),
            TaskList(name: "生活", colorHex: "2BB673", icon: "house"),
            TaskList(name: "学习", colorHex: "9B6BDF", icon: "book")
        ]
    }

    static func defaultAnniversaries() -> [Anniversary] {
        let cal = Calendar.current
        var items: [Anniversary] = []

        // 公历纪念日：恋爱纪念日
        if let d = cal.date(from: DateComponents(year: 2024, month: 8, day: 21)) {
            items.append(Anniversary(title: "恋爱纪念日", kind: .solar, date: d,
                                     note: "在一起的第一天",
                                     colorHex: "E8684A", symbol: "heart.fill"))
        }
        // 农历纪念日：妈妈生日（农历十月十九）
        if let d = cal.date(from: DateComponents(year: 2027, month: 11, day: 16)) {
            items.append(Anniversary(title: "妈妈生日", kind: .lunar, date: d,
                                     colorHex: "D946A8", symbol: "birthday.cake.fill"))
        }
        // 农历纪念日：阅读计划启动（农历二月廿五）
        if let d = cal.date(from: DateComponents(year: 2027, month: 4, day: 1)) {
            items.append(Anniversary(title: "新年阅读计划", kind: .lunar, date: d,
                                     note: "每年复盘一次读书清单",
                                     colorHex: "4B74F5", symbol: "book.fill"))
        }
        // 一次性倒数：旅行
        if let d = cal.date(from: DateComponents(year: 2026, month: 12, day: 31)) {
            items.append(Anniversary(title: "跨年旅行", kind: .solar, date: d, isYearly: false,
                                     note: "北海道", colorHex: "00A9A5", symbol: "airplane"))
        }
        return items
    }

    // MARK: - 纪念日

    func addAnniversary(_ item: Anniversary) {
        anniversaries.append(item)
    }

    func updateAnniversary(_ item: Anniversary) {
        guard let idx = anniversaries.firstIndex(where: { $0.id == item.id }) else { return }
        anniversaries[idx] = item
    }

    func deleteAnniversary(_ id: UUID) {
        anniversaries.removeAll { $0.id == id }
    }

    /// 按剩余天数排序（已过期的排在最后）。
    /// 先算一次天数再排序：农历纪念日每次算天数都要向后逐日找月日匹配，
    /// 在比较闭包里反复调用会让排序变成 n·log n 次换算。
    /// 用户拖拽过卡片后改用手动顺序，未排序到的条目退回天数排序、排在末尾。
    var sortedAnniversaries: [Anniversary] {
        let decorated = anniversaries.map { ($0, AnniversaryUtils.daysRemaining($0)) }
        if !anniversaryOrder.isEmpty {
            var rank: [UUID: Int] = [:]
            for (i, id) in anniversaryOrder.enumerated() { rank[id] = i }
            return decorated.sorted { a, b in
                let ra = rank[a.0.id] ?? Int.max
                let rb = rank[b.0.id] ?? Int.max
                if ra != rb { return ra < rb }
                return a.1 < b.1
            }.map(\.0)
        }
        return decorated.sorted { a, b in
            let pa = a.1 >= 0
            let pb = b.1 >= 0
            if pa != pb { return pa }
            return pa ? a.1 < b.1 : a.1 > b.1
        }.map(\.0)
    }

    /// 最近的一个纪念日（用于侧边栏徽标与副标题）
    var upcomingAnniversary: (item: Anniversary, days: Int)? {
        // 不能用 sortedAnniversaries.first：手动排序后第一张卡片不一定是最近的那个
        let decorated = anniversaries.map { ($0, AnniversaryUtils.daysRemaining($0)) }
        if let best = decorated.filter({ $0.1 >= 0 }).min(by: { $0.1 < $1.1 }) {
            return (best.0, best.1)
        }
        return decorated.min(by: { abs($0.1) < abs($1.1) }).map { ($0.0, $0.1) }
    }

    // MARK: - 日历

    /// 某一天的任务（含已完成，已完成的排在后面）
    func tasks(on day: Date) -> [TodoTask] {
        let cal = Calendar.current
        return tasks
            .filter { t in
                guard let due = t.dueDate else { return false }
                return cal.isDate(due, inSameDayAs: day)
            }
            .sorted { a, b in
                if a.isCompleted != b.isCompleted { return !a.isCompleted }
                return (a.dueDate ?? .distantPast) < (b.dueDate ?? .distantPast)
            }
    }

    /// 区间内按天分组，避免日历逐格扫描全量任务
    func tasksByDay(from start: Date, days: Int) -> [Date: [TodoTask]] {
        let cal = Calendar.current
        var map: [Date: [TodoTask]] = [:]
        guard let end = cal.date(byAdding: .day, value: days, to: start) else { return map }
        for t in tasks {
            guard let due = t.dueDate, due >= start, due < end else { continue }
            let key = cal.startOfDay(for: due)
            map[key, default: []].append(t)
        }
        for key in map.keys {
            map[key]?.sort { a, b in
                if a.isCompleted != b.isCompleted { return !a.isCompleted }
                return (a.dueDate ?? .distantPast) < (b.dueDate ?? .distantPast)
            }
        }
        return map
    }

    /// 某月（含跨月补齐）的任务数量，用于侧边栏徽标
    func monthlyTaskCount(for month: Date) -> Int {
        let cal = Calendar.current
        return tasks.filter { t in
            guard !t.isCompleted, let due = t.dueDate else { return false }
            return cal.isDate(due, equalTo: month, toGranularity: .month)
        }.count
    }

    private func seed() {
        lists = TaskStore.defaultLists()
        anniversaries = TaskStore.defaultAnniversaries()
        let work = lists[1].id
        let life = lists[2].id
        let study = lists[3].id

        let today9 = DateUtils.combine(date: Date(), time: Calendar.current.date(from: DateComponents(hour: 9, minute: 30)) ?? Date())
        let today14 = DateUtils.combine(date: Date(), time: Calendar.current.date(from: DateComponents(hour: 14, minute: 0)) ?? Date())
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()

        tasks = [
            TodoTask(title: "梳理本周产品需求清单",
                     notes: "把上周的会议纪要整理成可执行的需求条目，标注优先级与负责人。",
                     listID: work,
                     dueDate: today9,
                     hasTime: true,
                     priority: .high,
                     tags: ["产品"],
                     subtasks: [SubTask(title: "整理会议纪要", isDone: true),
                                SubTask(title: "拆分需求条目"),
                                SubTask(title: "与设计确认范围")]),
            TodoTask(title: "回复客户邮件",
                     listID: work,
                     dueDate: today14,
                     hasTime: true,
                     priority: .medium,
                     tags: ["沟通"]),
            TodoTask(title: "健身 45 分钟",
                     listID: life,
                     dueDate: DateUtils.combine(date: Date(), time: Calendar.current.date(from: DateComponents(hour: 19, minute: 0)) ?? Date()),
                     hasTime: true,
                     priority: .low,
                     tags: ["健康"],
                     repeatRule: .weekdays),
            TodoTask(title: "阅读《深度工作》第 3 章",
                     notes: "重点记录「注意力残留」相关的实验结论。",
                     listID: study,
                     dueDate: tomorrow,
                     priority: .medium,
                     tags: ["阅读"]),
            TodoTask(title: "整理月度开支",
                     listID: life,
                     dueDate: Calendar.current.date(byAdding: .day, value: 3, to: Date()),
                     priority: .none,
                     tags: ["财务"]),
            TodoTask(title: "准备季度复盘材料",
                     listID: work,
                     dueDate: Calendar.current.date(byAdding: .day, value: 5, to: Date()),
                     priority: .high,
                     tags: ["产品", "复盘"]),
            TodoTask(title: "购买咖啡豆",
                     listID: life,
                     priority: .none)
        ]

        // 造一些历史完成记录，让统计页有内容
        let cal = Calendar.current
        let sampleTitles = ["整理邮件", "站会同步", "写日报", "跑步 5 公里", "回看录播",
                            "整理灵感", "代码评审", "备份资料"]
        for dayOffset in 1...6 {
            guard let day = cal.date(byAdding: .day, value: -dayOffset, to: Date()) else { continue }
            let count = [3, 2, 4, 1, 3, 2][dayOffset - 1]
            for i in 0..<count {
                var task = TodoTask(title: sampleTitles[(dayOffset + i) % sampleTitles.count],
                                    listID: [work, life, study][i % 3],
                                    isCompleted: true,
                                    createdAt: day)
                task.completedAt = DateUtils.combine(date: day,
                                                     time: cal.date(from: DateComponents(hour: 10 + i)) ?? day)
                tasks.append(task)
            }
        }
    }

    // MARK: - 查询

    var inboxID: UUID {
        lists.first(where: { $0.isInbox })?.id ?? TaskList.inboxID
    }

    var customLists: [TaskList] {
        lists.filter { !$0.isInbox }
    }

    func list(for id: UUID) -> TaskList? {
        lists.first(where: { $0.id == id })
    }

    func listName(for id: UUID) -> String {
        list(for: id)?.name ?? "未分类"
    }

    var allTags: [String] {
        var counter: [String: Int] = [:]
        for t in tasks where !t.isCompleted {
            for tag in t.tags { counter[tag, default: 0] += 1 }
        }
        return counter.keys.sorted { (counter[$0] ?? 0) > (counter[$1] ?? 0) }
    }

    func tagCount(_ tag: String) -> Int {
        tasks.filter { !$0.isCompleted && $0.tags.contains(tag) }.count
    }

    /// 当前选中清单下的未完成任务
    func baseTasks(for selection: SidebarSelection) -> [TodoTask] {
        switch selection {
        case .inbox:
            return tasks.filter { !$0.isCompleted && $0.listID == inboxID }
        case .today:
            return tasks.filter { t in
                guard !t.isCompleted, let due = t.dueDate else { return false }
                return DateUtils.startOfDay(due) <= DateUtils.startOfDay(Date())
            }
        case .tomorrow:
            return tasks.filter { !$0.isCompleted && $0.isDueTomorrow }
        case .week:
            return tasks.filter { t in
                guard !t.isCompleted, let due = t.dueDate else { return false }
                return DateUtils.daysBetweenToday(due) <= 7
            }
        case .all:
            return tasks.filter { !$0.isCompleted }
        case .completed:
            return tasks.filter { $0.isCompleted }
        case .list(let id):
            return tasks.filter { !$0.isCompleted && $0.listID == id }
        case .tag(let tag):
            return tasks.filter { !$0.isCompleted && $0.tags.contains(tag) }
        case .matrix, .statistics, .calendar, .anniversary:
            return []
        }
    }

    var filteredTasks: [TodoTask] {
        var result = baseTasks(for: selection)
        if selection == .completed {
            return result.sorted { ($0.completedAt ?? $0.createdAt) > ($1.completedAt ?? $1.createdAt) }
        }
        let keyword = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !keyword.isEmpty {
            result = result.filter { t in
                t.title.lowercased().contains(keyword)
                || t.notes.lowercased().contains(keyword)
                || t.tags.contains(where: { $0.lowercased().contains(keyword) })
                || t.subtasks.contains(where: { $0.title.lowercased().contains(keyword) })
            }
        }
        return sorted(result)
    }

    private func sorted(_ input: [TodoTask]) -> [TodoTask] {
        input.sorted { a, b in
            // 已完成沉底
            if a.isCompleted != b.isCompleted { return !a.isCompleted }
            switch sortMode {
            case .dueDate:
                if a.sortDate != b.sortDate { return a.sortDate < b.sortDate }
                if a.priority.weight != b.priority.weight { return a.priority.weight > b.priority.weight }
                return a.createdAt < b.createdAt
            case .priority:
                if a.priority.weight != b.priority.weight { return a.priority.weight > b.priority.weight }
                return a.sortDate < b.sortDate
            case .createdAt:
                return a.createdAt > b.createdAt
            case .title:
                return a.title.localizedStandardCompare(b.title) == .orderedAscending
            }
        }
    }

    /// 分组后的展示数据
    var groupedTasks: [TaskGroup] {
        let items = filteredTasks
        guard groupMode != .none else { return [TaskGroup(id: "all", title: "", tasks: items)] }
        var buckets: [TaskGroup] = []

        switch groupMode {
        case .list:
            var order: [UUID] = []
            for t in items where !order.contains(t.listID) {
                order.append(t.listID)
            }
            for id in order {
                let group = items.filter { $0.listID == id }
                buckets.append(TaskGroup(id: id.uuidString, title: listName(for: id), tasks: group))
            }
        case .priority:
            for p in [Priority.high, .medium, .low, .none] {
                let group = items.filter { $0.priority == p }
                if !group.isEmpty {
                    buckets.append(TaskGroup(id: "p\(p.rawValue)", title: p == .none ? "无优先级" : p.title, tasks: group))
                }
            }
        case .dueDate:
            let groups: [(String, (TodoTask) -> Bool)] = [
                ("已逾期", { $0.isOverdue }),
                ("今天", { t in !t.isOverdue && t.isDueToday }),
                ("明天", { t in !t.isOverdue && t.isDueTomorrow }),
                ("最近 7 天", { t in !t.isOverdue && t.isDueThisWeek }),
                ("以后", { t in
                    guard let d = t.dueDate, !t.isOverdue else { return false }
                    return DateUtils.daysBetweenToday(d) > 7
                }),
                ("无日期", { $0.dueDate == nil })
            ]
            for (name, predicate) in groups {
                let group = items.filter(predicate)
                if !group.isEmpty { buckets.append(TaskGroup(id: name, title: name, tasks: group)) }
            }
        case .none:
            break
        }
        return buckets
    }

    // MARK: - 统计

    func count(for selection: SidebarSelection) -> Int {
        switch selection {
        case .completed:
            return tasks.filter { $0.isCompleted }.count
        case .matrix:
            return tasks.filter { !$0.isCompleted }.count
        case .calendar:
            return monthlyTaskCount(for: Date())
        case .anniversary:
            return anniversaries.count
        default:
            return baseTasks(for: selection).count
        }
    }

    // MARK: - 四象限

    /// 四象限数据源：未完成任务 + 当前搜索词
    var matrixOpenTasks: [TodoTask] {
        var items = tasks.filter { !$0.isCompleted }
        let keyword = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !keyword.isEmpty {
            items = items.filter { t in
                t.title.lowercased().contains(keyword)
                || t.notes.lowercased().contains(keyword)
                || t.tags.contains(where: { $0.lowercased().contains(keyword) })
            }
        }
        return items.sorted { a, b in
            if a.priority.weight != b.priority.weight { return a.priority.weight > b.priority.weight }
            if a.sortDate != b.sortDate { return a.sortDate < b.sortDate }
            return a.createdAt < b.createdAt
        }
    }

    func matrixTasks(_ quadrant: Quadrant) -> [TodoTask] {
        matrixOpenTasks.filter { $0.quadrant == quadrant }
    }

    func matrixCount(_ quadrant: Quadrant) -> Int {
        tasks.filter { !$0.isCompleted && $0.quadrant == quadrant }.count
    }

    /// 手动指定象限；传入 nil 表示恢复自动判定
    func setQuadrant(_ quadrant: Quadrant?, for taskID: UUID) {
        guard let idx = tasks.firstIndex(where: { $0.id == taskID }) else { return }
        if let q = quadrant, tasks[idx].autoQuadrant == q {
            tasks[idx].quadrantOverride = nil
        } else {
            tasks[idx].quadrantOverride = quadrant
        }
    }

    /// 在指定象限内新建任务，自动补全该象限的默认优先级与日期
    @discardableResult
    func addMatrixTask(_ title: String, in quadrant: Quadrant) -> TodoTask? {
        let parsed = QuickAdd.parse(title)
        guard !parsed.title.isEmpty else { return nil }

        var task = TodoTask(title: parsed.title,
                            listID: inboxID,
                            dueDate: parsed.due,
                            hasTime: parsed.hasTime,
                            priority: parsed.priority,
                            tags: parsed.tags,
                            quadrantOverride: quadrant)

        if task.priority == .none {
            switch quadrant {
            case .q1, .q2: task.priority = .high
            case .q3: task.priority = .low
            case .q4: break
            }
        }
        if task.dueDate == nil {
            switch quadrant {
            case .q1, .q3:
                task.dueDate = DateUtils.startOfDay(Date())
            case .q2:
                task.dueDate = Calendar.current.date(byAdding: .day, value: 3, to: DateUtils.startOfDay(Date()))
            case .q4:
                break
            }
        }

        tasks.append(task)
        selectedTaskID = task.id
        return task
    }

    var todayCount: Int {
        tasks.filter { t in
            guard !t.isCompleted, let due = t.dueDate else { return false }
            return Calendar.current.isDateInToday(due)
        }.count
    }

    var overdueCount: Int {
        tasks.filter { $0.isOverdue }.count
    }

    var completedTodayCount: Int {
        tasks.filter { t in
            guard t.isCompleted, let at = t.completedAt else { return false }
            return Calendar.current.isDateInToday(at)
        }.count
    }

    var totalOpenCount: Int {
        tasks.filter { !$0.isCompleted }.count
    }

    /// 近 N 天完成趋势
    func completionTrend(days: Int = 7) -> [TrendPoint] {
        let cal = Calendar.current
        var result: [TrendPoint] = []
        for offset in stride(from: days - 1, through: 0, by: -1) {
            guard let day = cal.date(byAdding: .day, value: -offset, to: Date()) else { continue }
            let weekday = cal.component(.weekday, from: day)
            let names = ["日", "一", "二", "三", "四", "五", "六"]
            let label = offset == 0 ? "今天" : names[(weekday - 1) % 7]
            let count = tasks.filter { t in
                guard t.isCompleted, let at = t.completedAt else { return false }
                return cal.isDate(at, inSameDayAs: day)
            }.count
            result.append(TrendPoint(date: day, label: label, count: count))
        }
        return result
    }

    /// 连续完成天数（今天或昨天有完成记录即算连续）
    var streakDays: Int {
        let cal = Calendar.current
        var streak = 0
        var cursor = Date()
        if completedCount(on: cursor) == 0 {
            guard let yesterday = cal.date(byAdding: .day, value: -1, to: cursor) else { return 0 }
            cursor = yesterday
            if completedCount(on: cursor) == 0 { return 0 }
        }
        while completedCount(on: cursor) > 0 {
            streak += 1
            guard let prev = cal.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = prev
            if streak > 365 { break }
        }
        return streak
    }

    private func completedCount(on day: Date) -> Int {
        let cal = Calendar.current
        return tasks.filter { t in
            guard t.isCompleted, let at = t.completedAt else { return false }
            return cal.isDate(at, inSameDayAs: day)
        }.count
    }

    /// 各清单未完成数量
    func openCountByList() -> [ListSlice] {
        customLists.map { l in
            ListSlice(id: l.id,
                      name: l.name,
                      colorHex: l.colorHex,
                      count: tasks.filter { !$0.isCompleted && $0.listID == l.id }.count)
        }
    }

    /// 近 7 天完成率
    var weeklyCompletionRate: Double {
        let cal = Calendar.current
        guard let start = cal.date(byAdding: .day, value: -6, to: DateUtils.startOfDay(Date())) else { return 0 }
        let created = tasks.filter { $0.createdAt >= start }
        guard !created.isEmpty else { return 0 }
        let done = created.filter { $0.isCompleted }.count
        return Double(done) / Double(created.count)
    }

    // MARK: - 变更

    func task(with id: UUID?) -> TodoTask? {
        guard let id = id else { return nil }
        return tasks.first(where: { $0.id == id })
    }

    var selectedTask: TodoTask? { task(with: selectedTaskID) }

    /// 新增任务，自动落到当前上下文的清单与日期，并解析“明天 10:00 !高 #工作”这类快速输入
    @discardableResult
    func addTask(title: String) -> TodoTask? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let parsed = QuickAdd.parse(trimmed)
        guard !parsed.title.isEmpty else { return nil }

        var targetListID = inboxID
        var due = parsed.due
        let hasTime = parsed.hasTime

        switch selection {
        case .list(let id):
            targetListID = id
        case .today:
            if due == nil { due = DateUtils.startOfDay(Date()) }
        case .tomorrow:
            if due == nil {
                due = Calendar.current.date(byAdding: .day, value: 1, to: DateUtils.startOfDay(Date()))
            }
        case .inbox, .all, .week, .completed, .statistics, .tag, .matrix,
             .calendar, .anniversary:
            targetListID = inboxID
        }

        var tags = parsed.tags
        if case .tag(let tag) = selection, !tags.contains(tag) {
            tags.append(tag)
        }

        var task = TodoTask(title: parsed.title,
                            listID: targetListID,
                            dueDate: due,
                            hasTime: hasTime,
                            priority: parsed.priority,
                            tags: tags)
        task.createdAt = Date()

        tasks.append(task)
        selectedTaskID = task.id
        return task
    }

    func update(_ task: TodoTask) {
        guard let idx = tasks.firstIndex(where: { $0.id == task.id }) else { return }
        tasks[idx] = task
    }

    func binding(for taskID: UUID) -> Binding<TodoTask> {
        Binding(
            get: { self.tasks.first(where: { $0.id == taskID }) ?? TodoTask(title: "", listID: self.inboxID) },
            set: { newValue in self.update(newValue) }
        )
    }

    func toggleCompletion(_ taskID: UUID) {
        guard let idx = tasks.firstIndex(where: { $0.id == taskID }) else { return }
        var task = tasks[idx]

        if task.isCompleted {
            task.isCompleted = false
            task.completedAt = nil
            tasks[idx] = task
            return
        }

        task.isCompleted = true
        task.completedAt = Date()
        tasks[idx] = task
        NSSound(named: NSSound.Name("Pop"))?.play()

        // 重复任务：顺延生成下一条
        if task.repeatRule != .none {
            let anchor = task.dueDate ?? Date()
            if let next = task.repeatRule.next(after: anchor) {
                var newTask = task
                newTask.id = UUID()
                newTask.isCompleted = false
                newTask.completedAt = nil
                newTask.createdAt = Date()
                newTask.dueDate = next
                newTask.subtasks = task.subtasks.map { SubTask(title: $0.title, isDone: false) }
                tasks.append(newTask)
                showToast("已顺延至 " + DateUtils.monthDayString(next))
            }
        }
    }

    func delete(_ taskID: UUID) {
        tasks.removeAll { $0.id == taskID }
        if selectedTaskID == taskID { selectedTaskID = nil }
        showToast("任务已删除")
    }

    func deleteTasks(ids: [UUID]) {
        tasks.removeAll { ids.contains($0.id) }
        if let sel = selectedTaskID, ids.contains(sel) { selectedTaskID = nil }
    }

    /// 复制任务
    @discardableResult
    func duplicate(_ taskID: UUID) -> UUID? {
        guard let task = tasks.first(where: { $0.id == taskID }) else { return nil }
        var copy = task
        copy.id = UUID()
        copy.title = task.title + "（副本）"
        copy.isCompleted = false
        copy.completedAt = nil
        copy.createdAt = Date()
        copy.subtasks = task.subtasks.map { SubTask(title: $0.title, isDone: false) }
        tasks.append(copy)
        return copy.id
    }

    /// 清理已完成任务
    func clearCompleted() {
        let ids = tasks.filter { $0.isCompleted }.map { $0.id }
        guard !ids.isEmpty else { return }
        deleteTasks(ids: ids)
        showToast("已清理 \(ids.count) 条已完成任务")
    }

    // MARK: 清单管理

    @discardableResult
    func addList(name: String, colorHex: String, icon: String) -> TaskList {
        let list = TaskList(name: name, colorHex: colorHex, icon: icon)
        lists.append(list)
        return list
    }

    func renameList(_ id: UUID, to name: String) {
        guard let idx = lists.firstIndex(where: { $0.id == id }) else { return }
        lists[idx].name = name
    }

    func updateList(_ list: TaskList) {
        guard let idx = lists.firstIndex(where: { $0.id == list.id }) else { return }
        lists[idx] = list
    }

    func deleteList(_ id: UUID) {
        guard let list = list(for: id), !list.isInbox else { return }
        tasks.removeAll { $0.listID == id }
        lists.removeAll { $0.id == id }
        if case .list(let sel) = selection, sel == id {
            selection = .inbox
        }
        showToast("清单及其任务已删除")
    }

    // MARK: 提示

    func showToast(_ text: String) {
        withAnimation(.easeOut(duration: 0.2)) { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { [weak self] in
            guard let self = self, self.toast == text else { return }
            withAnimation(.easeIn(duration: 0.2)) { self.toast = nil }
        }
    }

    func focusSearch() {
        searchFocusToken += 1
    }
}

// MARK: - JSON 编解码

extension JSONEncoder {
    static var iso: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }
}

extension JSONDecoder {
    static var iso: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
