import SwiftUI
import AppKit

// 离屏渲染主界面截图，用于视觉校验（不依赖屏幕录制权限）

@main
struct Shot {
    static func main() {
        // 使用独立数据目录，渲染过程绝不写用户真实的 store.json
        let previewDir = "/tmp/pandalist_preview"
        // 每次运行前清空：截图里的数据只能来自代码里的种子数据。
        // 否则上一次运行残留（或误拷进来的真实数据）会被渲染进 README 截图并推到 GitHub。
        try? FileManager.default.removeItem(atPath: previewDir)
        setenv("PANDALIST_STORE_DIR", previewDir, 1)
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = ShotRunner()
        app.delegate = delegate
        app.run()
    }
}

final class ShotRunner: NSObject, NSApplicationDelegate {
    private let store = TaskStore()
    private var window: NSWindow?
    private var scenes: [(String, () -> Void)] = []
    private var index = 0
    private let outputDir = "/tmp/ticklite_shots"
    private var winWidth: Double = 1160
    private var winHeight: Double = 740
    /// 渲染用的字号倍率，渲染结束会还原，避免污染真实 store.json
    private var originalScale: CGFloat = 1
    /// 渲染前的外观，结束同样还原
    private var originalAppearance: AppearanceMode = .system

    func applicationDidFinishLaunching(_ notification: Notification) {
        if CommandLine.arguments.contains("--dark") {
            originalAppearance = store.appearance
            store.appearance = .dark
            NSApp.appearance = NSAppearance(named: .darkAqua)
        } else if CommandLine.arguments.contains("--light") {
            // 系统处于深色模式时，仍需要一组浅色截图放进 README
            originalAppearance = store.appearance
            store.appearance = .light
            NSApp.appearance = NSAppearance(named: .aqua)
        }
        // 可选：--width 1240 --height 780，用于在指定窗口尺寸下校验布局
        if let i = CommandLine.arguments.firstIndex(of: "--width"),
           i + 1 < CommandLine.arguments.count,
           let v = Double(CommandLine.arguments[i + 1]) {
            winWidth = v
        }
        if let i = CommandLine.arguments.firstIndex(of: "--height"),
           i + 1 < CommandLine.arguments.count,
           let v = Double(CommandLine.arguments[i + 1]) {
            winHeight = v
        }
        // 可选：--font 1.45，按指定字号倍率渲染（结束时还原）
        originalScale = store.fontScale
        if let i = CommandLine.arguments.firstIndex(of: "--font"),
           i + 1 < CommandLine.arguments.count,
           let v = Double(CommandLine.arguments[i + 1]) {
            store.fontScale = CGFloat(v)
        }
        try? FileManager.default.createDirectory(atPath: outputDir, withIntermediateDirectories: true)

        scenes = [
            // 不修改任何状态，用于验证「启动后的默认页面」
            ("00_default", {}),
            ("01_today", {
                self.store.selection = .today
                self.store.selectedTaskID = self.store.tasks.first(where: { $0.hasSubtasks })?.id
            }),
            ("02_all_grouped", {
                self.store.selection = .all
                self.store.groupMode = .dueDate
                self.store.selectedTaskID = nil
            }),
            ("03_statistics", {
                self.store.selection = .statistics
                self.store.groupMode = .none
            }),
            ("04_list", {
                if let list = self.store.customLists.first {
                    self.store.selection = .list(list.id)
                    self.store.selectedTaskID = self.store.tasks.first(where: { $0.listID == list.id })?.id
                }
            }),
            ("05_completed", {
                self.store.selection = .completed
                self.store.selectedTaskID = self.store.tasks.first(where: { $0.isCompleted })?.id
            }),
            ("06_matrix", {
                self.store.selection = .matrix
                self.store.selectedTaskID = nil
            }),
            ("08_calendar", {
                self.store.selection = .calendar
                self.store.selectedTaskID = nil
            }),
            ("09_anniversary", {
                self.store.selection = .anniversary
                self.store.selectedTaskID = nil
            }),
            // 节假日展示：2 月春节假期与前后补班的周末
            ("10_calendar_holiday", {
                self.store.selection = .calendar
                self.store.calendarMonth = Calendar.current.date(from: DateComponents(year: 2026, month: 2, day: 1)) ?? Date()
                self.store.selectedTaskID = nil
            }),
            ("07_matrix_task", {
                self.store.selection = .matrix
                self.store.selectedTaskID = self.store.tasks.first(where: { !$0.isCompleted && $0.quadrant == .q2 })?.id
            })
        ]

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self.showNext() }
    }

    private func showNext() {
        guard index < scenes.count else {
            store.fontScale = originalScale
            store.appearance = originalAppearance
            store.saveNow()
            NSApp.terminate(nil)
            return
        }
        let scene = scenes[index]
        scene.1()

        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: winWidth, height: winHeight),
                             styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
                             backing: .buffered,
                             defer: false)
            w.title = "熊猫清单"
            w.isReleasedWhenClosed = false
            let hosting = NSHostingView(rootView: ContentView().environmentObject(store))
            hosting.frame = NSRect(x: 0, y: 0, width: winWidth, height: winHeight)
            w.contentView = hosting
            w.setFrame(NSRect(x: 100, y: 100, width: winWidth, height: winHeight), display: true)
            w.orderFrontRegardless()
            window = w
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) {
            self.snapshot(name: scene.0)
            self.index += 1
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { self.showNext() }
        }
    }

    private func snapshot(name: String) {
        guard let window = window, let view = window.contentView else { return }
        window.displayIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
            print("failed to create bitmap rep for \(name)")
            return
        }
        view.cacheDisplay(in: view.bounds, to: rep)
        guard let data = rep.representation(using: .png, properties: [:]) else {
            print("failed to encode png for \(name)")
            return
        }
        let path = "\(outputDir)/\(name).png"
        try? data.write(to: URL(fileURLWithPath: path))
        print("saved \(path) size=\(rep.pixelsWide)x\(rep.pixelsHigh)")
    }
}
