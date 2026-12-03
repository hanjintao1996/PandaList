import SwiftUI
import AppKit

// MARK: - 设计令牌

enum Theme {
    static let accent = Color(hex: "4B74F5")
    static let accentSoft = Color(hex: "4B74F5").opacity(0.12)
    static let rowHover = Color(nsColor: .labelColor).opacity(0.05)
    static let divider = Color(nsColor: .separatorColor)
    static let cardBackground = Color(nsColor: .controlBackgroundColor)
    static let canvas = Color(nsColor: .textBackgroundColor)
    /// 侧边栏底色：比内容区略深一点点，靠颜色而不是分隔线区分层级。
    /// 用动态 NSColor 而不是 windowBackgroundColor——后者在浅色下是纯白，
    /// 会和中间栏连成一片。
    static let sidebarCanvas = Color(nsColor: NSColor(name: "sidebarCanvas") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor(srgbRed: 0.145, green: 0.145, blue: 0.152, alpha: 1)
            : NSColor(srgbRed: 0.956, green: 0.956, blue: 0.964, alpha: 1)
    })
    static let subtleText = Color(nsColor: .secondaryLabelColor)
    static let faintText = Color(nsColor: .tertiaryLabelColor)
    static let danger = Color(hex: "EA4C4C")
    static let warning = Color(hex: "F5A623")
    static let success = Color(hex: "2BB673")

    static let listPalette = ["4B74F5", "2BB673", "F5A623", "EA4C4C", "9B6BDF",
                              "00A9A5", "E8684A", "3B82F6", "64748B", "D946A8"]

    static let listIcons = ["list.bullet", "briefcase", "house", "book", "heart",
                            "cart", "airplane", "lightbulb", "star", "graduationcap"]
}

// MARK: - 字体缩放

/// 全局字号档位。所有界面文字都用 `scaledFont(...)` 声明，按这里的倍率等比放大。
enum FontZoom: Int, CaseIterable, Identifiable {
    case compact = 0
    case standard = 1
    case large = 2
    case xlarge = 3
    case huge = 4

    var id: Int { rawValue }

    var scale: CGFloat {
        switch self {
        case .compact: return 0.88
        case .standard: return 1.0
        case .large: return 1.15
        case .xlarge: return 1.30
        case .huge: return 1.45
        }
    }

    var title: String {
        switch self {
        case .compact: return "较小"
        case .standard: return "标准"
        case .large: return "较大"
        case .xlarge: return "更大"
        case .huge: return "最大"
        }
    }

    /// 菜单里显示的实际比例，例如「较大（115%）」
    var menuTitle: String { "\(title)（\(Int((scale * 100).rounded()))%）" }

    var next: FontZoom? { FontZoom(rawValue: rawValue + 1) }
    var previous: FontZoom? { FontZoom(rawValue: rawValue - 1) }

    /// 把持久化的浮点倍率吸附到最近的档位
    static func nearest(to scale: CGFloat) -> FontZoom {
        allCases.min(by: { abs($0.scale - scale) < abs($1.scale - scale) }) ?? .standard
    }
}

private struct AppFontScaleKey: EnvironmentKey {
    static let defaultValue: CGFloat = FontZoom.standard.scale
}

extension EnvironmentValues {
    /// 当前界面的字号倍率，由根视图注入
    var appFontScale: CGFloat {
        get { self[AppFontScaleKey.self] }
        set { self[AppFontScaleKey.self] = newValue }
    }
}

private struct ScaledFontModifier: ViewModifier {
    @Environment(\.appFontScale) private var scale
    let size: CGFloat
    let weight: Font.Weight
    let design: Font.Design

    func body(content: Content) -> some View {
        content.font(.system(size: size * scale, weight: weight, design: design))
    }
}

extension View {
    /// 随「字体大小」设置等比缩放的系统字体。
    /// 语义与 `.font(.system(size:weight:design:))` 一致，只是 size 会乘上全局倍率。
    func scaledFont(_ size: CGFloat,
                    weight: Font.Weight = .regular,
                    design: Font.Design = .default) -> some View {
        modifier(ScaledFontModifier(size: size, weight: weight, design: design))
    }
}

/// 需要跟随字号一起变化的尺寸（行高、图标框、固定列宽等）。
/// 用法：`Theme.metric(26, scale)`。
extension Theme {
    static func metric(_ base: CGFloat, _ scale: CGFloat) -> CGFloat {
        (base * scale).rounded()
    }

    /// 字号放大后内容需要更多横向空间，窗口最小宽度同步上调，避免三栏互相挤压
    static func minWindowWidth(_ scale: CGFloat) -> CGFloat {
        (900 + 240 * (scale - 1)).rounded()
    }

    static func minWindowHeight(_ scale: CGFloat) -> CGFloat {
        (560 + 100 * (scale - 1)).rounded()
    }

