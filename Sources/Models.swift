import SwiftUI
import AppKit

// MARK: - 优先级

enum Priority: Int, Codable, CaseIterable, Identifiable {
    case none = 0
    case low = 1
    case medium = 2
    case high = 3

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .none: return "无优先级"
        case .low: return "低优先级"
        case .medium: return "中优先级"
        case .high: return "高优先级"
        }
    }

    var short: String {
        switch self {
        case .none: return "无"
        case .low: return "低"
        case .medium: return "中"
        case .high: return "高"
        }
    }

    var color: Color {
        switch self {
        case .none: return Color(hex: "A9B0BC")
        case .low: return Color(hex: "3B82F6")
        case .medium: return Color(hex: "F5A623")
        case .high: return Color(hex: "EA4C4C")
        }
    }

    /// 排序权重：高 > 中 > 低 > 无
    var weight: Int { rawValue }
}

// MARK: - 重复规则

enum RepeatRule: String, Codable, CaseIterable, Identifiable {
    case none
    case daily
    case weekdays
    case weekly
    case monthly
    case yearly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: return "不重复"
        case .daily: return "每天"
        case .weekdays: return "每个工作日"
        case .weekly: return "每周"
        case .monthly: return "每月"
        case .yearly: return "每年"
        }
    }

    var symbol: String { "arrow.triangle.2.circlepath" }

    /// 依据规则计算下一次日期
    func next(after date: Date) -> Date? {
        let cal = Calendar.current
        switch self {
        case .none:
            return nil
        case .daily:
            return cal.date(byAdding: .day, value: 1, to: date)
        case .weekdays:
            var next = cal.date(byAdding: .day, value: 1, to: date) ?? date
            while cal.isDateInWeekend(next) {
                next = cal.date(byAdding: .day, value: 1, to: next) ?? next
            }
            return next
        case .weekly:
            return cal.date(byAdding: .day, value: 7, to: date)
        case .monthly:
            return cal.date(byAdding: .month, value: 1, to: date)
        case .yearly:
            return cal.date(byAdding: .year, value: 1, to: date)
        }
    }
}

// MARK: - 四象限

enum Quadrant: Int, Codable, CaseIterable, Identifiable {
    case q1 = 1   // 重要且紧急
    case q2 = 2   // 重要不紧急
    case q3 = 3   // 不重要但紧急
    case q4 = 4   // 不重要不紧急

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .q1: return "重要且紧急"
        case .q2: return "重要不紧急"
        case .q3: return "不重要但紧急"
        case .q4: return "不重要不紧急"
        }
    }

    var shortTitle: String {
        switch self {
        case .q1: return "重要紧急"
        case .q2: return "重要不紧急"
        case .q3: return "紧急不重要"
        case .q4: return "不重要不紧急"
        }
    }

    /// 侧边栏与详情用的极简标签
    var actionShort: String {
        switch self {
        case .q1: return "立即"
        case .q2: return "计划"
        case .q3: return "委派"
        case .q4: return "有空"
        }
    }

    var hint: String {
        switch self {
        case .q1: return "马上动手，优先清空"
        case .q2: return "安排时间，持续推进"
        case .q3: return "尽快处理或委派他人"
        case .q4: return "有空再说，或直接删掉"
        }
    }

    var color: Color {
        switch self {
        case .q1: return Color(hex: "EA4C4C")
        case .q2: return Color(hex: "4B74F5")
        case .q3: return Color(hex: "F5A623")
        case .q4: return Color(hex: "94A3B8")
        }
    }

    var symbol: String {
        switch self {
        case .q1: return "flame.fill"
        case .q2: return "calendar.badge.clock"
        case .q3: return "person.2.fill"
        case .q4: return "tray"
        }
    }
}

// MARK: - 子任务

struct SubTask: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var title: String
    var isDone: Bool = false

    init(id: UUID = UUID(), title: String, isDone: Bool = false) {
        self.id = id
        self.title = title
        self.isDone = isDone
    }
}

// MARK: - 任务

