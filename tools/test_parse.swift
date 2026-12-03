import Foundation

@main
struct ParseTest {
    static func main() {
        let cases = [
            "明天 10:30 开会 !高 #工作",
            "周五 19点 健身 #健康",
            "后天 交报告",
            "今天的会议纪要",
            "10点 站会",
            "买菜",
            "下周一 提交方案 !中",
            "12月8日 体检"
        ]
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 HH:mm"

        for c in cases {
            let r = QuickAdd.parse(c)
            let due = r.due.map { f.string(from: $0) } ?? "无"
            print("输入: \(c)\n  标题=\(r.title) 日期=\(due) 时间=\(r.hasTime) 优先级=\(r.priority.short) 标签=\(r.tags)")
        }
    }
}
