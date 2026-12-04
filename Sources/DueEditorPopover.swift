import SwiftUI

// MARK: - 日期气泡
// 日历 + 包含时间 + 快捷日期（长期 / 今天 / 明天 / 下周）。
// 「长期」就是清除截止日期：任务不标注时间，不进今天 / 明天 / 最近 7 天。

struct DueEditorPopover: View {
    let taskID: UUID

    @EnvironmentObject var store: TaskStore
    @Environment(\.appFontScale) private var fontScale

    private var task: TodoTask {
        store.task(with: taskID) ?? TodoTask(title: "", listID: store.inboxID)
    }

    private func mutate(_ block: (inout TodoTask) -> Void) {
        guard var t = store.task(with: taskID) else { return }
        block(&t)
        store.update(t)
    }

    var body: some View {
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

            if task.dueDate != nil {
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
            } else {
                VStack(alignment: .leading, spacing: 3) {
                    Text("包含时间")
                        .scaledFont(11.5)
                        .foregroundColor(Theme.faintText)
                    Text("长期任务没有日期，先选日期才能指定时间")
                        .scaledFont(9.5)
                        .foregroundColor(Theme.faintText)
                }
            }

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
                chip("长期", icon: "infinity", active: task.dueDate == nil) {
                    mutate { $0.dueDate = nil; $0.hasTime = false }
                }
                chip("今天", icon: "sun.max", active: isDueSameDay(0)) { setQuickDay(0) }
                chip("明天", icon: "sunrise", active: isDueSameDay(1)) { setQuickDay(1) }
                chip("下周", icon: "calendar.badge.plus", active: isDueSameDay(7)) { setQuickDay(7) }
                Spacer(minLength: 0)
            }
        }
        .padding(12)
        .frame(width: Theme.metric(280, fontScale))
    }

    private func chip(_ title: String,
                      icon: String,
                      active: Bool,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Image(systemName: icon)
                    .scaledFont(8, weight: .semibold)
                Text(title)
                    .scaledFont(10.5, weight: active ? .semibold : .regular)
            }
            .foregroundColor(active ? Theme.accent : Theme.subtleText)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 5)
                    .fill((active ? Theme.accent : Color(nsColor: .labelColor))
                        .opacity(active ? 0.14 : 0.06))
            )
        }
        .buttonStyle(.plain)
    }

    private func isDueSameDay(_ offset: Int) -> Bool {
        guard let due = task.dueDate else { return false }
        let cal = Calendar.current
        let target = cal.date(byAdding: .day, value: offset,
                              to: DateUtils.startOfDay(Date())) ?? Date()
        return cal.isDate(due, inSameDayAs: target)
    }

    private func setQuickDay(_ days: Int) {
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
    }
}