struct TodoTask: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var title: String = ""
    var notes: String = ""
    var listID: UUID = UUID()
    var dueDate: Date? = nil
    var hasTime: Bool = false
    var priority: Priority = .none
    var tags: [String] = []
    var subtasks: [SubTask] = []
    var repeatRule: RepeatRule = .none
    var isCompleted: Bool = false
    var completedAt: Date? = nil
    var createdAt: Date = Date()
    /// 手动指定的象限；为空时按优先级与截止时间自动判定
    var quadrantOverride: Quadrant? = nil

    init(id: UUID = UUID(),
         title: String,
         notes: String = "",
         listID: UUID,
         dueDate: Date? = nil,
         hasTime: Bool = false,
         priority: Priority = .none,
         tags: [String] = [],
         subtasks: [SubTask] = [],
         repeatRule: RepeatRule = .none,
         isCompleted: Bool = false,
         completedAt: Date? = nil,
         createdAt: Date = Date(),
         quadrantOverride: Quadrant? = nil) {
        self.id = id
        self.title = title
        self.notes = notes
        self.listID = listID
        self.dueDate = dueDate
        self.hasTime = hasTime
        self.priority = priority
        self.tags = tags
        self.subtasks = subtasks
        self.repeatRule = repeatRule
        self.isCompleted = isCompleted
        self.completedAt = completedAt
        self.createdAt = createdAt
        self.quadrantOverride = quadrantOverride
    }

    // 容错解码：字段缺失时不至于丢整个数据库
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        title = (try? c.decode(String.self, forKey: .title)) ?? ""
        notes = (try? c.decode(String.self, forKey: .notes)) ?? ""
        listID = (try? c.decode(UUID.self, forKey: .listID)) ?? UUID()
        dueDate = try? c.decodeIfPresent(Date.self, forKey: .dueDate)
        hasTime = (try? c.decode(Bool.self, forKey: .hasTime)) ?? false
        priority = (try? c.decode(Priority.self, forKey: .priority)) ?? .none
        tags = (try? c.decode([String].self, forKey: .tags)) ?? []
        subtasks = (try? c.decode([SubTask].self, forKey: .subtasks)) ?? []
        repeatRule = (try? c.decode(RepeatRule.self, forKey: .repeatRule)) ?? .none
        isCompleted = (try? c.decode(Bool.self, forKey: .isCompleted)) ?? false
        completedAt = try? c.decodeIfPresent(Date.self, forKey: .completedAt)
        createdAt = (try? c.decode(Date.self, forKey: .createdAt)) ?? Date()
        quadrantOverride = try? c.decodeIfPresent(Quadrant.self, forKey: .quadrantOverride)
    }

    // MARK: 四象限判定

    /// 依据优先级与截止时间自动判定
    var autoQuadrant: Quadrant {
        let important = priority == .high || priority == .medium
        var urgent = false
        if let due = dueDate {
            urgent = DateUtils.daysBetweenToday(due) <= 0
        }
        switch (important, urgent) {
        case (true, true): return .q1
        case (true, false): return .q2
        case (false, true): return .q3
        default: return .q4
        }
    }

    var quadrant: Quadrant { quadrantOverride ?? autoQuadrant }

    // MARK: 派生属性

    var isOverdue: Bool {
        guard let due = dueDate, !isCompleted else { return false }
        if hasTime { return due < Date() }
        return DateUtils.startOfDay(due) < DateUtils.startOfDay(Date())
    }

    var isDueToday: Bool {
        guard let due = dueDate else { return false }
        return Calendar.current.isDateInToday(due)
    }

    var isDueTomorrow: Bool {
        guard let due = dueDate else { return false }
        return Calendar.current.isDateInTomorrow(due)
    }

    /// 今天之后 2~7 天内
    var isDueThisWeek: Bool {
        guard let due = dueDate, !isOverdue else { return false }
        let days = DateUtils.daysBetweenToday(due)
        return days >= 2 && days <= 7
    }

    var completedSubtaskCount: Int { subtasks.filter { $0.isDone }.count }

    var hasSubtasks: Bool { !subtasks.isEmpty }

    var subtaskProgress: Double {
        guard !subtasks.isEmpty else { return 0 }
        return Double(completedSubtaskCount) / Double(subtasks.count)
    }

    var allSubtasksDone: Bool {
        !subtasks.isEmpty && completedSubtaskCount == subtasks.count
    }

    /// 列表行展示的日期文案
    /// 没有截止日期就是「长期」任务：不标注时间，也不进今天 / 明天 / 最近 7 天
    var isLongTerm: Bool { dueDate == nil }

    var dueLabel: String? {
        guard let due = dueDate else { return nil }
        let cal = Calendar.current
        if cal.isDateInToday(due) {
            return hasTime ? "今天 " + DateUtils.timeString(due) : "今天"
        }
        if cal.isDateInTomorrow(due) {
            return hasTime ? "明天 " + DateUtils.timeString(due) : "明天"
        }
        if cal.isDateInYesterday(due) {
            return "昨天"
        }
        if cal.component(.year, from: due) == cal.component(.year, from: Date()) {
            let base = DateUtils.monthDayString(due)
            return hasTime ? base + " " + DateUtils.timeString(due) : base
        }
        let base = DateUtils.fullDateString(due)
        return hasTime ? base + " " + DateUtils.timeString(due) : base
    }

    /// 用于排序的日期键（无日期排最后）
    var sortDate: Date { dueDate ?? Date.distantFuture }
}

