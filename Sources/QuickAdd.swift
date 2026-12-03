import Foundation

// MARK: - 快速添加解析
// 支持："明天 10:30 开会 !高 #工作"、"周五 19点 健身 #健康"、"12月8日 体检"、"后天 交报告"

enum QuickAdd {

    struct Result {
        var title: String = ""
        var due: Date? = nil
        var hasTime: Bool = false
        var priority: Priority = .none
        var tags: [String] = []
    }

    private static let weekdayMap: [String: Int] = [
        "一": 2, "二": 3, "三": 4, "四": 5, "五": 6, "六": 7, "日": 1, "天": 1, "七": 1
    ]

    static func parse(_ input: String) -> Result {
        var result = Result()
        var working = input

        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())

        // 1) 时间：10:30 / 10点 / 下午3点半
        var hour: Int? = nil
        var minute: Int = 0
        if let match = firstMatch(pattern: "(上午|下午|晚上|中午|凌晨)?\\s*(\\d{1,2})\\s*[:：点]\\s*(\\d{1,2})?\\s*分?(半)?",
                                  in: working) {
            let ns = working as NSString
            let period: String = match.range(at: 1).location != NSNotFound
                ? ns.substring(with: match.range(at: 1)) : ""
            var h = match.range(at: 2).location != NSNotFound
                ? (Int(ns.substring(with: match.range(at: 2))) ?? 0) : 0
            if match.range(at: 3).location != NSNotFound,
               let m = Int(ns.substring(with: match.range(at: 3))) {
                minute = m
            } else if match.range(at: 4).location != NSNotFound {
                minute = 30
            }
            if (period.contains("下午") || period.contains("晚上")) && h < 12 { h += 12 }
            if period.contains("中午") && h < 11 { h += 12 }
            hour = min(23, max(0, h))
            minute = min(59, max(0, minute))
            working = remove(match: match, from: working, force: true)
        }

        // 2) 日期：先看相对日，再看“M月D日”，最后看星期
        var resolvedDate: Date? = nil
        var dateFromWord = false

        if let m = firstMatch(pattern: "大后天", in: working) {
            resolvedDate = cal.date(byAdding: .day, value: 3, to: today)
            working = remove(match: m, from: working, force: false)
            dateFromWord = true
        } else if let m = firstMatch(pattern: "后天", in: working) {
            resolvedDate = cal.date(byAdding: .day, value: 2, to: today)
            working = remove(match: m, from: working, force: false)
            dateFromWord = true
        } else if let m = firstMatch(pattern: "明天|明日", in: working) {
            resolvedDate = cal.date(byAdding: .day, value: 1, to: today)
            working = remove(match: m, from: working, force: false)
            dateFromWord = true
        } else if let m = firstMatch(pattern: "今天|今日", in: working) {
            resolvedDate = today
            working = remove(match: m, from: working, force: false)
            dateFromWord = true
        } else if let m = firstMatch(pattern: "(\\d{1,3})\\s*天后", in: working) {
            let ns = working as NSString
            if let days = Int(ns.substring(with: m.range(at: 1))) {
                resolvedDate = cal.date(byAdding: .day, value: days, to: today)
                working = remove(match: m, from: working, force: false)
                dateFromWord = true
            }
        } else if let m = firstMatch(pattern: "(\\d{1,2})\\s*月\\s*(\\d{1,2})\\s*[日号]?", in: working) {
            let ns = working as NSString
            let month = Int(ns.substring(with: m.range(at: 1))) ?? 1
            let day = Int(ns.substring(with: m.range(at: 2))) ?? 1
            resolvedDate = makeDate(month: month, day: day, near: today, cal: cal)
            working = remove(match: m, from: working, force: false)
            dateFromWord = true
        } else if let m = firstMatch(pattern: "(下下周|下周|周|星期|礼拜)([一二三四五六日天七])", in: working) {
            let ns = working as NSString
            let prefix = ns.substring(with: m.range(at: 1))
            let dayChar = ns.substring(with: m.range(at: 2))
            if let target = weekdayMap[dayChar] {
                let current = cal.component(.weekday, from: today)
                if prefix == "下周" || prefix == "下下周" {
                    // 本周一为基准，下周 / 下下周再加 7 / 14 天
                    let daysFromMonday = (current + 5) % 7
                    let thisMonday = cal.date(byAdding: .day, value: -daysFromMonday, to: today) ?? today
                    let base = cal.date(byAdding: .day, value: prefix == "下周" ? 7 : 14, to: thisMonday) ?? today
                    let offset = (target - 2 + 7) % 7
                    resolvedDate = cal.date(byAdding: .day, value: offset, to: base)
                } else {
                    let delta = (target - current + 7) % 7
                    resolvedDate = cal.date(byAdding: .day, value: delta, to: today)
                }
                working = remove(match: m, from: working, force: false)
                dateFromWord = true
            }
        } else if let m = firstMatch(pattern: "(\\d{1,2})\\s*[日号]", in: working) {
            let ns = working as NSString
            if let day = Int(ns.substring(with: m.range(at: 1))) {
                let month = cal.component(.month, from: today)
                var candidate = makeDate(month: month, day: day, near: today, cal: cal)
                if candidate < today {
                    let nextMonth = cal.date(byAdding: .month, value: 1, to: today) ?? today
                    candidate = makeDate(month: cal.component(.month, from: nextMonth), day: day, near: today, cal: cal)
                }
                resolvedDate = candidate
                working = remove(match: m, from: working, force: false)
                dateFromWord = true
            }
        }

