import SwiftUI

// MARK: - 日历视图

struct CalendarView: View {
    @EnvironmentObject var store: TaskStore

    private var cal: Calendar { Calendar.current }

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            Divider().opacity(0.4)
            weekdayRow
            Divider().opacity(0.25)
            grid
            Divider().opacity(0.2)
            holidayBar
        }
        .padding(.bottom, 10)
    }

    // MARK: 底部节假日说明

    private var holidayBar: some View {
        HStack(spacing: 5) {
            legendBadge("休", isOffDay: true)
            Text("放假")
                .scaledFont(9.5)
                .foregroundColor(Theme.faintText)
            legendBadge("班", isOffDay: false)
                .padding(.leading, 6)
            Text("调休上班")
                .scaledFont(9.5)
                .foregroundColor(Theme.faintText)

            Spacer(minLength: 8)

            if store.holidayLoading {
                ProgressView()
                    .controlSize(.mini)
                    .scaleEffect(0.7)
                    .frame(height: 12)
            } else if store.holidayError != nil {
                Button {
                    store.ensureHolidays(force: true)
                } label: {
                    Text("获取失败，重试")
                        .scaledFont(9.5)
                        .foregroundColor(Theme.danger)
                }
                .buttonStyle(.plain)
            } else if let updated = store.holidayUpdatedAt {
                Text("更新于 \(DateUtils.monthDayString(updated))")
                    .scaledFont(9)
                    .foregroundColor(Theme.faintText)
            }

            Button {
                store.ensureHolidays(force: true)
            } label: {
                Image(systemName: "arrow.clockwise")
                    .scaledFont(9, weight: .semibold)
                    .foregroundColor(Theme.subtleText)
                    .frame(width: 16, height: 14)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("重新获取国家法定节假日与调休安排（数据来源：国务院办公厅通知）")
        }
        .padding(.horizontal, 14)
        .padding(.top, 3)
        .padding(.bottom, 1)
    }

    private func legendBadge(_ text: String, isOffDay: Bool) -> some View {
        Text(text)
            .font(.system(size: 9, weight: .bold))
            .foregroundColor(isOffDay ? .white : Theme.subtleText)
            .frame(width: 15, height: 15)
            .background(
                RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                    .fill(isOffDay ? Theme.danger : Color(nsColor: .labelColor).opacity(0.09))
            )
    }

    // MARK: 顶部工具条

    private var toolbar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 2) {
                navButton("chevron.left") { shiftMonth(-1) }
                navButton("chevron.right") { shiftMonth(1) }
            }

            Text(monthTitle)
                .scaledFont(14, weight: .semibold)
                .foregroundColor(Color(nsColor: .labelColor))
                .frame(minWidth: 96, alignment: .leading)

            Button {
                store.calendarMonth = Date()
            } label: {
                Text("今天")
                    .scaledFont(11.5, weight: .medium)
                    .foregroundColor(Theme.accent)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Theme.accent.opacity(0.10)))
            }
            .buttonStyle(.plain)
            .help("回到本月")

            Spacer(minLength: 6)
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 9)
    }

    private func navButton(_ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .scaledFont(11, weight: .semibold)
                .foregroundColor(Theme.subtleText)
                .frame(width: 24, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var monthTitle: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy年M月"
        return f.string(from: store.calendarMonth)
    }

    private func shiftMonth(_ delta: Int) {
        if let next = cal.date(byAdding: .month, value: delta, to: store.calendarMonth) {
            store.calendarMonth = next
        }
    }

    // MARK: 星期表头

    private var weekdayRow: some View {
        HStack(spacing: 0) {
            ForEach(Array(weekdayNames.enumerated()), id: \.offset) { index, name in
                Text(name)
                    .scaledFont(10.5, weight: .medium)
                    .foregroundColor(index == 0 || index == 6 ? Theme.faintText.opacity(0.8) : Theme.subtleText)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
            }
        }
        .padding(.horizontal, 8)
    }

    private var weekdayNames: [String] { ["周日", "周一", "周二", "周三", "周四", "周五", "周六"] }

    // MARK: 网格

    private var grid: some View {
        let days = gridDays
        let rows = max(1, days.count / 7)
        let grouped = groupTasks(days)

        return GeometryReader { geo in
            let cellHeight = max(58, (geo.size.height - CGFloat(rows - 1) * 0.8) / CGFloat(rows))
            let columnWidth = max(40, (geo.size.width - 6 * 0.8) / 7)
            let columns = Array(repeating: GridItem(.flexible(), spacing: 0.8), count: 7)

            LazyVGrid(columns: columns, spacing: 0.8) {
                ForEach(days, id: \.self) { day in
                    CalendarDayCell(day: day,
                                    tasks: grouped[cal.startOfDay(for: day)] ?? [],
                                    holiday: store.holiday(on: day),
                                    inMonth: cal.isDate(day, equalTo: store.calendarMonth,
                                                        toGranularity: .month),
                                    isToday: cal.isDateInToday(day),
                                    showTime: columnWidth >= 132,
                                    showHolidayName: cellHeight >= 76)
                        .frame(height: cellHeight)
                }
            }
        }
        .padding(.horizontal, 8)
    }

    private var gridDays: [Date] {
        let first = cal.date(from: cal.dateComponents([.year, .month], from: store.calendarMonth))
            ?? store.calendarMonth
        let leading = cal.component(.weekday, from: first) - 1   // 周日开头
        let total = cal.range(of: .day, in: .month, for: first)?.count ?? 30
        let cells = ((leading + total + 6) / 7) * 7
        return (0..<cells).compactMap {
            cal.date(byAdding: .day, value: $0 - leading, to: first)
        }
    }

    private func groupTasks(_ days: [Date]) -> [Date: [TodoTask]] {
        guard let start = days.first, let last = days.last else { return [:] }
        let count = (cal.dateComponents([.day], from: start, to: last).day ?? 0) + 1
        var map = store.tasksByDay(from: start, days: count)
        let key = store.searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !key.isEmpty else { return map }
        for day in map.keys {
            map[day] = map[day]?.filter { t in
                t.title.lowercased().contains(key)
                || t.notes.lowercased().contains(key)
                || t.tags.contains(where: { $0.lowercased().contains(key) })
            }
        }
        return map
    }
}

