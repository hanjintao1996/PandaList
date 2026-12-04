import SwiftUI
import Foundation

// MARK: - 纪念日模型

enum AnniversaryKind: String, Codable, CaseIterable, Identifiable {
    case solar
    case lunar

    var id: String { rawValue }

    var title: String {
        switch self {
        case .solar: return "公历"
        case .lunar: return "农历"
        }
    }
}

struct Anniversary: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var title: String
    var kind: AnniversaryKind = .solar
    /// 公历：纪念日所在的那一天；农历：该日期换算出的农历月/日即为纪念日
    var date: Date
    var isYearly: Bool = true
    var note: String = ""
    var colorHex: String = "E8684A"
    var symbol: String = "birthday.cake.fill"
    var createdAt: Date = Date()

    var color: Color { Color(hex: colorHex) }

    /// 农历月/日（从 date 换算，用于「每年」重复时找下一次公历日期）
    var lunarMonthDay: (month: Int, day: Int)? {
        AnniversaryUtils.lunarComponents(of: date)
    }

    /// 日期说明，例如「二月廿五（2027/4/1）」或「2027/8/21」
    func dateLabel(next: Date) -> String {
        let solar = AnniversaryUtils.solarString(next)
        if kind == .lunar, let md = AnniversaryUtils.lunarComponents(of: next) {
            return "\(AnniversaryUtils.lunarText(month: md.month, day: md.day))（\(solar)）"
        }
        return solar
    }
}

// MARK: - 计算工具

enum AnniversaryUtils {

    static var lunarCalendar: Calendar {
        var cal = Calendar(identifier: .chinese)
        cal.timeZone = TimeZone.current
        return cal
    }

    static func lunarComponents(of date: Date) -> (month: Int, day: Int)? {
        let c = lunarCalendar.dateComponents([.month, .day], from: date)
        guard let m = c.month, let d = c.day else { return nil }
        return (m, d)
    }

    static func solarString(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy/M/d"
        return f.string(from: date)
    }

    static let lunarMonthNames = ["正月", "二月", "三月", "四月", "五月", "六月",
                                  "七月", "八月", "九月", "十月", "冬月", "腊月"]
    static let lunarDayNames = ["初一", "初二", "初三", "初四", "初五", "初六", "初七", "初八", "初九", "初十",
                                "十一", "十二", "十三", "十四", "十五", "十六", "十七", "十八", "十九", "二十",
                                "廿一", "廿二", "廿三", "廿四", "廿五", "廿六", "廿七", "廿八", "廿九", "三十"]

    static func lunarText(month: Int, day: Int) -> String {
        let m = lunarMonthNames[min(max(month, 1), 12) - 1]
        let d = lunarDayNames[min(max(day, 1), 30) - 1]
        return "\(m)\(d)"
    }

    /// 下一次纪念日（从未过期的角度）。每年重复则滚动到今年/明年，一次性则返回原日期。
    static func nextOccurrence(of item: Anniversary, from today: Date = Date()) -> Date {
        let cal = Calendar.current
        let todayStart = cal.startOfDay(for: today)

        guard item.isYearly else { return cal.startOfDay(for: item.date) }

        switch item.kind {
        case .solar:
            let c = cal.dateComponents([.month, .day], from: item.date)
            for delta in [0, 1] {
                guard let year = cal.dateComponents([.year], from: todayStart).year else { continue }
                var comps = DateComponents()
                comps.year = year + delta
                comps.month = c.month
                comps.day = c.day
                if let candidate = cal.date(from: comps) {
                    let day = cal.startOfDay(for: candidate)
                    if day >= todayStart { return day }
                } else {
                    // 2 月 29 日等非法日期：退化为当年 3 月 1 日
                    var fallback = DateComponents()
                    fallback.year = year + delta
                    fallback.month = 3
                    fallback.day = 1
                    if let candidate = cal.date(from: fallback), cal.startOfDay(for: candidate) >= todayStart {
                        return cal.startOfDay(for: candidate)
                    }
                }
            }
            return todayStart

        case .lunar:
            guard let target = lunarComponents(of: item.date) else {
                return cal.startOfDay(for: item.date)
            }
            // 农历每年重复：逐日向后找农历月日匹配的那天（400 天内必然命中）
            for offset in 0...400 {
                guard let day = cal.date(byAdding: .day, value: offset, to: todayStart) else { continue }
                if let md = lunarComponents(of: day), md.month == target.month, md.day == target.day {
                    return day
                }
            }
            return cal.startOfDay(for: item.date)
        }
    }

    // MARK: 农历年份

    /// 农历年的标识。Apple 的 chinese calendar 年份是「60 甲子循环」，
    /// 两个日期只要 era + 循环年都相同，就是同一个农历年。
    static func lunarYearKey(of date: Date) -> (era: Int, year: Int)? {
        let c = lunarCalendar.dateComponents([.era, .year], from: date)
        guard let era = c.era, let year = c.year else { return nil }
        return (era, year)
    }