// MARK: - 清单

struct TaskList: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var colorHex: String
    var icon: String
    var isInbox: Bool = false

    init(id: UUID = UUID(), name: String, colorHex: String, icon: String = "list.bullet", isInbox: Bool = false) {
        self.id = id
        self.name = name
        self.colorHex = colorHex
        self.icon = icon
        self.isInbox = isInbox
    }

    var color: Color { Color(hex: colorHex) }

    static let inboxID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
}

// MARK: - 侧边栏选中项

enum SidebarSelection: Hashable {
    case inbox
    case today
    case tomorrow
    case week
    case calendar
    case matrix
    case all
    case completed
    case list(UUID)
    case tag(String)
    case anniversary
    case statistics

    var title: String {
        switch self {
        case .inbox: return "收集箱"
        case .today: return "今天"
        case .tomorrow: return "明天"
        case .week: return "最近 7 天"
        case .calendar: return "日历"
        case .matrix: return "四象限"
        case .all: return "所有任务"
        case .completed: return "已完成"
        case .list: return "清单"
        case .tag(let t): return "#\(t)"
        case .anniversary: return "纪念日"
        case .statistics: return "统计"
        }
    }
}

// MARK: - 排序 / 分组

enum SortMode: String, CaseIterable, Identifiable {
    case dueDate
    case priority
    case createdAt
    case title

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dueDate: return "按日期"
        case .priority: return "按优先级"
        case .createdAt: return "按创建时间"
        case .title: return "按名称"
        }
    }

    var symbol: String {
        switch self {
        case .dueDate: return "calendar"
        case .priority: return "flag"
        case .createdAt: return "clock.arrow.circlepath"
        case .title: return "textformat.abc"
        }
    }
}

enum GroupMode: String, CaseIterable, Identifiable {
    case none
    case list
    case priority
    case dueDate

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: return "不分组"
        case .list: return "按清单"
        case .priority: return "按优先级"
        case .dueDate: return "按日期"
        }
    }
}

// MARK: - 列表展示用数据结构

struct TaskGroup: Identifiable, Hashable {
    var id: String
    var title: String
    var tasks: [TodoTask]
}

struct TrendPoint: Identifiable, Hashable {
    var date: Date
    var label: String
    var count: Int
    var id: Date { date }
}

struct ListSlice: Identifiable, Hashable {
    var id: UUID
    var name: String
    var colorHex: String
    var count: Int

    var color: Color { Color(hex: colorHex) }
}

// MARK: - 颜色

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let r, g, b, a: Double
        switch cleaned.count {
        case 3:
            r = Double((value >> 8) & 0xF) / 15
            g = Double((value >> 4) & 0xF) / 15
            b = Double(value & 0xF) / 15
            a = 1
        case 8:
            r = Double((value >> 24) & 0xFF) / 255
            g = Double((value >> 16) & 0xFF) / 255
            b = Double((value >> 8) & 0xFF) / 255
            a = Double(value & 0xFF) / 255
        default:
            r = Double((value >> 16) & 0xFF) / 255
            g = Double((value >> 8) & 0xFF) / 255
            b = Double(value & 0xFF) / 255
            a = 1
        }
        self.init(.sRGB, red: r, green: g, blue: b, opacity: a)
    }

    /// 稳定的标签配色
    static func tagColor(for tag: String) -> Color {
        let palette = ["5B8FF9", "61DDAA", "F6BD16", "7262FD", "78D3F8", "9661BC", "F6903D", "008685", "E8684A"]
        var hash = 5381
        for u in tag.unicodeScalars {
            hash = (hash &* 33) &+ Int(u.value)
        }
        let index = abs(hash) % palette.count
        return Color(hex: palette[index])
    }
}

