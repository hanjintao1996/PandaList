import SwiftUI

// MARK: - 纪念日视图

struct AnniversaryView: View {
    @EnvironmentObject var store: TaskStore

    @State private var editingItem: Anniversary? = nil
    @State private var isCreating = false
    /// 正在拖拽的卡片
    @State private var draggingID: UUID? = nil
    /// 拖拽中的临时顺序，松手后一次性写回 store
    @State private var stagedOrder: [UUID]? = nil

    var body: some View {
        ScrollView {
            if store.anniversaries.isEmpty {
                emptyState
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 196, maximum: 320), spacing: 12)],
                          spacing: 12) {
                    ForEach(entries, id: \.item.id) { entry in
                        let item = entry.item
                        AnniversaryCard(item: item, days: entry.days, next: entry.next)
                            .onTapGesture { editingItem = item }
                            .help(store.hasCustomAnniversaryOrder ? "拖动可调整顺序" : "拖动可固定顺序")
                            .onDrag {
                                guard !isSearching else { return NSItemProvider() }
                                withAnimation(.easeOut(duration: 0.1)) {
                                    draggingID = item.id
                                    stagedOrder = orderedItems.map(\.id)
                                }
                                return NSItemProvider(object: item.id.uuidString as NSString)
                            }
                            .onDrop(of: [.text],
                                    delegate: AnniversaryDropDelegate(targetID: item.id,
                                                                      dragging: $draggingID,
                                                                      order: $stagedOrder,
                                                                      onEnd: commitStagedOrder))
                            .contextMenu {
                                Button("编辑") { editingItem = item }
                                if item.isYearly {
                                    Button("复制一个") {
                                        var copy = item
                                        copy.id = UUID()
                                        copy.title = item.title + "（副本）"
                                        copy.createdAt = Date()
                                        store.addAnniversary(copy)
                                    }
                                }
                                if store.hasCustomAnniversaryOrder {
                                    Button("改回按天数排序") { store.resetAnniversaryOrder() }
                                }
                                Divider()
                                Button("删除", role: .destructive) {
                                    store.deleteAnniversary(item.id)
                                    store.showToast("已删除「\(item.title)」")
                                }
                            }
                    }

                    addCard
                }
                .padding(.horizontal, 14)
                .padding(.top, 10)
                .padding(.bottom, 24)
            }
        }
        .sheet(item: $editingItem) { item in
            AnniversaryEditor(original: item, isNew: false)
                .environmentObject(store)
        }
        .sheet(isPresented: $isCreating) {
            AnniversaryEditor(original: Anniversary(title: "", date: Date()), isNew: true)
                .environmentObject(store)
        }
        .onChange(of: store.newAnniversaryToken) { _ in isCreating = true }
    }

    /// 支持顶部搜索框按名称 / 备注过滤。
    /// 天数与下一次日期在这里一次算好，卡片内部不再重复做农历换算。
    private var entries: [(item: Anniversary, days: Int, next: Date)] {
        orderedItems.map { item in
            let s = AnniversaryUtils.summary(of: item)
            return (item, s.days, s.next)
        }
    }

    private var isSearching: Bool {
        !store.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// 展示顺序：搜索时保持天数顺序（拖拽在搜索中禁用），否则按拖拽后的手动顺序
    private var orderedItems: [Anniversary] {
        let key = store.searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var items = store.sortedAnniversaries
        if !key.isEmpty {
            items = items.filter {
                $0.title.lowercased().contains(key) || $0.note.lowercased().contains(key)
            }
        }
        if let staged = stagedOrder, key.isEmpty {
            var rank: [UUID: Int] = [:]
            for (i, id) in staged.enumerated() { rank[id] = i }
            items.sort { (rank[$0.id] ?? Int.max) < (rank[$1.id] ?? Int.max) }
        }
        return items
    }

    /// 松手后把临时顺序写回 store（一次写入，只触发一次保存与刷新）
    private func commitStagedOrder() {
        if let staged = stagedOrder {
            store.applyAnniversaryOrder(staged)
        }
        stagedOrder = nil
        draggingID = nil
    }

    private var addCard: some View {
        Button {
            isCreating = true
        } label: {
            VStack(spacing: 8) {
                Image(systemName: "plus")
                    .scaledFont(15, weight: .medium)
                Text("新建纪念日")
                    .scaledFont(11.5, weight: .medium)
            }
            .foregroundColor(Theme.subtleText)
            .frame(maxWidth: .infinity, minHeight: 148)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(nsColor: .labelColor).opacity(0.035))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Theme.divider.opacity(0.5),
                                  style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            )
        }
        .buttonStyle(.plain)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            EmptyStateIcon(name: "party.popper.fill", size: 28, tint: Color(hex: "D946A8"))
            Text("还没有纪念日")
                .scaledFont(14, weight: .semibold)
                .foregroundColor(Color(nsColor: .labelColor))
            Text("把生日、纪念日、倒数日记下来，随时看还有多少天")
                .scaledFont(11.5)
                .foregroundColor(Theme.subtleText)
                .multilineTextAlignment(.center)
            Button {
                isCreating = true
            } label: {
                Text("新建纪念日")
                    .scaledFont(12, weight: .semibold)
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Theme.accent))
            }
            .buttonStyle(.plain)
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 70)
    }
}

