import SwiftUI

// MARK: - 月份网格
// 自绘的小月历：系统 graphical DatePicker 的尺寸是写死的，加宽度只会多出空白、字号不变。
// 这里按应用字号倍率等比放大，格子和数字都比系统控件大一圈。

struct MonthGridPicker: View {
    var selection: Date?
    var onSelect: (Date) -> Void

    @Environment(\.appFontScale) private var fontScale

    @State private var month: Date = Date()
    @State private var hovered: Date?

    private var cal: Calendar { Calendar.current }
    private let weekdayNames = ["日", "一", "二", "三", "四", "五", "六"]

    private var cellW: CGFloat { Theme.metric(34, fontScale) }
    private var cellH: CGFloat { Theme.metric(32, fontScale) }
    private var spacing: CGFloat { Theme.metric(2, fontScale) }

    var body: some View {
        VStack(spacing: 2) {
            header
            weekdayHeader
            grid
        }
        .onAppear { month = selection ?? Date() }
        .onChange(of: selection) { newValue in
            if let d = newValue { month = d }
        }
    }

    // MARK: 头部

    private var header: some View {
        HStack(spacing: 4) {
            Text(monthTitle)
                .scaledFont(12.5, weight: .semibold)
                .foregroundColor(Color(nsColor: .labelColor))

            Spacer(minLength: 4)

            navButton("chevron.left") { shiftMonth(-1) }
            navButton("chevron.right") { shiftMonth(1) }
        }
        .padding(.horizontal, 4)
        .padding(.bottom, 2)
    }

    private func navButton(_ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .scaledFont(10, weight: .semibold)
                .foregroundColor(Theme.subtleText)
                .frame(width: Theme.metric(22, fontScale), height: Theme.metric(20, fontScale))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var monthTitle: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy年M月"
        return f.string(from: month)
    }

    private func shiftMonth(_ delta: Int) {
        if let next = cal.date(byAdding: .month, value: delta, to: month) { month = next }
    }

    // MARK: 星期与网格

    private var weekdayHeader: some View {
        HStack(spacing: spacing) {
            ForEach(Array(weekdayNames.enumerated()), id: \.offset) { index, name in
                Text(name)
                    .scaledFont(10.5, weight: .medium)
                    .foregroundColor(index == 0 || index == 6 ? Theme.faintText : Theme.subtleText)
                    .frame(width: cellW, height: Theme.metric(18, fontScale))
            }
        }
    }

    private var grid: some View {
        let days = gridDays
        let rows = stride(from: 0, to: days.count, by: 7).map { Array(days[$0..<min($0 + 7, days.count)]) }

        return VStack(spacing: spacing) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: spacing) {
                    ForEach(row, id: \.self) { day in
                        dayCell(day)
                    }
                }
            }
        }
    }

    private func dayCell(_ day: Date) -> some View {
        let inMonth = cal.isDate(day, equalTo: month, toGranularity: .month)
        let isSelected = selection.map { cal.isDate(day, inSameDayAs: $0) } ?? false
        let isToday = cal.isDateInToday(day)
        let isHovered = hovered.map { cal.isDate(day, inSameDayAs: $0) } ?? false

        return Button {
            onSelect(DateUtils.startOfDay(day))
        } label: {
            Text("\(cal.component(.day, from: day))")
                .scaledFont(12, weight: isSelected || isToday ? .semibold : .regular)
                .monospacedDigit()
                .foregroundColor(textColor(inMonth: inMonth,
                                           weekday: cal.component(.weekday, from: day),
                                           isSelected: isSelected))
                .frame(width: cellW, height: cellH)
                .background(
                    Group {
                        if isSelected {
                            Circle().fill(Theme.accent)
                        } else if isHovered {
                            Circle().fill(Color(nsColor: .labelColor).opacity(0.07))
                        } else if isToday {
                            Circle().strokeBorder(Theme.accent.opacity(0.5), lineWidth: 1)
                        }
                    }
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            if hovering { hovered = day } else if let h = hovered,
                                              cal.isDate(h, inSameDayAs: day) { hovered = nil }
        }
        .help(DateUtils.fullDateString(day) + " " + DateUtils.weekdayString(day))
    }

    private func textColor(inMonth: Bool, weekday: Int, isSelected: Bool) -> Color {
        if isSelected { return .white }
        if !inMonth { return Theme.faintText.opacity(0.45) }
        if weekday == 1 || weekday == 7 { return Theme.subtleText }
        return Color(nsColor: .labelColor)
    }

    private var gridDays: [Date] {
        guard let first = cal.date(from: cal.dateComponents([.year, .month], from: month)) else { return [] }
        let leading = cal.component(.weekday, from: first) - 1   // 周日开头
        let total = cal.range(of: .day, in: .month, for: first)?.count ?? 30
        let cells = ((leading + total + 6) / 7) * 7
        return (0..<cells).compactMap { cal.date(byAdding: .day, value: $0 - leading, to: first) }
    }

    /// 浮层需要的宽度，供外层算气泡宽度
    static func preferredWidth(fontScale: CGFloat) -> CGFloat {
        Theme.metric(34, fontScale) * 7 + Theme.metric(2, fontScale) * 6
    }
}
