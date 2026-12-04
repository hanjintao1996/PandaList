import Foundation

// MARK: - 国家法定节假日

/// 一天的国家法定节假日安排。
/// 只保留真正放假的节日（元旦、春节、清明、劳动、端午、中秋、国庆）以及为它们补班的调休日，
/// 情人节、教师节这类不放假的日子不入库。
struct HolidayDay: Codable, Hashable, Identifiable {
    /// "2026-02-15"：用字符串而不是 Date，避免时区换算把日期挪一天
    var key: String
    var name: String
    /// true = 放假，false = 调休上班
    var isOffDay: Bool
    /// 备注：假期区间、补班安排
    var note: String

    var id: String { key + (isOffDay ? "-off" : "-work") }

    /// 卡片/格子里的一字标记
    var badge: String { isOffDay ? "休" : "班" }
}

/// 拉取并整理节假日数据。
/// 数据源 holiday-cn 按国务院办公厅每年发布的节假日安排整理，papers 字段保留了原文链接；
/// 主源走 GitHub raw，失败再走 jsDelivr CDN。
enum HolidayService {

    private static let urlTemplates = [
        "https://raw.githubusercontent.com/NateScarlet/holiday-cn/master/%d.json",
        "https://cdn.jsdelivr.net/gh/NateScarlet/holiday-cn@master/%d.json"
    ]

    struct Feed: Decodable {
        var year: Int?
        var papers: [String]?
        var days: [RawDay]

        struct RawDay: Decodable {
            var name: String
            var date: String
            var isOffDay: Bool
        }
    }

    enum FetchError: Error {
        /// 该年份的通知还没发布（404 或空数据），属于正常情况
        case notPublished
        case failed(String)
    }

    /// 拉取某一年的全部节假日安排
    static func fetch(year: Int) async throws -> [HolidayDay] {
        var lastError = "网络不可用"
        for template in urlTemplates {
            guard let url = URL(string: String(format: template, year)) else { continue }
            do {
                var request = URLRequest(url: url)
                request.timeoutInterval = 15
                request.cachePolicy = .reloadIgnoringLocalCacheData
                let (data, response) = try await URLSession.shared.data(for: request)
                let status = (response as? HTTPURLResponse)?.statusCode ?? -1
                if status == 404 { throw FetchError.notPublished }
                guard status == 200 else {
                    lastError = "HTTP \(status)"
                    continue
                }
                let feed = try JSONDecoder().decode(Feed.self, from: data)
                let days = build(feed.days, year: year)
                guard !days.isEmpty else { throw FetchError.notPublished }
                return days
            } catch let error as FetchError {
                if case .notPublished = error { throw error }
                lastError = "\(error)"
            } catch {
                lastError = error.localizedDescription
            }
        }
        throw FetchError.failed(lastError)
    }

    // MARK: 整理

    /// 把「逐天」的原始数据整理成带备注的安排：
    /// 放假日的备注写清假期区间与哪几天要补班，补班日的备注写清在为哪个假期上班。
    private static func build(_ raw: [Feed.RawDay], year: Int) -> [HolidayDay] {
        let prefix = "\(year)-"
        let valid = raw.filter { $0.date.hasPrefix(prefix) }
        guard !valid.isEmpty else { return [] }

        var byName: [String: [Feed.RawDay]] = [:]
        for day in valid { byName[day.name, default: []].append(day) }

        var result: [HolidayDay] = []
        for (name, list) in byName {
            let sorted = list.sorted { $0.date < $1.date }
            let offDates = sorted.filter(\.isOffDay).map(\.date)
            // 不放假的日子直接忽略：只有「有假可放」的节日才值得出现在日历上
            guard !offDates.isEmpty else { continue }
            let workDates = sorted.filter { !$0.isOffDay }.map(\.date)
            let span = spanLabel(offDates)
            let workText = workDates.isEmpty
                ? ""
                : workDates.map(shortDate).joined(separator: "、") + " 上班"

            for day in sorted where day.isOffDay {
                var parts = ["\(name)假期 \(span)"]
                if !workText.isEmpty { parts.append(workText) }
                result.append(HolidayDay(key: day.date, name: name, isOffDay: true,
                                         note: parts.joined(separator: " · ")))
            }
            for day in sorted where !day.isOffDay {
                let suffix = span.isEmpty ? "" : " · 假期 \(span)"
                result.append(HolidayDay(key: day.date, name: name, isOffDay: false,
                                         note: "\(name)调休上班\(suffix)"))
            }
        }
        return result.sorted { $0.key < $1.key }
    }

    /// ["2026-02-15" ... "2026-02-23"] → "2/15–2/23（9 天）"
    private static func spanLabel(_ dates: [String]) -> String {
        guard let first = dates.first, let last = dates.last else { return "" }
        if first == last { return shortDate(first) }
        return "\(shortDate(first))–\(shortDate(last))（\(dates.count) 天）"
    }

    /// "2026-02-15" → "2/15"
    private static func shortDate(_ key: String) -> String {
        let parts = key.split(separator: "-")
        guard parts.count == 3 else { return key }
        let month = Int(parts[1]) ?? 0
        let day = Int(parts[2]) ?? 0
        return "\(month)/\(day)"
    }
}