// MARK: - 单日格子

struct CalendarDayCell: View {
    let day: Date
    let tasks: [TodoTask]
    /// 当天的国家法定节假日安排（放假或调休补班），没有就是 nil
    var holiday: HolidayDay? = nil
    let inMonth: Bool
    let isToday: Bool
    var showTime: Bool = true
    /// 格子够高才在日期下面写出节日名，矮格子里只留「休 / 班」角标
    var showHolidayName: Bool = true

    @EnvironmentObject var store: TaskStore

    @State private var hovering = false
    @State private var isAdding = false
    @State private var newTitle = ""
    @FocusState private var addFocused: Bool

    private var cal: Calendar { Calendar.current }
    /// 有节日名占一行时，任务条少显示一条，避免被裁掉
    private var maxChips: Int { (showHolidayName && holiday != nil) ? 3 : 4 }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Text("\(cal.component(.day, from: day))")
                    .scaledFont(isToday ? 12 : 11.5, weight: isToday ? .bold : .medium)
                    .monospacedDigit()
                    .foregroundColor(dayNumberColor)
                    .frame(minWidth: 17, minHeight: 17)
                    .background(
                        Group {
                            if isToday { Circle().fill(Theme.accent) }
                        }
                    )

                Spacer(minLength: 0)

                holidayBadge