// MARK: - 纪念日卡片

struct AnniversaryCard: View {
    let item: Anniversary
    let days: Int
    let next: Date

    @Environment(\.colorScheme) private var colorScheme

    /// 深色界面下压暗一点，避免整片卡片过亮、抢视线
    private var gradientTop: Color {
        item.color.opacity(colorScheme == .dark ? 0.76 : 0.95)
    }

    private var gradientBottom: Color {
        item.color.opacity(colorScheme == .dark ? 0.40 : 0.52)
    }

    private var isToday: Bool { days == 0 }
    private var isPast: Bool { days < 0 }

    /// 主说明只放公历日期，农历信息放到下面一行，避免窄卡片里被截断
    private var caption: String {
        let solar = AnniversaryUtils.solarString(next)
        if isPast { return "已经过去 \(abs(days)) 天 · \(solar)" }
        if isToday { return "\(solar) · 就是今天" }
        return "距离 \(solar) 还有"
    }

    private var lunarLine: String? {
        guard item.kind == .lunar else { return nil }
        // 一次性纪念日带上干支年，指定过的年份才不会在卡片上丢失
        if !item.isYearly, let full = AnniversaryUtils.lunarFullText(of: next) {
            return "农历 \(full)"
        }
        guard let md = AnniversaryUtils.lunarComponents(of: next) else { return nil }
        return "农历 \(AnniversaryUtils.lunarText(month: md.month, day: md.day))"
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: [gradientTop, gradientBottom],
                           startPoint: .topLeading,
                           endPoint: .bottomTrailing)

