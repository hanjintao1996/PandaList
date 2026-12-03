import SwiftUI

// MARK: - 详情栏容器

struct DetailPane: View {
    @EnvironmentObject var store: TaskStore

    var body: some View {
        Group {
            if store.selection == .statistics {
                StatsSidePanel()
            } else if let task = store.selectedTask {
                TaskDetailView(taskID: task.id)
                    .id(task.id)
            } else {
                detailPlaceholder
            }
        }
        .background(Theme.sidebarCanvas)
    }

    private var detailPlaceholder: some View {
        VStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Theme.accentSoft)
                    .frame(width: 66, height: 66)
                Image(systemName: "sidebar.right")
                    .scaledFont(23, weight: .light)
                    .foregroundColor(Theme.accent)
            }
            Text("选择左侧的任务查看详情")
                .scaledFont(13, weight: .medium)
                .foregroundColor(Theme.subtleText)
            VStack(alignment: .leading, spacing: 5) {
                shortcutHint("⌘ N", "新建任务")
                shortcutHint("⌘ F", "搜索任务")
                shortcutHint("⌘ 1", "回到今天")
                shortcutHint("⌘ ⌫", "删除当前任务")
            }
            .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func shortcutHint(_ key: String, _ text: String) -> some View {
        HStack(spacing: 8) {
            Text(key)
                .scaledFont(10, weight: .semibold, design: .rounded)
                .foregroundColor(Theme.subtleText)
                .padding(.horizontal, 6)
                .padding(.vertical, 2.5)
                .background(
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color(nsColor: .labelColor).opacity(0.06))
                )
            Text(text)
                .scaledFont(11)
                .foregroundColor(Theme.faintText)
        }
        .frame(width: 130, alignment: .leading)
    }
}

// MARK: - 任务详情

struct TaskDetailView: View {
    let taskID: UUID
    @EnvironmentObject var store: TaskStore
    @Environment(\.appFontScale) private var fontScale

    @State private var newSubtask: String = ""
    @State private var newTag: String = ""
    @State private var isAddingTag = false
    @State private var showDatePopover = false
    @FocusState private var tagFieldFocused: Bool
    @FocusState private var newSubtaskFocused: Bool

    private var task: TodoTask {
        store.task(with: taskID) ?? TodoTask(title: "", listID: store.inboxID)
    }

    private var binding: Binding<TodoTask> {
        Binding(get: { self.task }, set: { store.update($0) })
    }

    private func mutate(_ block: (inout TodoTask) -> Void) {
        guard var t = store.task(with: taskID) else { return }
        block(&t)
        store.update(t)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {

                // 标题
                HStack(alignment: .top, spacing: 10) {
                    TaskCheckbox(isOn: task.isCompleted, size: 19) {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            store.toggleCompletion(taskID)
                        }
                    }
                    .padding(.top, 4)

                    TextField("任务标题", text: binding.title, axis: .vertical)
                        .textFieldStyle(.plain)
                        .scaledFont(17, weight: .semibold)
                        .lineLimit(1...4)
                        .foregroundColor(task.isCompleted ? Theme.faintText : Color(nsColor: .labelColor))

                    Button {
                        store.selectedTaskID = nil
                    } label: {
                        Image(systemName: "xmark")
                            .scaledFont(9, weight: .bold)
                            .foregroundColor(Theme.faintText)
                            .frame(width: 18, height: 18)
                            .background(Circle().fill(Color(nsColor: .labelColor).opacity(0.06)))
                    }
                    .buttonStyle(.plain)
                    .help("关闭详情")
                }
                .padding(.top, 4)

                if task.isCompleted, let at = task.completedAt {
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark.circle.fill")
                            .scaledFont(10)
                        Text("已完成于 " + DateUtils.monthDayString(at) + " " + DateUtils.timeString(at))
                            .scaledFont(11)
                    }
                    .foregroundColor(Theme.success)
                }