        // 3) 标签
        let nsWork = working as NSString
        let tagRegex = try? NSRegularExpression(pattern: "#([^\\s#]+)")
        if let matches = tagRegex?.matches(in: working, range: NSRange(location: 0, length: nsWork.length)) {
            for m in matches.reversed() {
                let tag = nsWork.substring(with: m.range(at: 1))
                if !tag.isEmpty { result.tags.insert(tag, at: 0) }
            }
            for m in matches.reversed() {
                working = remove(match: m, from: working, force: true)
            }
        }

        // 4) 优先级
        if let m = firstMatch(pattern: "!(高|中|低|1|2|3|!)", in: working) {
            let token = (working as NSString).substring(with: m.range(at: 1))
            switch token {
            case "高", "1", "!": result.priority = .high
            case "中", "2": result.priority = .medium
            case "低", "3": result.priority = .low
            default: break
            }
            working = remove(match: m, from: working, force: true)
        }

        // 5) 合并日期与时间
        if let h = hour {
            let base = resolvedDate ?? today
            var combined = DateUtils.combine(date: base, time: cal.date(from: DateComponents(hour: h, minute: minute)) ?? base)
            // 只给了时间且已经过去，顺延到明天，避免刚创建就逾期
            if !dateFromWord && combined < Date() {
                combined = cal.date(byAdding: .day, value: 1, to: combined) ?? combined
            }
            resolvedDate = combined
            result.hasTime = true
        }
        result.due = resolvedDate

        var trimmed = working.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.contains("  ") { trimmed = trimmed.replacingOccurrences(of: "  ", with: " ") }
        result.title = trimmed.isEmpty ? input.trimmingCharacters(in: .whitespacesAndNewlines) : trimmed
        return result
    }

    // MARK: 辅助

    private static func makeDate(month: Int, day: Int, near today: Date, cal: Calendar) -> Date {
        let year = cal.component(.year, from: today)
        var comps = DateComponents(year: year, month: month, day: day)
        if var date = cal.date(from: comps) {
            if date < cal.startOfDay(for: today) {
                comps.year = year + 1
                date = cal.date(from: comps) ?? date
            }
            return date
        }
        return today
    }

    private static func firstMatch(pattern: String, in text: String) -> NSTextCheckingResult? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(location: 0, length: (text as NSString).length)
        return regex.firstMatch(in: text, range: range)
    }

    /// 删除匹配片段；避免破坏中文语义（例如“今天的会议纪要”里的“今天”要保留）
    private static func remove(match: NSTextCheckingResult, from text: String, force: Bool) -> String {
        let ns = text as NSString
        let range = match.range
        guard range.location != NSNotFound, range.length > 0 else { return text }

        if !force {
            let isAtStart = range.location == 0
            let isAtEnd = range.location + range.length == ns.length

            if isAtStart && !isAtEnd {
                let nextIndex = range.location + range.length
                let next = ns.substring(with: NSRange(location: nextIndex, length: 1))
                // “今天的/明天的”保留原词，避免标题变成“的会议纪要”
                if ["的", "地", "得"].contains(next) { return text }
                return ns.replacingCharacters(in: range, with: " ")
            }
            if isAtEnd { return ns.replacingCharacters(in: range, with: " ") }

            let before = ns.substring(with: NSRange(location: range.location - 1, length: 1))
            let after = ns.substring(with: NSRange(location: range.location + range.length, length: 1))
            guard before.trimmingCharacters(in: .whitespaces).isEmpty,
                  after.trimmingCharacters(in: .whitespaces).isEmpty else { return text }
        }

        return ns.replacingCharacters(in: range, with: " ")
    }
}
