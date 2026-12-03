import SwiftUI
import Charts

// MARK: - 统计视图

struct StatisticsView: View {
    @EnvironmentObject var store: TaskStore
    @State private var trendDays = 7

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                statCards
                trendCard
                distributionCard
                summaryCard
                Spacer(minLength: 10)
            }
            .padding(.horizontal, 18)
            .padding(.top, 16)
            .padding(.bottom, 24)
        }
        .background(Theme.canvas)
    }

    // MARK: 顶部指标

    private var statCards: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            statCard(title: "今日完成", value: "\(store.completedTodayCount)",
                     unit: "项", icon: "checkmark.circle.fill", color: Theme.success)
            statCard(title: "待办总数", value: "\(store.totalOpenCount)",
                     unit: "项", icon: "tray.full.fill", color: Theme.accent)
            statCard(title: "已逾期", value: "\(store.overdueCount)",
                     unit: "项", icon: "exclamationmark.triangle.fill", color: Theme.danger)
            statCard(title: "连续完成", value: "\(store.streakDays)",
                     unit: "天", icon: "flame.fill", color: Color(hex: "F5A623"))
        }
    }

    private func statCard(title: String, value: String, unit: String, icon: String, color: Color) -> some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(color.opacity(0.12))
                    .frame(width: 34, height: 34)
                Image(systemName: icon)
                    .scaledFont(13, weight: .semibold)
                    .foregroundColor(color)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .scaledFont(10.5)
                    .foregroundColor(Theme.subtleText)
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(value)
                        .scaledFont(18, weight: .semibold, design: .rounded)
                        .monospacedDigit()
                        .foregroundColor(Color(nsColor: .labelColor))
                    Text(unit)
                        .scaledFont(10)
                        .foregroundColor(Theme.faintText)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Theme.cardBackground.opacity(0.75))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(Theme.divider.opacity(0.4), lineWidth: 0.6)
        )
    }

    // MARK: 完成趋势

    private var trendCard: some View {
        let data = store.completionTrend(days: trendDays)
        let total = data.reduce(0) { $0 + $1.count }
        let daily = data.isEmpty ? 0 : Double(total) / Double(data.count)

        return Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("完成趋势")
                            .scaledFont(12.5, weight: .semibold)
                        Text("共完成 \(total) 项 · 日均 \(String(format: "%.1f", daily)) 项")
                            .scaledFont(10.5)
                            .foregroundColor(Theme.subtleText)
                    }
                    Spacer()
                    Picker("", selection: $trendDays) {
                        Text("7 天").tag(7)
                        Text("14 天").tag(14)
                        Text("30 天").tag(30)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 150)
                    .scaleEffect(0.92)
                }

                if total == 0 {
                    Text("这段时间还没有完成记录")
                        .scaledFont(11.5)
                        .foregroundColor(Theme.faintText)
                        .frame(maxWidth: .infinity, minHeight: 130)
                } else {
                    Chart(data) { item in
                        BarMark(
                            x: .value("日期", item.label),
                            y: .value("完成数", item.count)
                        )
                        .foregroundStyle(
                            LinearGradient(colors: [Theme.accent.opacity(0.95), Theme.accent.opacity(0.45)],
                                           startPoint: .top, endPoint: .bottom)
                        )
                        .cornerRadius(3)
                    }
                    .chartYAxis {
                        AxisMarks(position: .leading) { value in
                            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))
                                .foregroundStyle(Theme.divider.opacity(0.6))
                            AxisValueLabel()
                                .font(.system(size: 9 * store.fontScale))
                                .foregroundStyle(Theme.faintText)
                        }
                    }
                    .chartXAxis {
                        AxisMarks { value in
                            AxisValueLabel()
                                .font(.system(size: 9 * store.fontScale))
                                .foregroundStyle(Theme.faintText)
                        }
                    }
                    .frame(height: trendDays > 14 ? 150 : 130)
                }
            }
        }
    }

    // MARK: 清单分布

    private var distributionCard: some View {
        let items = store.openCountByList().filter { $0.count > 0 }
        return Card {
            VStack(alignment: .leading, spacing: 10) {
                Text("清单分布")
                    .scaledFont(12.5, weight: .semibold)
                if items.isEmpty {
                    Text("暂无未完成任务")
                        .scaledFont(11.5)
                        .foregroundColor(Theme.faintText)
                        .frame(maxWidth: .infinity, minHeight: 60)
                } else {
                    Chart(items) { item in
                        BarMark(
                            x: .value("数量", item.count),
                            y: .value("清单", item.name)
                        )
                        .foregroundStyle(item.color.gradient)
                        .cornerRadius(3)
                        .annotation(position: .trailing, alignment: .leading) {
                            Text("\(item.count)")
                                .scaledFont(9.5, weight: .medium)
                                .monospacedDigit()
                                .foregroundColor(Theme.subtleText)
                        }
                    }
                    .chartYAxis {
                        AxisMarks { _ in
                            AxisValueLabel()
                                .font(.system(size: 10 * store.fontScale))
                                .foregroundStyle(Theme.subtleText)
                        }
                    }
                    .chartXAxis {
                        AxisMarks { _ in
                            AxisValueLabel()
                                .font(.system(size: 9 * store.fontScale))
                                .foregroundStyle(Theme.faintText)
                        }
                    }
                    .frame(height: CGFloat(items.count) * 28 + 12)
                }
            }
        }
    }

    // MARK: 完成率与提示

    private var summaryCard: some View {
        HStack(alignment: .center, spacing: 16) {
            ZStack {
                Circle()
                    .strokeBorder(Theme.accent.opacity(0.15), lineWidth: 7)
                Circle()
                    .trim(from: 0, to: max(0.001, min(1, store.weeklyCompletionRate)))
                    .stroke(
                        LinearGradient(colors: [Theme.accent, Color(hex: "7A9BFF")],
                                       startPoint: .top, endPoint: .bottom),
                        style: StrokeStyle(lineWidth: 7, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 0) {
                    Text("\(Int((store.weeklyCompletionRate * 100).rounded()))%")
                        .scaledFont(15, weight: .semibold, design: .rounded)
                        .monospacedDigit()
                    Text("完成率")
                        .scaledFont(8.5)
                        .foregroundColor(Theme.faintText)
                }
            }
            .frame(width: 72, height: 72)

            VStack(alignment: .leading, spacing: 5) {
                Text("近 7 天效率")
                    .scaledFont(12.5, weight: .semibold)
                Text("按最近 7 天新建任务的完成比例计算。当前有 \(store.todayCount) 项任务安排在今天。")
                    .scaledFont(10.5)
                    .foregroundColor(Theme.subtleText)
                    .fixedSize(horizontal: false, vertical: true)
                if store.overdueCount > 0 {
                    HStack(spacing: 3) {
                        Image(systemName: "exclamationmark.circle.fill").scaledFont(9)
                        Text("有 \(store.overdueCount) 项任务已逾期，建议优先处理")
                            .scaledFont(10)
                    }
                    .foregroundColor(Theme.danger)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Theme.cardBackground.opacity(0.75))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Theme.divider.opacity(0.4), lineWidth: 0.6)
        )
    }
}