// MARK: - 日期工具

enum DateUtils {
    static var calendar: Calendar { Calendar.current }

    static func startOfDay(_ date: Date) -> Date {
        calendar.startOfDay(for: date)
    }

    static func daysBetweenToday(_ date: Date) -> Int {
        let from = startOfDay(Date())
        let to = startOfDay(date)
        return calendar.dateComponents([.day], from: from, to: to).day ?? 0
    }

    static func timeString(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "HH:mm"
        return f.string(from: date)
    }

    /// "2026-02-15"：与 HolidayDay.key 对齐，按日历日而不是时刻，避免时区把日期挪一天
    static func dayKey(_ date: Date) -> String {
        dayKeyFormatter.string(from: startOfDay(date))
    }

    private static let dayKeyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func monthDayString(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日"
        return f.string(from: date)
    }

    static func fullDateString(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy年M月d日"
        return f.string(from: date)
    }

    static func weekdayString(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "EEEE"
        return f.string(from: date)
    }

    static func headerString(for date: Date) -> String {
        "\(monthDayString(date)) \(weekdayString(date))"
    }

    /// 合并日期与时间
    static func combine(date: Date, time: Date) -> Date {
        let cal = calendar
        let d = cal.dateComponents([.year, .month, .day], from: date)
        let t = cal.dateComponents([.hour, .minute], from: time)
        var comps = DateComponents()
        comps.year = d.year
        comps.month = d.month
        comps.day = d.day
        comps.hour = t.hour
        comps.minute = t.minute
        return cal.date(from: comps) ?? date
    }

    static func defaultReminderTime() -> Date {
        combine(date: Date(), time: calendar.date(from: DateComponents(hour: 9, minute: 0)) ?? Date())
    }
}

// MARK: - 侧边栏智能清单

/// 侧边栏顶部的「智能清单」条目。
/// 单独抽成枚举，一是让顺序可以由用户拖拽调整并持久化，
/// 二是把图标 / 配色收敛到一处，避免 SidebarView 里写死一长串参数。
enum SmartItem: String, CaseIterable, Identifiable, Hashable {
    case today
    case tomorrow
    case week
    case calendar
    case matrix
    case all
    case inbox
    case completed
    case anniversary

    var id: String { rawValue }

    /// 默认顺序（用户没有自定义过时使用）
    static var defaultOrder: [SmartItem] { allCases }

    var selection: SidebarSelection {
        switch self {
        case .today: return .today
        case .tomorrow: return .tomorrow
        case .week: return .week
        case .calendar: return .calendar
        case .matrix: return .matrix
        case .all: return .all
        case .inbox: return .inbox
        case .completed: return .completed
        case .anniversary: return .anniversary
        }
    }

    var title: String { selection.title }

    var icon: String {
        switch self {
        case .today: return "star.circle.fill"
        case .tomorrow: return "sun.max"
        case .week: return "calendar.badge.clock"
        case .calendar: return "calendar"
        case .matrix: return "square.grid.2x2.fill"
        case .all: return "tray.full"
        case .inbox: return "tray"
        case .completed: return "checkmark.circle"
        case .anniversary: return "party.popper.fill"
        }
    }

    var color: Color {
        switch self {
        case .today: return Theme.accent
        case .tomorrow: return Color(hex: "F5A623")
        case .week: return Color(hex: "9B6BDF")
        case .calendar: return Color(hex: "00A9A5")
        case .matrix: return Color(hex: "E8684A")
        case .all: return Color(hex: "64748B")
        case .inbox: return Color(hex: "6B7280")
        case .completed: return Theme.success
        case .anniversary: return Color(hex: "D946A8")
        }
    }
}

// MARK: - 外观模式

enum AppearanceMode: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色"
        case .dark: return "深色"
        }
    }

    var icon: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max.fill"
        case .dark: return "moon.fill"
        }
    }

    /// nil 表示交还给系统跟随
    var nsAppearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
}