                if hovering {
                    Button {
                        newTitle = ""
                        isAdding = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { addFocused = true }
                    } label: {
                        Image(systemName: "plus")
                            .scaledFont(8, weight: .bold)
                            .foregroundColor(Theme.accent)
                            .frame(width: 14, height: 14)
                            .background(Circle().fill(Theme.accent.opacity(0.14)))
                    }
                    .buttonStyle(.plain)
                    .help("添加任务")
                    .popover(isPresented: $isAdding, arrowEdge: .bottom) {
                        addPopover
                    }
                }
            }

            if showHolidayName, let holiday {
                Text(holiday.isOffDay ? holiday.name : "调休上班")
                    .scaledFont(8.5, weight: .medium)
                    .foregroundColor(holiday.isOffDay ? Theme.danger.opacity(0.92) : Theme.subtleText)
                    .lineLimit(1)
                    .padding(.leading, 1)
                    .opacity(inMonth ? 1 : 0.45)
                    .help(holiday.note)
            }

            ForEach(tasks.prefix(maxChips)) { task in
                CalendarTaskChip(task: task,
                                 dimmed: !inMonth,
                                 isSelected: store.selectedTaskID == task.id,
                                 showTime: showTime)
            }

            if tasks.count > maxChips {
                Text("还有 \(tasks.count - maxChips) 项")
                    .scaledFont(8.5, weight: .medium)
                    .foregroundColor(Theme.faintText)
                    .padding(.leading, 3)
            }

            Spacer(minLength: 0)
        }
        // 先撑满宽度再内缩：反过来写的话内容会向右溢出 4pt，被 clipped 切掉
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .padding(.horizontal, 4)
        .padding(.vertical, 3)
        .clipped()
        .background(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(backgroundFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .strokeBorder(isToday ? Theme.accent.opacity(0.55) : Theme.divider.opacity(0.62),
                              lineWidth: isToday ? 1 : 0.6)
        )
        .onHover { hovering = $0 }
    }

    private var dayNumberColor: Color {
        if isToday { return .white }
        if !inMonth { return Theme.faintText }
        let weekday = cal.component(.weekday, from: day)
        return (weekday == 1 || weekday == 7) ? Theme.subtleText : Color(nsColor: .labelColor)
    }

    /// 「休 / 班」角标：放假日红底，调休上班日浅灰底
    @ViewBuilder
    private var holidayBadge: some View {
        if let holiday {
            Text(holiday.badge)
                .font(.system(size: 9, weight: .bold))
                .foregroundColor(holiday.isOffDay ? .white : Theme.subtleText)
                .frame(width: 15, height: 15)
                .background(
                    RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                        .fill(holiday.isOffDay ? Theme.danger : Color(nsColor: .labelColor).opacity(0.09))
                )
                .opacity(inMonth ? 1 : 0.4)
                .help(holiday.note)
        }
    }

    private var backgroundFill: Color {
        if isToday { return Theme.accent.opacity(0.06) }
        if !inMonth { return Color(nsColor: .labelColor).opacity(0.03) }
        // 放假日铺一层很淡的红，整月扫一眼就能看出假期块
        if let holiday, holiday.isOffDay {
            return Theme.danger.opacity(!inMonth ? 0.03 : (hovering ? 0.075 : 0.05))
        }
        if hovering { return Color(nsColor: .labelColor).opacity(0.035) }
        return .clear
    }

    // MARK: 添加任务的浮层

    private var addPopover: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(DateUtils.monthDayString(day)) \(DateUtils.weekdayString(day))")
                .scaledFont(10.5, weight: .medium)
                .foregroundColor(Theme.subtleText)

            HStack(spacing: 6) {
                Image(systemName: "plus.circle.fill")
                    .scaledFont(11)
                    .foregroundColor(Theme.accent)
                TextField("任务标题，如「10点 开会 !高」", text: $newTitle)
                    .textFieldStyle(.plain)
                    .scaledFont(12)
                    .focused($addFocused)
                    .onSubmit { commit() }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color(nsColor: .labelColor).opacity(0.06))
            )

            HStack(spacing: 8) {
                Spacer()
                Button("取消") { isAdding = false }
                    .buttonStyle(.plain)
                    .scaledFont(11)
                    .foregroundColor(Theme.subtleText)
                Button("添加") { commit() }
                    .buttonStyle(.plain)
                    .scaledFont(11, weight: .semibold)
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        Capsule().fill(canAdd ? Theme.accent : Theme.accent.opacity(0.4))
                    )
                    .disabled(!canAdd)
            }
        }
        .padding(11)
        .frame(width: 262)
    }

    private var canAdd: Bool {
        !newTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func commit() {
        let trimmed = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let parsed = QuickAdd.parse(trimmed)
        let nine = cal.date(from: DateComponents(hour: 9, minute: 0)) ?? day
        var task = TodoTask(title: parsed.title.isEmpty ? trimmed : parsed.title,
                            listID: store.inboxID,
                            dueDate: DateUtils.combine(date: day,
                                                       time: parsed.hasTime ? (parsed.due ?? nine) : nine),
                            hasTime: parsed.hasTime,
                            priority: parsed.priority,
                            tags: parsed.tags)
        task.createdAt = Date()
        store.tasks.append(task)
        store.selectedTaskID = task.id
        store.showToast("已添加到 \(DateUtils.monthDayString(day))")
        isAdding = false
    }
}

// MARK: - 日历里的任务条

struct CalendarTaskChip: View {
    let task: TodoTask
    var dimmed: Bool = false
    var isSelected: Bool = false
    /// 格子够宽才显示时间，保证标题尽量完整
    var showTime: Bool = true

    @EnvironmentObject var store: TaskStore

    private var color: Color {
        store.list(for: task.listID)?.color ?? Theme.accent
    }

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: task.isCompleted ? "checkmark.square.fill" : "square")
                .scaledFont(8, weight: .semibold)
                .foregroundColor(task.isCompleted ? Theme.success : color.opacity(0.75))

            Text(task.title)
                .scaledFont(9.5, weight: task.priority == .high ? .semibold : .regular)
                .strikethrough(task.isCompleted, color: Theme.subtleText)
                .foregroundColor(task.isCompleted ? Theme.faintText : Color(nsColor: .labelColor).opacity(0.88))
                .lineLimit(1)
                .truncationMode(.tail)
                .layoutPriority(1)

            Spacer(minLength: 0)

            if showTime, task.hasTime, let due = task.dueDate {
                Text(DateUtils.timeString(due))
                    .scaledFont(8.5)
                    .monospacedDigit()
                    .foregroundColor(task.isOverdue && !task.isCompleted ? Theme.danger : Theme.faintText)
                    .fixedSize()
            }
        }
        .padding(.horizontal, 3.5)
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                .fill(color.opacity(task.isCompleted ? 0.06 : 0.14))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                .strokeBorder(isSelected ? color.opacity(0.85) : Color.clear, lineWidth: 1)
        )
        .frame(maxWidth: .infinity, alignment: .leading)
        .clipped()
        .opacity(dimmed ? 0.45 : 1)
        .contentShape(Rectangle())
        .onTapGesture { store.selectedTaskID = task.id }
        .help(task.title)
        .contextMenu {
            Button(task.isCompleted ? "标记为未完成" : "标记为完成") {
                store.toggleCompletion(task.id)
            }
            Button("删除任务", role: .destructive) {
                store.delete(task.id)
            }
        }
    }

}
