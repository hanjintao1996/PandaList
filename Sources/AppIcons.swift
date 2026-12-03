import SwiftUI
import AppKit

// MARK: - 图标迁移

/// 早期版本把 emoji 直接存进了清单的 `icon` 和纪念日的 `symbol` 字段。
/// 现在统一改用矢量图标（SF Symbols），读取旧数据时按此表转换，避免用户已有数据变成空白。
enum IconMigrator {

    /// emoji → SF Symbol 名称
    private static let table: [String: String] = [
        // 清单 / 生活
        "❤️": "heart", "❤": "heart", "💙": "heart", "💚": "heart", "💛": "heart",
        "🎂": "birthday.cake", "🍰": "birthday.cake",
        "📚": "book", "📖": "book", "📕": "book",
        "✈️": "airplane", "✈": "airplane", "🛫": "airplane",
        "🏠": "house", "🏡": "house",
        "💼": "briefcase", "👔": "briefcase",
        "🛒": "cart", "🛍️": "cart", "🛍": "cart",
        "💡": "lightbulb",
        "⭐": "star", "🌟": "star", "✨": "star", "🌠": "star",
        "🎓": "graduationcap",
        "🎉": "party.popper", "🎊": "party.popper", "🎈": "balloon",
        "💐": "leaf", "🌿": "leaf", "🌸": "leaf", "🌱": "leaf",
        "🐼": "pawprint", "🐻": "pawprint", "🐶": "pawprint", "🐱": "pawprint",
        "🍔": "fork.knife", "🍜": "fork.knife", "🍱": "fork.knife",
        "☕️": "cup.and.saucer", "☕": "cup.and.saucer", "🍵": "cup.and.saucer",
        "📝": "square.and.pencil", "✏️": "pencil", "✏": "pencil",
        "📌": "pin", "📍": "pin", "🔖": "bookmark",
        "⚙️": "gearshape", "⚙": "gearshape", "🔧": "wrench.and.screwdriver",
        "💰": "dollarsign.circle", "💳": "creditcard", "💵": "banknote",
        "🏃": "figure.run", "🏋️": "figure.strengthtraining.traditional",
        "🎵": "music.note", "🎬": "film", "📷": "camera",
        "🌙": "moon.stars", "☀️": "sun.max", "☀": "sun.max",
        "🔥": "flame", "💧": "drop",
        "🧠": "brain.head.profile", "💊": "pills", "🏥": "cross.case",
        "📱": "iphone", "💻": "laptopcomputer", "🖥️": "desktopcomputer",
        "🎁": "gift", "🚗": "car", "🚇": "tram", "🚀": "paperplane"
    ]

    /// 把字段值规范成有效的 SF Symbol 名称。
    /// - 已是合法 symbol：原样返回
    /// - 是已知 emoji：映射成对应的 symbol
    /// - 其他未知值：回退到 `fallback`
    static func normalize(_ raw: String, fallback: String = "circle") -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if isValidSymbol(trimmed) { return trimmed }
        if let mapped = table[trimmed], isValidSymbol(mapped) { return mapped }
        // 去掉变体选择符再试一次（❤️ → ❤）
        let stripped = trimmed.replacingOccurrences(of: "\u{FE0F}", with: "")
        if let mapped = table[stripped], isValidSymbol(mapped) { return mapped }
        return fallback
    }

    /// 让 AppKit 校验名称，避免 Image(systemName:) 静默渲染成空白
    static func isValidSymbol(_ name: String) -> Bool {
        guard !name.isEmpty else { return false }
        return NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil
    }
}

// MARK: - 图标视图

/// 统一的图标渲染：矢量 SF Symbol，尺寸跟随全局字号缩放。
struct AppIconView: View {
    let name: String
    var size: CGFloat = 13
    var weight: Font.Weight = .regular
    var color: Color = .primary

    var body: some View {
        Image(systemName: IconMigrator.normalize(name))
            .scaledFont(size, weight: weight)
            .foregroundColor(color)
    }
}

/// 纪念日卡片左上角的小图标：放在半透明圆底上，线性图标在渐变背景上也能看清
struct AnniversaryBadge: View {
    let name: String
    var size: CGFloat = 11

    var body: some View {
        Image(systemName: IconMigrator.normalize(name, fallback: "star"))
            .scaledFont(size, weight: .semibold)
            .foregroundColor(.white)
            .frame(width: size + 9, height: size + 9)
            .background(Circle().fill(Color.white.opacity(0.20)))
    }
}

/// 空状态用的大号图标：圆形软底 + 渐变着色，替代原来的 emoji 插画
struct EmptyStateIcon: View {
    let name: String
    var size: CGFloat = 34
    var tint: Color = Theme.accent

    var body: some View {
        Image(systemName: IconMigrator.normalize(name, fallback: "sparkles"))
            .scaledFont(size, weight: .regular)
            .foregroundColor(tint)
            .frame(width: size * 1.9, height: size * 1.9)
            .background(
                Circle()
                    .fill(
                        LinearGradient(colors: [tint.opacity(0.16), tint.opacity(0.06)],
                                       startPoint: .topLeading,
                                       endPoint: .bottomTrailing)
                    )
            )
    }
}