            // 装饰圆，避免纯色块显得空
            Circle()
                .fill(Color.white.opacity(0.09))
                .frame(width: 132, height: 132)
                .offset(x: 62, y: 44)
            Circle()
                .fill(Color.white.opacity(0.06))
                .frame(width: 78, height: 78)
                .offset(x: -74, y: -46)

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 5) {
                    AnniversaryBadge(name: item.symbol, size: 10)
                    Text(item.title)
                        .scaledFont(11.5, weight: .semibold)
                        .foregroundColor(.white.opacity(0.96))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if item.kind == .lunar {
                        Text("农历")
                            .scaledFont(8.5, weight: .medium)
                            .foregroundColor(.white.opacity(0.9))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(Color.white.opacity(0.22)))
                    }
                }

                Spacer(minLength: 6)

                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(isToday ? "今天" : AnniversaryUtils.primaryValue(days: days))
                        .scaledFont(isToday ? 26 : 34, weight: .bold, design: .rounded)
                        .monospacedDigit()
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    if !isToday {
                        Text("天")
                            .scaledFont(12, weight: .medium)
                            .foregroundColor(.white.opacity(0.9))
                    }
                    Spacer(minLength: 0)
                    if let hint = AnniversaryUtils.weekHint(days: days), !isToday {
                        Text(hint)
                            .scaledFont(9, weight: .medium)
                            .lineLimit(1)
                            .fixedSize()
                            .foregroundColor(.white.opacity(0.82))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(Color.white.opacity(0.18)))
                    }
                }

                Text(caption)
                    .scaledFont(9.5)
                    .foregroundColor(.white.opacity(0.85))
                    .lineLimit(1)
                    .padding(.top, 2)

                if let lunar = lunarLine {
                    Text(lunar)
                        .scaledFont(9)
                        .foregroundColor(.white.opacity(0.66))
                        .lineLimit(1)
                        .padding(.top, 1)
                } else if !item.note.isEmpty {
                    Text(item.note)
                        .scaledFont(9)
                        .foregroundColor(.white.opacity(0.66))
                        .lineLimit(1)
                        .padding(.top, 1)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
        .frame(maxWidth: .infinity, minHeight: 148)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.8)
        )
        .shadow(color: item.color.opacity(0.22), radius: 6, y: 2)
        .contentShape(Rectangle())
        .help("\(item.title) · \(caption)")
    }
}

// MARK: - 新建 / 编辑面板

struct AnniversaryEditor: View {
    @EnvironmentObject var store: TaskStore
    @Environment(\.dismiss) private var dismiss

    let original: Anniversary
    let isNew: Bool

    @State private var title: String = ""
    @State private var kind: AnniversaryKind = .solar
    @State private var date: Date = Date()
    @State private var isYearly: Bool = true
    @State private var colorHex: String = Theme.anniversaryPalette[0]
    @State private var symbol: String = Theme.anniversarySymbols[0]
    @State private var note: String = ""

    @State private var lunarMonth: Int = 1
    @State private var lunarDay: Int = 1
    /// 农历年的公历记年（例如 2026 表示丙午年），用于把农历月日落到具体的公历日期
    @State private var lunarYear: Int = Calendar.current.component(.year, from: Date())

    @Environment(\.appFontScale) private var fontScale