                // 备注
                VStack(alignment: .leading, spacing: 6) {
                    FieldLabel(text: "备注", icon: "text.alignleft")
                    TextField("添加描述…", text: binding.notes, axis: .vertical)
                        .textFieldStyle(.plain)
                        .scaledFont(12.5)
                        .lineLimit(3...10)
                        .foregroundColor(Color(nsColor: .labelColor))
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(Color(nsColor: .labelColor).opacity(0.035))
                        )
                }

                Divider().opacity(0.5)

                // 属性
                VStack(spacing: 2) {
                    dateRow
                    priorityRow
                    quadrantRow
                    listRow
                    repeatRow
                }

                VStack(alignment: .leading, spacing: 16) {
                    Divider().opacity(0.5)

                    // 标签
                    tagsSection

                    Divider().opacity(0.5)

                    // 子任务
                    subtasksSection
                }

                Spacer(minLength: 12)

                // 底部操作
                HStack {
                    Text("创建于 " + DateUtils.fullDateString(task.createdAt))
                        .scaledFont(10.5)
                        .foregroundColor(Theme.faintText)
                    Spacer()
                    Button {
                        store.delete(taskID)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "trash").scaledFont(10)
                            Text("删除").scaledFont(11.5)
                        }
                        .foregroundColor(Theme.danger)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 6)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
        }
        .background(Theme.sidebarCanvas)
    }

    // MARK: 日期行

    private var dateRow: some View {
        HStack(spacing: 8) {
            FieldLabel(text: "日期", icon: "calendar")
                .frame(width: Theme.metric(58, fontScale), alignment: .leading)

            if task.dueDate != nil {
                Button {
                    showDatePopover = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "calendar")
                            .scaledFont(9, weight: .semibold)
                        Text(task.dueLabel ?? "设置日期")
                            .scaledFont(12, weight: .medium)
                        Image(systemName: "chevron.down")
                            .scaledFont(7, weight: .bold)
                            .opacity(0.6)
                    }
                    .foregroundColor(task.isOverdue ? Theme.danger : Theme.accent)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill((task.isOverdue ? Theme.danger : Theme.accent).opacity(0.10))
                    )
                }
                .buttonStyle(.plain)
                .popover(isPresented: $showDatePopover, arrowEdge: .bottom) { datePopover }

                Spacer(minLength: 4)

                Button {
                    mutate { $0.dueDate = nil; $0.hasTime = false }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .scaledFont(11)
                        .foregroundColor(Theme.faintText)
                }
                .buttonStyle(.plain)
                .help("清除日期")
            } else {
                Button {
                    mutate { $0.dueDate = DateUtils.startOfDay(Date()) }
                    showDatePopover = true
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "plus.circle")
                            .scaledFont(9, weight: .semibold)
                        Text("添加日期")
                            .scaledFont(12)
                    }
                    .foregroundColor(Theme.accent)
                }
                .buttonStyle(.plain)
                Spacer()
            }
        }
        .padding(.vertical, 5)
    }

    private var datePopover: some View {
        VStack(alignment: .leading, spacing: 10) {
            DatePicker("", selection: Binding(
                get: { task.dueDate ?? Date() },
                set: { newDate in
                    mutate { t in
                        if t.hasTime, let old = t.dueDate {
                            let time = Calendar.current.dateComponents([.hour, .minute], from: old)
                            t.dueDate = DateUtils.combine(date: newDate,
                                                          time: Calendar.current.date(from: time) ?? newDate)
                        } else {
                            t.dueDate = DateUtils.startOfDay(newDate)
                        }
                    }
                }),
                displayedComponents: [.date])
                .datePickerStyle(.graphical)
                .labelsHidden()
                .frame(width: 250)

            Divider()

            Toggle(isOn: Binding(
                get: { task.hasTime },
                set: { on in
                    mutate { t in
                        guard let due = t.dueDate else { return }
                        if on {
                            t.hasTime = true
                            let nine = Calendar.current.date(from: DateComponents(hour: 9, minute: 0)) ?? due
                            t.dueDate = DateUtils.combine(date: due, time: nine)
                        } else {
                            t.hasTime = false
                            t.dueDate = DateUtils.startOfDay(due)
                        }
                    }
                })) {
                Text("包含时间")
                    .scaledFont(11.5)
            }
            .toggleStyle(.switch)
            .controlSize(.mini)

            if task.hasTime {
                DatePicker("时间", selection: Binding(
                    get: { task.dueDate ?? Date() },
                    set: { newTime in
                        mutate { t in
                            guard let due = t.dueDate else { return }
                            t.dueDate = DateUtils.combine(date: due, time: newTime)
                        }
                    }),
                    displayedComponents: [.hourAndMinute])
                    .datePickerStyle(.stepperField)
                    .scaledFont(11.5)
            }

            Divider()

            HStack(spacing: 6) {
                quickDateButton("今天", days: 0)
                quickDateButton("明天", days: 1)
                quickDateButton("下周", days: 7)
                Spacer()
            }
        }
        .padding(12)
        .frame(width: 274)
    }

    private func quickDateButton(_ title: String, days: Int) -> some View {
        Button {
            mutate { t in
                var base = DateUtils.startOfDay(Date())
                base = Calendar.current.date(byAdding: .day, value: days, to: base) ?? base
                if t.hasTime, let old = t.dueDate {
                    let time = Calendar.current.dateComponents([.hour, .minute], from: old)
                    t.dueDate = DateUtils.combine(date: base, time: Calendar.current.date(from: time) ?? base)
                } else {
                    t.dueDate = base
                }
            }
        } label: {
            Text(title)
                .scaledFont(10.5)
                .foregroundColor(Theme.subtleText)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(
                    RoundedRectangle(cornerRadius: 5)
                        .fill(Color(nsColor: .labelColor).opacity(0.06))
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: 优先级行

    private var priorityRow: some View {
        HStack(spacing: 8) {
            FieldLabel(text: "优先级", icon: "flag")
                .frame(width: Theme.metric(58, fontScale), alignment: .leading)
            HStack(spacing: 5) {
                ForEach(Priority.allCases) { p in
                    Button {
                        mutate { $0.priority = p }
                    } label: {
                        HStack(spacing: 3) {
                            if p != .none {
                                Image(systemName: "flag.fill").scaledFont(8.5, weight: .semibold)
                            }
                            Text(p.short).scaledFont(11, weight: .medium)
                        }
                        .foregroundColor(task.priority == p ? .white : p.color)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(
                            Capsule().fill(task.priority == p ? p.color : p.color.opacity(0.10))
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            Spacer()
        }
        .padding(.vertical, 5)
    }

    // MARK: 象限行

    private var quadrantRow: some View {
        HStack(spacing: 8) {
            FieldLabel(text: "象限", icon: "square.grid.2x2")
                .frame(width: Theme.metric(58, fontScale), alignment: .leading)

            HStack(spacing: 4) {
                ForEach(Quadrant.allCases) { q in
                    Button {
                        mutate { t in
                            if t.quadrantOverride == q {
                                t.quadrantOverride = nil
                            } else {
                                t.quadrantOverride = q
                            }
                        }
                    } label: {
                        Text("\(q.rawValue) \(q.actionShort)")
                            .scaledFont(9.5, weight: .medium)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .foregroundColor(task.quadrant == q ? .white : q.color)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 3)
                            .background(
                                Capsule().fill(task.quadrant == q ? q.color : q.color.opacity(0.10))
                            )
                    }
                    .buttonStyle(.plain)
                    .help("\(q.title) · \(q.hint)")
                }
            }

            Spacer(minLength: 0)

            // 手动指定时给出标记，与四象限卡片里的小手图标保持一致
            if task.quadrantOverride != nil {
                Image(systemName: "hand.point.up.left.fill")
                    .scaledFont(8.5)
                    .foregroundColor(Theme.subtleText)
                    .help("已手动指定，再点同一象限可恢复自动判定")
            }
        }
        .padding(.vertical, 5)
    }

    // MARK: 清单行
    private var listRow: some View {
        HStack(spacing: 8) {
            FieldLabel(text: "清单", icon: "tray")
                .frame(width: Theme.metric(58, fontScale), alignment: .leading)
            Menu {
                ForEach(store.lists) { l in
                    Button {
                        mutate { $0.listID = l.id }
                    } label: {
                        if task.listID == l.id {
                            Label(l.name, systemImage: "checkmark")
                        } else {
                            Text(l.name)
                        }
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    if let l = store.list(for: task.listID) {
                        Circle().fill(l.color).frame(width: 6, height: 6)
                        Text(l.name)
                            .scaledFont(12)
                            .foregroundColor(Color(nsColor: .labelColor))
                    } else {
                        Text("未分类").scaledFont(12).foregroundColor(Theme.subtleText)
                    }
                    Image(systemName: "chevron.down")
                        .scaledFont(7, weight: .bold)
                        .foregroundColor(Theme.faintText)
                }
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            Spacer()
        }
        .padding(.vertical, 5)
    }

    // MARK: 重复行

    private var repeatRow: some View {
        HStack(spacing: 8) {
            FieldLabel(text: "重复", icon: "arrow.triangle.2.circlepath")
                .frame(width: Theme.metric(58, fontScale), alignment: .leading)
            Menu {
                ForEach(RepeatRule.allCases) { rule in
                    Button {
                        mutate { $0.repeatRule = rule }
                    } label: {
                        if task.repeatRule == rule {
                            Label(rule.title, systemImage: "checkmark")
                        } else {
                            Text(rule.title)
                        }
                    }
                }
            } label: {
                Text(task.repeatRule.title)
                    .scaledFont(12)
                    .foregroundColor(task.repeatRule == .none ? Theme.subtleText : Theme.accent)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            Spacer()
        }
        .padding(.vertical, 5)
    }

    // MARK: 标签

    private var tagsSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                FieldLabel(text: "标签", icon: "tag")
                Spacer()
                Button {
                    isAddingTag = true
                    tagFieldFocused = true
                } label: {
                    Image(systemName: "plus.circle")
                        .scaledFont(11)
                        .foregroundColor(Theme.subtleText)
                }
                .buttonStyle(.plain)
            }

            FlowLayout(spacing: 5) {
                ForEach(task.tags, id: \.self) { tag in
                    TagChip(text: tag,
                            onDelete: { mutate { $0.tags.removeAll { $0 == tag } } },
                            compact: false)
                }

                if isAddingTag {
                    TextField("标签名", text: $newTag)
                        .textFieldStyle(.plain)
                        .scaledFont(11)
                        .frame(width: Theme.metric(66, fontScale))
                        .focused($tagFieldFocused)
                        .onSubmit(commitTag)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(
                            Capsule().fill(Color(nsColor: .labelColor).opacity(0.06))
                        )
                        .onExitCommand { isAddingTag = false; newTag = "" }
                }

                if task.tags.isEmpty && !isAddingTag {
                    Text("暂无标签")
                        .scaledFont(11)
                        .foregroundColor(Theme.faintText)
                }
            }
        }
    }

    private func commitTag() {
        let value = newTag.trimmingCharacters(in: .whitespacesAndNewlines)
        isAddingTag = false
        newTag = ""
        guard !value.isEmpty else { return }
        mutate { t in
            if !t.tags.contains(value) { t.tags.append(value) }
        }
    }

    // MARK: 子任务

    private var subtasksSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                FieldLabel(text: "子任务", icon: "checklist")
                if task.hasSubtasks {
                    Text("\(task.completedSubtaskCount)/\(task.subtasks.count)")
                        .scaledFont(10, weight: .medium)
                        .monospacedDigit()
                        .foregroundColor(Theme.accent)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Theme.accentSoft))
                }
                Spacer()
            }

            if task.hasSubtasks {
                VStack(spacing: 0) {
                    ForEach(Array(task.subtasks.enumerated()), id: \.element.id) { index, sub in
                        HStack(spacing: 8) {
                            TaskCheckbox(isOn: sub.isDone, color: Theme.success, size: 13) {
                                mutate { $0.subtasks[index].isDone.toggle() }
                            }
                            TextField("子任务", text: Binding(
                                get: { task.subtasks.indices.contains(index) ? task.subtasks[index].title : "" },
                                set: { newValue in
                                    mutate { if $0.subtasks.indices.contains(index) { $0.subtasks[index].title = newValue } }
                                }))
                                .textFieldStyle(.plain)
                                .scaledFont(12)
                                .strikethrough(sub.isDone, color: Theme.faintText)
                                .foregroundColor(sub.isDone ? Theme.faintText : Color(nsColor: .labelColor))
                            Spacer(minLength: 4)
                            Button {
                                mutate { $0.subtasks.remove(at: index) }
                            } label: {
                                Image(systemName: "minus.circle")
                                    .scaledFont(10.5)
                                    .foregroundColor(Theme.faintText)
                            }
                            .buttonStyle(.plain)
                            .opacity(0.8)
                        }
                        .padding(.vertical, 4)
                        .padding(.horizontal, 6)

                        if index != task.subtasks.count - 1 {
                            Divider().opacity(0.25).padding(.leading, 27)
                        }
                    }
                }
                .padding(.vertical, 2)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(nsColor: .labelColor).opacity(0.028))
                )
            }

            HStack(spacing: 7) {
                Image(systemName: "plus")
                    .scaledFont(9.5, weight: .bold)
                    .foregroundColor(Theme.faintText)
                TextField("添加子任务，回车确认", text: $newSubtask)
                    .textFieldStyle(.plain)
                    .scaledFont(12)
                    .focused($newSubtaskFocused)
                    .onSubmit(addSubtask)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
        }
    }

    private func addSubtask() {
        let value = newSubtask.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        mutate { $0.subtasks.append(SubTask(title: value)) }
        newSubtask = ""
        newSubtaskFocused = true
    }
}