    /// 取 3 月 1 日取样：这天必然已过春节，得到的就是该公历年份对应的农历年
    private static func lunarYearKey(forGregorianYear year: Int) -> (era: Int, year: Int)? {
        var comps = DateComponents()
        comps.year = year
        comps.month = 3
        comps.day = 1
        guard let d = Calendar.current.date(from: comps) else { return nil }
        return lunarYearKey(of: d)
    }

    /// 干支（循环年 1 即甲子）
    private static func ganzhiText(cycleYear: Int) -> String {
        let stems = ["甲", "乙", "丙", "丁", "戊", "己", "庚", "辛", "壬", "癸"]
        let branches = ["子", "丑", "寅", "卯", "辰", "巳", "午", "未", "申", "酉", "戌", "亥"]
        let index = ((cycleYear - 1) % 60 + 60) % 60
        return stems[index % 10] + branches[index % 12]
    }

    static func ganzhi(forGregorianYear year: Int) -> String? {
        lunarYearKey(forGregorianYear: year).map { ganzhiText(cycleYear: $0.year) }
    }

    static func ganzhi(of date: Date) -> String? {
        lunarYearKey(of: date).map { ganzhiText(cycleYear: $0.year) }
    }

    /// 年份选择器里的文案，例如「2026 丙午」
    static func lunarYearLabel(_ year: Int) -> String {
        ganzhi(forGregorianYear: year).map { "\(year) \($0)" } ?? "\(year)"
    }

    /// 某个日期属于哪个农历年（用公历记年表示：1、2 月出生的人会回退一年）
    static func lunarYear(of date: Date) -> Int {
        let solarYear = Calendar.current.component(.year, from: date)
        guard let key = lunarYearKey(of: date) else { return solarYear }
        for candidate in [solarYear, solarYear - 1] {
            if let k = lunarYearKey(forGregorianYear: candidate),
               k.era == key.era, k.year == key.year {
                return candidate
            }
        }
        return solarYear
    }

    /// 农历（年、月、日）→ 公历日期。
    /// 该月没有三十时退回当月最后一天，此时 exact 为 false。
    static func solarDate(lunarYear: Int, month: Int, day: Int) -> (date: Date, exact: Bool)? {
        let cal = Calendar.current
        guard let key = lunarYearKey(forGregorianYear: lunarYear),
              var cursor = cal.date(from: DateComponents(year: lunarYear, month: 1, day: 1))
        else { return nil }

        var lastInMonth: Date?
        // 农历年最长 385 天，从当年 1 月 1 日起最多找 460 天
        for _ in 0..<460 {
            let c = lunarCalendar.dateComponents([.era, .year, .month, .day], from: cursor)
            if let era = c.era, let y = c.year, let m = c.month, let d = c.day,
               era == key.era, y == key.year {
                if m == month {
                    lastInMonth = cursor
                    if d == day { return (cursor, true) }
                }
            }
            guard let next = cal.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }
        return lastInMonth.map { ($0, false) }
    }

    static func weekdayText(_ date: Date) -> String {
        let names = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
        let w = Calendar.current.component(.weekday, from: date)
        return names[min(max(w, 1), 7) - 1]
    }

    /// 「丙午年四月廿五」
    static func lunarFullText(of date: Date) -> String? {
        guard let md = lunarComponents(of: date) else { return nil }
        let prefix = ganzhi(of: date).map { "\($0)年" } ?? ""
        return prefix + lunarText(month: md.month, day: md.day)
    }

    /// 距离下一次纪念日的天数（当天为 0）
    static func daysRemaining(_ item: Anniversary) -> Int {
        summary(of: item).days
    }

    /// 一次算出「天数 + 下一次日期」，避免卡片里重复做农历换算
    static func summary(of item: Anniversary, from today: Date = Date()) -> (days: Int, next: Date) {
        let cal = Calendar.current
        let next = nextOccurrence(of: item, from: today)
        let start = cal.startOfDay(for: today)
        return (cal.dateComponents([.day], from: start, to: next).day ?? 0, next)
    }

    /// 天数的大字号展示
    static func primaryValue(days: Int) -> String { "\(abs(days))" }

    static func weekHint(days: Int) -> String? {
        let d = abs(days)
        guard d >= 14 else { return nil }
        let weeks = d / 7
        let rest = d % 7
        return rest == 0 ? "\(weeks) 周" : "\(weeks) 周 \(rest) 天"
    }
}

// MARK: - 纪念日配色

extension Theme {
    static let anniversaryPalette = ["E8684A", "9B6BDF", "4B74F5", "2BB673",
                                     "D946A8", "F5A623", "00A9A5", "64748B"]

    /// 纪念日图标：全部使用矢量图形，不再用 emoji
    static let anniversarySymbols = ["birthday.cake.fill", "party.popper.fill", "leaf.fill",
                                     "heart.fill", "graduationcap.fill", "airplane",
                                     "house.fill", "pawprint.fill", "fork.knife", "star.fill"]
}
