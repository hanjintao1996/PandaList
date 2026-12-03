import Foundation

/// 开机启动（登录时自动打开）
///
/// 实现方式：在 `~/Library/LaunchAgents` 写一个用户级 LaunchAgent，登录时由 launchd 拉起。
/// 为什么不用另外两条路：
///  1. `SMAppService`（macOS 13+ 官方接口）要求应用以开发者证书正式签名，本应用是 ad-hoc 签名，注册会失败；
///  2. System Events 的「登录项」接口需要「自动化」隐私授权，会弹一个系统授权框，体验更差。
/// 写 plist 的方式无需任何权限，且只在登录时触发一次，不会重复拉起。
final class LaunchAtLogin: ObservableObject {
    static let shared = LaunchAtLogin()

    static let agentLabel = "com.pandalist.desktop.autostart"

    @Published private(set) var isEnabled: Bool = false
    /// 最近一次操作的结果描述，用于界面提示
    @Published private(set) var lastMessage: String? = nil

    private let fm = FileManager.default

    private var plistURL: URL {
        fm.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/\(Self.agentLabel).plist")
    }

    private var appPath: String {
        Bundle.main.bundleURL.path
    }

    private init() {
        isEnabled = fm.fileExists(atPath: plistURL.path)
    }

    func refresh() {
        isEnabled = fm.fileExists(atPath: plistURL.path)
    }

    /// 切换开关，返回操作后的状态
    @discardableResult
    func setEnabled(_ on: Bool) -> Bool {
        if on {
            let ok = enable()
            refresh()
            return ok
        } else {
            disable()
            refresh()
            return true
        }
    }

    // MARK: - 写入 / 移除

    @discardableResult
    private func enable() -> Bool {
        let path = appPath
        guard path.hasSuffix(".app") else {
            lastMessage = "当前不是以 .app 形式运行，无法设置开机启动"
            return false
        }

        let plist: [String: Any] = [
            "Label": Self.agentLabel,
            "ProgramArguments": ["/usr/bin/open", "-a", path],
            "RunAtLoad": true,
            "LimitLoadToSessionType": "Aqua",
            "ProcessType": "Interactive"
        ]

        do {
            try fm.createDirectory(at: plistURL.deletingLastPathComponent(),
                                   withIntermediateDirectories: true)
            let data = try PropertyListSerialization.data(fromPropertyList: plist,
                                                          format: .xml,
                                                          options: 0)
            try data.write(to: plistURL, options: .atomic)
            lastMessage = "已开启：登录后会自动打开熊猫清单"
            return true
        } catch {
            lastMessage = "设置失败：\(error.localizedDescription)"
            return false
        }
    }

    private func disable() {
        // 先卸载已加载的任务，再删文件
        let uid = getuid()
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        proc.arguments = ["bootout", "gui/\(uid)/\(Self.agentLabel)"]
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        try? proc.run()
        proc.waitUntilExit()

        try? fm.removeItem(at: plistURL)
        lastMessage = "已关闭：登录后不再自动打开"
    }

    // MARK: - 说明文案

    var agentPathDescription: String {
        "~/Library/LaunchAgents/\(Self.agentLabel).plist"
    }
}