// MARK: - 统计页侧栏

struct StatsSidePanel: View {
    @EnvironmentObject var store: TaskStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("数据说明")
                    .scaledFont(13, weight: .semibold)

                VStack(spacing: 0) {
                    overviewRow("今日待办", value: "\(store.todayCount) 项", color: Theme.accent)
                    Divider().opacity(0.3)
                    overviewRow("今日完成", value: "\(store.completedTodayCount) 项", color: Theme.success)
                    Divider().opacity(0.3)
                    overviewRow("已逾期", value: "\(store.overdueCount) 项", color: Theme.danger)
                    Divider().opacity(0.3)
                    overviewRow("全部待办", value: "\(store.totalOpenCount) 项", color: Theme.subtleText)
                }
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color(nsColor: .labelColor).opacity(0.03))
                )

                VStack(alignment: .leading, spacing: 7) {
                    FieldLabel(text: "快速添加语法", icon: "bolt")
                    hint("明天 10:30 开会", "自动设置日期与时间")
                    hint("周五 19点 健身", "识别星期与时间")
                    hint("12月8日 体检", "识别具体日期")
                    hint("!高 / !中 / !低", "设置优先级")
                    hint("#工作", "添加标签")
                }

                VStack(alignment: .leading, spacing: 6) {
                    FieldLabel(text: "数据存储", icon: "internaldrive")
                    Text("全部数据以 JSON 形式保存在本机 Application Support/PandaList 目录，不上传云端。")
                        .scaledFont(10.5)
                        .foregroundColor(Theme.subtleText)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Button {
                    store.clearCompleted()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "trash").scaledFont(10)
                        Text("清理已完成任务").scaledFont(11.5)
                    }
                    .foregroundColor(Theme.danger)
                }
                .buttonStyle(.plain)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func overviewRow(_ title: String, value: String, color: Color) -> some View {
        HStack {
            Text(title)
                .scaledFont(11.5)
                .foregroundColor(Theme.subtleText)
            Spacer()
            Text(value)
                .scaledFont(11.5, weight: .medium)
                .monospacedDigit()
                .foregroundColor(color)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
    }

    private func hint(_ syntax: String, _ desc: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(syntax)
                .scaledFont(11, weight: .medium, design: .monospaced)
                .foregroundColor(Color(nsColor: .labelColor))
            Text(desc)
                .scaledFont(10)
                .foregroundColor(Theme.faintText)
        }
    }
}

// MARK: - 简单流式布局

struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var rowWidth: CGFloat = 0
        var rowHeight: CGFloat = 0
        var totalHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if rowWidth + size.width > maxWidth, rowWidth > 0 {
                totalHeight += rowHeight + spacing
                rowWidth = 0
                rowHeight = 0
            }
            rowWidth += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        totalHeight += rowHeight
        return CGSize(width: proposal.width ?? rowWidth, height: totalHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