    /// 详情栏最小宽度：字大时给宽一点，否则字段标签会挤到换行
    static func detailMinWidth(_ scale: CGFloat) -> CGFloat {
        (290 + 110 * (scale - 1)).rounded()
    }
}

// MARK: - 复选框

struct TaskCheckbox: View {
    var isOn: Bool
    var color: Color = Theme.accent
    var size: CGFloat = 18
    @State private var hovering = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .strokeBorder(isOn || hovering ? color : Color(nsColor: .tertiaryLabelColor),
                                  lineWidth: isOn ? 0 : 1.5)
                    .background(
                        Circle().fill(isOn ? color : (hovering ? color.opacity(0.12) : Color.clear))
                    )
                    .frame(width: size, height: size)

                if isOn {
                    Image(systemName: "checkmark")
                        .font(.system(size: size * 0.52, weight: .bold))
                        .foregroundColor(.white)
                        .transition(.scale.combined(with: .opacity))
                } else if hovering {
                    Image(systemName: "checkmark")
                        .font(.system(size: size * 0.5, weight: .bold))
                        .foregroundColor(color)
                        .transition(.opacity)
                }
            }
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.spring(response: 0.28, dampingFraction: 0.7), value: isOn)
        .animation(.easeOut(duration: 0.12), value: hovering)
        .help(isOn ? "标记为未完成" : "标记为完成")
    }
}

// MARK: - 小标签

struct TagChip: View {
    var text: String
    var color: Color? = nil
    var onDelete: (() -> Void)? = nil
    var compact: Bool = true

    var body: some View {
        let tone = color ?? Color.tagColor(for: text)
        HStack(spacing: 3) {
            Text(text)
                .scaledFont(compact ? 10.5 : 12, weight: .medium)
                .lineLimit(1)
            if let onDelete = onDelete {
                Button(action: onDelete) {
                    Image(systemName: "xmark")
                        .scaledFont(7, weight: .bold)
                }
                .buttonStyle(.plain)
                .foregroundColor(tone.opacity(0.75))
            }
        }
        .foregroundColor(tone)
        .padding(.horizontal, compact ? 5 : 8)
        .padding(.vertical, compact ? 1.5 : 3)
        .background(
            Capsule().fill(tone.opacity(0.12))
        )
    }
}

// MARK: - 日期胶囊

struct DueChip: View {
    var task: TodoTask

    var body: some View {
        if let label = task.dueLabel {
            let tone: Color = task.isOverdue ? Theme.danger : (task.isDueToday ? Theme.accent : Theme.subtleText)
            HStack(spacing: 3) {
                Image(systemName: task.isOverdue ? "exclamationmark.circle.fill" : "calendar")
                    .scaledFont(9, weight: .semibold)
                Text(label)
                    .scaledFont(10.5, weight: .medium)
            }
            .foregroundColor(tone)
        }
    }
}

// MARK: - 优先级旗标

struct PriorityFlag: View {
    var priority: Priority
    var showWhenNone: Bool = false

    var body: some View {
        if priority != .none || showWhenNone {
            Image(systemName: priority == .none ? "flag" : "flag.fill")
                .scaledFont(10, weight: .semibold)
                .foregroundColor(priority.color)
        }
    }
}

// MARK: - 卡片容器

struct Card<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Theme.cardBackground.opacity(0.75))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Theme.divider.opacity(0.5), lineWidth: 0.6)
            )
    }
}

// MARK: - 分节标题

struct FieldLabel: View {
    var text: String
    var icon: String? = nil

    var body: some View {
        HStack(spacing: 5) {
            if let icon = icon {
                Image(systemName: icon).scaledFont(10, weight: .semibold)
            }
            Text(text).scaledFont(11, weight: .semibold)
        }
        .foregroundColor(Theme.faintText)
    }
}

// MARK: - 空状态

struct EmptyStateView: View {
    var icon: String
    var title: String
    var message: String

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(Theme.accentSoft)
                    .frame(width: 62, height: 62)
                Image(systemName: icon)
                    .scaledFont(24, weight: .light)
                    .foregroundColor(Theme.accent)
            }
            Text(title)
                .scaledFont(14, weight: .semibold)
            Text(message)
                .scaledFont(12)
                .foregroundColor(Theme.subtleText)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 240)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 46)
    }
}

// MARK: - 圆形进度

struct ProgressRing: View {
    var progress: Double
    var size: CGFloat = 15
    var lineWidth: CGFloat = 2
    var color: Color = Theme.accent

    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(color.opacity(0.18), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.02, min(1, progress)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: size, height: size)
    }
}

// MARK: - 工具按钮样式

struct IconButtonStyle: ButtonStyle {
    var active: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaledFont(12, weight: .medium)
            .foregroundColor(active ? Theme.accent : Theme.subtleText)
            .frame(width: 26, height: 24)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(active ? Theme.accentSoft : (configuration.isPressed ? Theme.rowHover : Color.clear))
            )
            .contentShape(Rectangle())
    }
}