    @FocusState private var titleFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(isNew ? "新建纪念日" : "编辑纪念日")
                    .scaledFont(14, weight: .semibold)
                Spacer()
            }
            .padding(.bottom, 12)

            VStack(alignment: .leading, spacing: 11) {
                field("名称") {
                    TextField("例如：妈妈生日、恋爱纪念日", text: $title)
                        .textFieldStyle(.plain)
                        .scaledFont(12.5)
                        .focused($titleFocused)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(inputBackground)
                }

                field("日期类型") {
                    Picker("", selection: $kind) {
                        ForEach(AnniversaryKind.allCases) { k in
                            Text(k.title).tag(k)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 180)
                    .onChange(of: kind) { _ in syncDateFromKind() }
                }

                if kind == .solar {
                    field("日期") {
                        DatePicker("", selection: $date, displayedComponents: [.date])
                            .labelsHidden()
                            .datePickerStyle(.compact)
                            .environment(\.locale, Locale(identifier: "zh_CN"))
                    }
                } else {
                    field("农历") {
                        HStack(spacing: 8) {
                            lunarYearMenu

                            Picker("", selection: $lunarMonth) {
                                ForEach(1...12, id: \.self) { m in
                                    Text(AnniversaryUtils.lunarMonthNames[m - 1]).tag(m)
                                }
                            }
                            .labelsHidden()
                            .frame(width: Theme.metric(66, fontScale))
                            .onChange(of: lunarMonth) { _ in syncDateFromLunar() }

                            Picker("", selection: $lunarDay) {
                                ForEach(1...30, id: \.self) { d in
                                    Text(AnniversaryUtils.lunarDayNames[d - 1]).tag(d)
                                }
                            }
                            .labelsHidden()
                            .frame(width: Theme.metric(60, fontScale))
                            .onChange(of: lunarDay) { _ in syncDateFromLunar() }

                            Spacer(minLength: 0)
                        }
                    }

                    lunarHint
                }

                field("重复") {
                    HStack(spacing: 8) {
                        Picker("", selection: $isYearly) {
                            Text("每年重复").tag(true)
                            Text("仅此一次").tag(false)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 180)
                        Spacer(minLength: 0)
                    }
                }

                field("颜色") {
                    HStack(spacing: 7) {
                        ForEach(Theme.anniversaryPalette, id: \.self) { hex in
                            Circle()
                                .fill(Color(hex: hex))
                                .frame(width: 17, height: 17)
                                .overlay(
                                    Circle().strokeBorder(Color(nsColor: .labelColor).opacity(colorHex == hex ? 0.55 : 0),
                                                          lineWidth: 1.6)
                                )
                                .onTapGesture { colorHex = hex }
                        }
                        Spacer(minLength: 0)
                    }
                }

                field("图标") {
                    HStack(spacing: 6) {
                        ForEach(Theme.anniversarySymbols, id: \.self) { s in
                            Image(systemName: s)
                                .scaledFont(12, weight: .medium)
                                .foregroundColor(symbol == s ? Color(hex: colorHex) : Theme.subtleText)
                                .frame(width: 22, height: 22)
                                .background(
                                    RoundedRectangle(cornerRadius: 5)
                                        .fill(Color(nsColor: .labelColor).opacity(symbol == s ? 0.12 : 0))
                                )
                                .onTapGesture { symbol = s }
                        }
                        Spacer(minLength: 0)
                    }
                }

                field("备注") {
                    TextField("可选", text: $note)
                        .textFieldStyle(.plain)
                        .scaledFont(12)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(inputBackground)
                }
            }

            Divider().padding(.vertical, 12)

            HStack(spacing: 8) {
                if !isNew {
                    Button("删除") {
                        store.deleteAnniversary(original.id)
                        dismiss()
                    }
                    .buttonStyle(.plain)
                    .scaledFont(11.5)
                    .foregroundColor(Theme.danger)
                }
                Spacer()
                Button("取消") { dismiss() }
                    .buttonStyle(.plain)
                    .scaledFont(12)
                    .foregroundColor(Theme.subtleText)
                Button(isNew ? "创建" : "保存") { save() }
                    .buttonStyle(.plain)
                    .scaledFont(12, weight: .semibold)
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(canSave ? Theme.accent : Theme.accent.opacity(0.4)))
                    .disabled(!canSave)
            }
        }
        .padding(18)
        .frame(width: max(392, 400 + 110 * (fontScale - 1)))
        .onAppear(perform: loadState)
    }

    // MARK: 农历

    /// 农历年选择：按十年分组，避免一次列出上百个年份
    private var lunarYearMenu: some View {
        Menu {
            ForEach(Self.yearChoices, id: \.title) { group in
                Menu(group.title) {
                    ForEach(group.years, id: \.self) { y in
                        Button {
                            selectYear(y)
                        } label: {
                            if y == lunarYear {
                                Label(AnniversaryUtils.lunarYearLabel(y), systemImage: "checkmark")
                            } else {
                                Text(AnniversaryUtils.lunarYearLabel(y))
                            }
                        }
                    }
                }
            }
        } label: {
            Text(AnniversaryUtils.lunarYearLabel(lunarYear))
                .scaledFont(11.5)
        }
        .fixedSize()
    }

    /// 农历月日换算出的公历日期，附在下面一行，避免和三个选择器挤在一起
    private var lunarHint: some View {
        HStack(spacing: 5) {
            if let conv = lunarConversion {
                Text("对应公历 \(AnniversaryUtils.solarString(conv.date)) \(AnniversaryUtils.weekdayText(conv.date))")
                    .scaledFont(10)
                    .foregroundColor(Theme.subtleText)
                if !conv.exact {
                    Text("· 该月没有三十，已按廿九计")
                        .scaledFont(10)
                        .foregroundColor(Theme.warning)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, Theme.metric(58, fontScale) + 10)
    }

    /// 年份按十年分组，近的在上
    private static let yearChoices: [(title: String, years: [Int])] = {
        let current = Calendar.current.component(.year, from: Date())
        let low = current - 100
        let high = current + 10
        var groups: [(String, [Int])] = []
        var start = (low / 10) * 10
        while start <= high {
            let from = max(start, low)
            let to = min(start + 9, high)
            if from <= to { groups.append(("\(from)–\(to) 年", Array(from...to))) }
            start += 10
        }
        return groups.reversed()
    }()

    private var lunarConversion: (date: Date, exact: Bool)? {
        AnniversaryUtils.solarDate(lunarYear: lunarYear, month: lunarMonth, day: lunarDay)
    }

    /// 农历月日 + 年份对应的公历日期（换算失败时退回原日期）
    private var lunarDate: Date {
        lunarConversion?.date ?? date
    }

    private func selectYear(_ year: Int) {
        lunarYear = year
        syncDateFromLunar()
    }

    // MARK: 状态

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var inputBackground: some View {
        RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(Color(nsColor: .labelColor).opacity(0.05))
    }

    private func field<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .center, spacing: 10) {
            Text(label)
                .scaledFont(11.5)
                .foregroundColor(Theme.subtleText)
                .frame(width: Theme.metric(58, fontScale), alignment: .leading)
            content()
        }
    }

    private func loadState() {
        title = original.title
        kind = original.kind
        date = original.date
        isYearly = original.isYearly
        colorHex = original.colorHex
        symbol = IconMigrator.normalize(original.symbol, fallback: Theme.anniversarySymbols[0])
        note = original.note
        lunarYear = AnniversaryUtils.lunarYear(of: original.date)
        if let md = AnniversaryUtils.lunarComponents(of: original.date) {
            lunarMonth = md.month
            lunarDay = md.day
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { titleFocused = true }
    }

    private func syncDateFromKind() {
        if kind == .lunar {
            lunarYear = AnniversaryUtils.lunarYear(of: date)
            if let md = AnniversaryUtils.lunarComponents(of: date) {
                lunarMonth = md.month
                lunarDay = md.day
            }
            date = lunarDate
        }
    }

    private func syncDateFromLunar() {
        date = lunarDate
    }

    private func save() {
        var item = original
        item.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        item.kind = kind
        item.date = kind == .lunar ? lunarDate : date
        item.isYearly = isYearly
        item.colorHex = colorHex
        item.symbol = symbol
        item.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if isNew {
            item.id = UUID()
            item.createdAt = Date()
            store.addAnniversary(item)
            store.showToast("已创建「\(item.title)」")
        } else {
            store.updateAnniversary(item)
            store.showToast("已保存")
        }
        dismiss()
    }
}

// MARK: - 卡片拖拽排序

/// 拖拽期间只改本地顺序（视图立即让位），松手时一次性写回 store，
/// 避免每经过一格就触发一次保存与全量重绘。
struct AnniversaryDropDelegate: DropDelegate {
    let targetID: UUID
    @Binding var dragging: UUID?
    /// 临时顺序（nil 表示当前没有拖拽）
    @Binding var order: [UUID]?
    let onEnd: () -> Void

    func dropEntered(info: DropInfo) {
        guard let dragging, dragging != targetID,
              var next = order,
              let from = next.firstIndex(of: dragging),
              let to = next.firstIndex(of: targetID) else { return }
        let moved = next.remove(at: from)
        next.insert(moved, at: min(to, next.count))
        order = next
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        dragging = nil
        onEnd()
        return true
    }

    func dropExited(info: DropInfo) {
        // 拖出卡片不做处理，保持在 dropEntered 里累积的顺序
    }
}
