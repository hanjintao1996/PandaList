import SwiftUI

// MARK: - 任务列表（中间栏）

struct TaskListView: View {
    @EnvironmentObject var store: TaskStore
    @Environment(\.appFontScale) private var fontScale

    @State private var newTaskTitle: String = ""
    @FocusState private var addFieldFocused: Bool
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().opacity(0.6)
            content
        }
        .background(Theme.canvas)
        .onChange(of: store.searchFocusToken) { _ in
            searchFocused = true
        }
        .onChange(of: store.selection) { _ in
            newTaskTitle = ""
        }
        .onChange(of: store.newTaskToken) { _ in
            // ⌘N：把焦点放到列表底部的输入框（之前这个 token 没人监听，快捷键是空的）
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { addFieldFocused = true }
        }
    }

    // MARK: 顶部

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    if case .list(let id) = store.selection, let list = store.list(for: id) {
                        Image(systemName: list.icon)
                            .scaledFont(14, weight: .semibold)
                            .foregroundColor(list.color)
                    }
                    Text(headerTitle)
                        .scaledFont(20, weight: .bold)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .foregroundColor(Color(nsColor: .labelColor))
                }
                // 窄窗口 + 大字号时先尝试完整副标题，放不下就退到只保留统计数字，
                // 避免出现「12月3日 星…」这种把关键信息截掉的情况
                ViewThatFits(in: .horizontal) {
                    subtitleText(subtitle)
                    subtitleText(subtitleShort)
                    subtitleText(subtitleCore)
                }
            }
            .layoutPriority(1)

            Spacer(minLength: 8)

            if store.selection != .statistics {
                searchField

                if !hidesSortMenus {
                Menu {
                    ForEach(SortMode.allCases) { mode in
                        Button {
                            store.sortMode = mode
                        } label: {
                            if store.sortMode == mode {
                                Label(mode.title, systemImage: "checkmark")
                            } else {
                                Text(mode.title)
                            }
                        }
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                        .scaledFont(11, weight: .semibold)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .frame(width: 22)
                .help("排序方式：\(store.sortMode.title)")

                Menu {
                    ForEach(GroupMode.allCases) { mode in
                        Button {
                            store.groupMode = mode
                        } label: {
                            if store.groupMode == mode {
                                Label(mode.title, systemImage: "checkmark")
                            } else {
                                Text(mode.title)
                            }
                        }
                    }
                } label: {
                    Image(systemName: "rectangle.3.group")
                        .scaledFont(11, weight: .semibold)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .frame(width: 22)
                .help("分组方式：\(store.groupMode.title)")
                }

                Menu {
                    if !hidesSortMenus {
                        Button("新建任务") { addFieldFocused = true }
                        Divider()
                    }
                    if store.selection == .anniversary, store.hasCustomAnniversaryOrder {
                        Button("改回按天数排序") { store.resetAnniversaryOrder() }
                        Divider()
                    }
                    if store.selection != .completed {
                        Button("清空已完成任务") { store.clearCompleted() }
                    }
                    Button("收起 / 展开详情") {
                        store.isDetailVisible.toggle()
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .scaledFont(12, weight: .medium)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .frame(width: 22)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 15)
        .padding(.bottom, 12)
    }

    private var searchPlaceholder: String {
        store.selection == .anniversary ? "搜索纪念日" : "搜索任务"
    }

    private var hidesSortMenus: Bool {
        switch store.selection {
        case .matrix, .calendar, .anniversary:
            return true
        default:
            return false
        }
    }

    private var headerTitle: String {
        if case .list(let id) = store.selection, let list = store.list(for: id) {
            return list.name
        }
        return store.selection.title
    }

    private var subtitle: String {        if store.selection == .matrix {
            let q1 = store.matrixCount(.q1)
            var parts = ["立即处理 \(q1) 项", "共 \(store.count(for: .matrix)) 项待办"]
            if !store.searchText.isEmpty { parts.append("搜索：\(store.searchText)") }
            return parts.joined(separator: " · ")
        }
        if store.selection == .calendar {
            let monthCount = store.monthlyTaskCount(for: store.calendarMonth)
            var parts = [monthCount == 0 ? "本月暂无待办" : "本月 \(monthCount) 项待办"]
            parts.append("点击任务查看详情")
            if !store.searchText.isEmpty { parts.append("搜索：\(store.searchText)") }
            return parts.joined(separator: " · ")
        }
        if store.selection == .anniversary {
            let order = store.hasCustomAnniversaryOrder ? "自定义顺序" : "按天数排序"
            if let up = store.upcomingAnniversary {
                let tail = up.days == 0 ? "就是今天" : "\(up.days) 天后"
                return "共 \(store.anniversaries.count) 个 · \(order) · 最近：\(up.item.title) \(tail)"
            }
            return "生日、纪念日与倒数的日子"
        }

        let count = store.filteredTasks.count
        var parts: [String] = []
        switch store.selection {
        case .today:
            parts.append(DateUtils.headerString(for: Date()))
        case .statistics:
            parts.append("数据概览")
        default:
            break
        }
        if store.selection == .completed {
            parts.append(count == 0 ? "暂无记录" : "\(count) 项已完成")
        } else if store.selection != .statistics {
            parts.append(count == 0 ? "暂无待办" : "\(count) 项待办")
        }
        if store.overdueCount > 0, store.selection == .today || store.selection == .all || store.selection == .week {
            parts.append("\(store.overdueCount) 项已逾期")
        }
        if !store.searchText.isEmpty {
            parts.append("搜索：\(store.searchText)")
        }
        return parts.joined(separator: " · ")
    }

    /// 二级降级：去掉开头的日期段，保留全部统计信息
    private var subtitleShort: String {
        let parts = subtitle.components(separatedBy: " · ")
        guard parts.count > 1 else { return subtitle }
        // 「12月3日 星期四」这类日期段可以牺牲，统计不能丢
        if parts[0].contains("星期") {
            return parts.dropFirst().joined(separator: " · ")
        }
        return parts[0]
    }

    /// 三级降级：只留一句最核心的统计，保证窄到极限也不出现省略号
    private var subtitleCore: String {
        let parts = subtitle.components(separatedBy: " · ")
        for keyword in ["待办", "已完成", "已逾期", "最近", "暂无"] {
            if let hit = parts.first(where: { $0.contains(keyword) }) { return hit }
        }
        return parts.last ?? subtitle
    }

    private func subtitleText(_ text: String) -> some View {
        Text(text)
            .scaledFont(11.5)
            .lineLimit(1)
            .truncationMode(.tail)
            .foregroundColor(Theme.subtleText)
    }

    private var searchField: some View {
        HStack(spacing: 5) {
            Image(systemName: "magnifyingglass")
                .scaledFont(10, weight: .semibold)
                .foregroundColor(Theme.faintText)
            TextField(searchPlaceholder, text: $store.searchText)
                .textFieldStyle(.plain)
                .scaledFont(12)
                .focused($searchFocused)
            if !store.searchText.isEmpty {
                Button {
                    store.searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .scaledFont(10)
                        .foregroundColor(Theme.faintText)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
        .frame(minWidth: 104, idealWidth: 168, maxWidth: 168)
        .frame(height: Theme.metric(26, fontScale))
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color(nsColor: .labelColor).opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(searchFocused ? Theme.accent.opacity(0.6) : Color.clear, lineWidth: 1)
        )
    }

    // MARK: 内容

    @ViewBuilder
    private var content: some View {
        switch store.selection {
        case .statistics:
            StatisticsView()
        case .matrix:
            MatrixView()
        case .calendar:
            CalendarView()
        case .anniversary:
            AnniversaryView()
        default:
            taskScroll
        }
    }

    private var taskScroll: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if store.filteredTasks.isEmpty {
                    emptyState
                } else {
                    ForEach(store.groupedTasks) { group in
                        if !group.title.isEmpty {
                            groupHeader(group.title, count: group.tasks.count)
                        }
                        ForEach(group.tasks) { task in
                            TaskRow(task: task,
                                    isSelected: store.selectedTaskID == task.id,
                                    showListName: showListNameInRows)
                                .id(task.id)
                            if task.id != group.tasks.last?.id {
                                Rectangle()
                                    .fill(Theme.divider.opacity(0.35))
                                    .frame(height: 0.6)
                                    .padding(.leading, 42)
                            }
                        }
                    }
                }

                if store.selection != .completed {
                    inlineAddRow
                }
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 24)
        }
    }

    private var showListNameInRows: Bool {
        switch store.selection {
        case .list, .statistics:
            return false
        default:
            return true
        }
    }

    private func groupHeader(_ title: String, count: Int) -> some View {
        HStack(spacing: 6) {
            Text(title)
                .scaledFont(11, weight: .semibold)
                .foregroundColor(Theme.subtleText)
            Text("\(count)")
                .scaledFont(10, weight: .medium)
                .monospacedDigit()
                .foregroundColor(Theme.faintText)
                .padding(.horizontal, 5)
                .padding(.vertical, 0.5)
                .background(Capsule().fill(Color(nsColor: .labelColor).opacity(0.06)))
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.top, 14)
        .padding(.bottom, 4)
    }

    private var inlineAddRow: some View {
        HStack(spacing: 10) {
            Image(systemName: "plus")
                .scaledFont(11, weight: .bold)
                .foregroundColor(addFieldFocused ? Theme.accent : Theme.faintText)
                .frame(width: 16)
            TextField("添加任务，试试「明天 10 点」", text: $newTaskTitle)
                .textFieldStyle(.plain)
                .scaledFont(13)
                .focused($addFieldFocused)
                .onSubmit(submitNewTask)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .contentShape(Rectangle())
        .onTapGesture { addFieldFocused = true }
        .opacity(0.9)
    }

    private func submitNewTask() {
        guard !newTaskTitle.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        store.addTask(title: newTaskTitle)
        newTaskTitle = ""
        addFieldFocused = true
    }

    private var emptyState: some View {
        Group {
            if !store.searchText.isEmpty {
                EmptyStateView(icon: "magnifyingglass",
                               title: "没有匹配的任务",
                               message: "换个关键词试试，或清空搜索框查看全部内容。")
            } else if store.selection == .completed {
                EmptyStateView(icon: "checkmark.seal",
                               title: "还没有已完成的任务",
                               message: "完成任务后会在这里留下记录，用来回顾你的进展。")
            } else {
                EmptyStateView(icon: "sparkles",
                               title: "清单很干净",
                               message: "在下方输入框回车即可添加任务，也可以用 ⌘N 快速新建。")
            }
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - 任务行

struct TaskRow: View {
    let task: TodoTask
    let isSelected: Bool
    var showListName: Bool = true

    @EnvironmentObject var store: TaskStore
    @State private var hovering = false

    private var list: TaskList? { store.list(for: task.listID) }

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            TaskCheckbox(isOn: task.isCompleted, size: 17) {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                    store.toggleCompletion(task.id)
                }
            }
            .padding(.top, 1)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(task.title.isEmpty ? "未命名任务" : task.title)
                        .scaledFont(13, weight: task.priority == .high && !task.isCompleted ? .medium : .regular)
                        .strikethrough(task.isCompleted, color: Theme.faintText)
                        .foregroundColor(task.isCompleted ? Theme.faintText : Color(nsColor: .labelColor))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    if task.repeatRule != .none {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .scaledFont(8.5, weight: .semibold)
                            .foregroundColor(Theme.faintText)
                    }
                }

                metadata
            }

            Spacer(minLength: 6)

            VStack(alignment: .trailing, spacing: 4) {
                PriorityFlag(priority: task.priority)
            }
            .padding(.top, 3)
            .frame(width: 14)
        }
        .padding(.vertical, 9)
        .padding(.horizontal, 12)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isSelected ? Theme.accent.opacity(0.10) : (hovering ? Theme.rowHover : Color.clear))
        )
        .overlay(alignment: .leading) {
            if isSelected {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Theme.accent)
                    .frame(width: 2.5)
                    .padding(.vertical, 7)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { store.selectedTaskID = task.id }
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
        .contextMenu { contextMenu }
    }

    @ViewBuilder
    private var metadata: some View {
        let hasMeta = task.dueDate != nil || !task.tags.isEmpty || task.hasSubtasks || (showListName && list != nil)
        if hasMeta {
            HStack(spacing: 7) {
                if task.dueDate != nil {
                    DueChip(task: task)
                }

                if showListName, let list = list {
                    HStack(spacing: 3) {
                        Circle().fill(list.color).frame(width: 5, height: 5)
                        Text(list.name)
                            .scaledFont(10.5)
                            .foregroundColor(Theme.subtleText)
                    }
                }

                ForEach(task.tags.prefix(2), id: \.self) { tag in
                    TagChip(text: tag)
                }
                if task.tags.count > 2 {
                    Text("+\(task.tags.count - 2)")
                        .scaledFont(10)
                        .foregroundColor(Theme.faintText)
                }

                if task.hasSubtasks {
                    HStack(spacing: 4) {
                        ProgressRing(progress: task.subtaskProgress, size: 11, lineWidth: 1.6,
                                     color: task.allSubtasksDone ? Theme.success : Theme.accent)
                        Text("\(task.completedSubtaskCount)/\(task.subtasks.count)")
                            .scaledFont(10)
                            .monospacedDigit()
                            .foregroundColor(Theme.faintText)
                    }
                }
            }
            .padding(.top, 1)
        }
    }

    @ViewBuilder
    private var contextMenu: some View {
        Button(task.isCompleted ? "标记为未完成" : "标记为完成") {
            store.toggleCompletion(task.id)
        }
        Divider()
        Menu("优先级") {
            ForEach(Priority.allCases) { p in
                Button {
                    if var t = store.task(with: task.id) {
                        t.priority = p
                        store.update(t)
                    }
                } label: {
                    if task.priority == p {
                        Label(p.title, systemImage: "checkmark")
                    } else {
                        Text(p.title)
                    }
                }
            }
        }
        Menu("日期") {
            Button("今天") { setDue(DateUtils.startOfDay(Date()), hasTime: false) }
            Button("明天") {
                setDue(Calendar.current.date(byAdding: .day, value: 1, to: DateUtils.startOfDay(Date())) ?? Date(), hasTime: false)
            }
            Button("下周一") {
                setDue(nextMonday(), hasTime: false)
            }
            Divider()
            Button("长期（不设日期）") {
                if var t = store.task(with: task.id) {
                    t.dueDate = nil
                    t.hasTime = false
                    store.update(t)
                }
            }
        }
        Menu("移动到清单") {
            ForEach(store.lists) { l in
                Button(l.name) {
                    if var t = store.task(with: task.id) {
                        t.listID = l.id
                        store.update(t)
                    }
                }
            }
        }
        Divider()
        Button("复制任务") {
            if let id = store.duplicate(task.id) { store.selectedTaskID = id }
        }
        Button("删除任务", role: .destructive) {
            store.delete(task.id)
        }
    }

    private func setDue(_ date: Date, hasTime: Bool) {
        guard var t = store.task(with: task.id) else { return }
        t.dueDate = date
        t.hasTime = hasTime
        store.update(t)
    }

    private func nextMonday() -> Date {
        let cal = Calendar.current
        var date = DateUtils.startOfDay(Date())
        repeat {
            date = cal.date(byAdding: .day, value: 1, to: date) ?? date
        } while cal.component(.weekday, from: date) != 2
        return date
    }
}
