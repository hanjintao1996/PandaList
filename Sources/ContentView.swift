import SwiftUI
import AppKit

// MARK: - 主界面

struct ContentView: View {
    @EnvironmentObject var store: TaskStore
    @State private var isCreatingList = false

    /// 是否显示右侧详情栏。
    /// 四象限在未选中任务时不显示，让 2×2 网格独占全部宽度。
    private var showsDetail: Bool {
        guard store.isDetailVisible else { return false }
        if store.selection == .matrix {
            return store.selectedTask != nil
        }
        // 日历与纪念日都是整块内容，未选中任务时不占用右栏
        if store.selection == .calendar || store.selection == .anniversary {
            return store.selectedTask != nil
        }
        return true
    }

    var body: some View {
        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 196, ideal: 224, max: 280)
        } detail: {
            // 用 HSplitView 而不是 NavigationSplitView 的第三列：
            // 三列模式下无法只隐藏最后一列，强行把宽度压到 0 会导致
            // 侧边栏被撑大、右侧残留一条无效空白。
            HSplitView {
                TaskListView()
                    .frame(minWidth: 380, maxWidth: .infinity, maxHeight: .infinity)
                if showsDetail {
                    DetailPane()
                        .frame(minWidth: Theme.detailMinWidth(store.fontScale),
                               idealWidth: 350 + 90 * (store.fontScale - 1),
                               maxWidth: 440 + 120 * (store.fontScale - 1),
                               maxHeight: .infinity)
                }
            }
        }
        .navigationSplitViewStyle(.balanced)
        .frame(minWidth: Theme.minWindowWidth(store.fontScale),
               minHeight: Theme.minWindowHeight(store.fontScale))
        .environment(\.appFontScale, store.fontScale)
        .overlay(alignment: .bottom) { toastOverlay }
        .onAppear { store.applyAppearance() }
        .onChange(of: store.appearance) { _ in store.applyAppearance() }
        .onChange(of: store.newListToken) { _ in isCreatingList = true }
        .sheet(isPresented: $isCreatingList) {
            ListEditorSheet(mode: .create)
                .environmentObject(store)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            store.saveNow()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willResignActiveNotification)) { _ in
            store.saveNow()
        }
    }

    @ViewBuilder
    private var toastOverlay: some View {
        if let toast = store.toast {
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill")
                    .scaledFont(10)
                Text(toast)
                    .scaledFont(11.5, weight: .medium)
            }
            .foregroundColor(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                Capsule().fill(Color(nsColor: .darkGray).opacity(0.92))
            )
            .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
            .padding(.bottom, 18)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

// MARK: - 应用

#if !PREVIEW
@main
struct PandaListApp: App {
    @StateObject private var store = TaskStore()
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup("熊猫清单") {
            ContentView()
                .environmentObject(store)
                .frame(minWidth: Theme.minWindowWidth(store.fontScale),
                       minHeight: Theme.minWindowHeight(store.fontScale))
        }
        .defaultSize(width: 1160, height: 740)
        .commands {
            AppCommands(store: store)
        }
    }
}
#endif

// MARK: - 菜单命令

struct AppCommands: Commands {
    @ObservedObject var store: TaskStore
    @ObservedObject var login: LaunchAtLogin = LaunchAtLogin.shared

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button(store.selection == .anniversary ? "新建纪念日" : "新建任务") {
                if store.selection == .anniversary {
                    store.newAnniversaryToken += 1
                } else {
                    if store.selection == .statistics || store.selection == .calendar {
                        store.selection = .today
                    }
                    store.newTaskToken += 1
                }
            }
            .keyboardShortcut("n", modifiers: .command)

            Button("新建清单") {
                store.newListToken += 1
            }
            .keyboardShortcut("n", modifiers: [.command, .shift])
        }

        CommandGroup(after: .saveItem) {
            Button("搜索任务") {
                store.focusSearch()
            }
            .keyboardShortcut("f", modifiers: .command)

            Divider()

            Button("删除当前任务") {
                if let id = store.selectedTaskID {
                    store.delete(id)
                }
            }
            .keyboardShortcut(.delete, modifiers: .command)

            Button("标记当前任务为完成") {
                if let id = store.selectedTaskID {
                    store.toggleCompletion(id)
                }
            }
            .keyboardShortcut(.return, modifiers: .command)
        }

        CommandMenu("视图") {
            Group {
                Button("今天") { store.selection = .today }
                    .keyboardShortcut("1", modifiers: .command)
                Button("明天") { store.selection = .tomorrow }
                    .keyboardShortcut("2", modifiers: .command)
                Button("最近 7 天") { store.selection = .week }
                    .keyboardShortcut("3", modifiers: .command)
                Button("日历") { store.selection = .calendar }
                    .keyboardShortcut("8", modifiers: .command)
                Button("四象限") { store.selection = .matrix }
                    .keyboardShortcut("4", modifiers: .command)
                Button("所有任务") { store.selection = .all }
                    .keyboardShortcut("5", modifiers: .command)
                Button("收集箱") { store.selection = .inbox }
                    .keyboardShortcut("6", modifiers: .command)
                Button("纪念日") { store.selection = .anniversary }
                    .keyboardShortcut("9", modifiers: .command)
                Button("统计") { store.selection = .statistics }
                    .keyboardShortcut("7", modifiers: .command)
            }

            Divider()

            Button("显示 / 隐藏详情面板") {
                store.isDetailVisible.toggle()
            }
            .keyboardShortcut("i", modifiers: [.command, .option])

            Divider()

            Menu("字体大小") {
                ForEach(FontZoom.allCases) { zoom in
                    Button {
                        store.setFontZoom(zoom)
                    } label: {
                        if store.fontZoom == zoom {
                            Label(zoom.menuTitle, systemImage: "checkmark")
                        } else {
                            Text(zoom.menuTitle)
                        }
                    }
                }
                Divider()
                Button("放大") { store.stepFontZoom(1) }
                    .keyboardShortcut("=", modifiers: .command)
                Button("缩小") { store.stepFontZoom(-1) }
                    .keyboardShortcut("-", modifiers: .command)
                Button("恢复标准") { store.setFontZoom(.standard) }
                    .keyboardShortcut("0", modifiers: .command)
            }

            Divider()

            Group {
                Menu("排序方式") {
                    ForEach(SortMode.allCases) { mode in
                        Button(mode.title) { store.sortMode = mode }
                    }
                }

                Menu("分组方式") {
                    ForEach(GroupMode.allCases) { mode in
                        Button(mode.title) { store.groupMode = mode }
                    }
                }
            }

            Divider()

            Button("清空已完成任务") {
                store.clearCompleted()
            }
        }

        CommandGroup(after: .appInfo) {
            Button("设置…") {
                store.isShowingSettings = true
            }
            .keyboardShortcut(",", modifiers: .command)

            Divider()

            Toggle("登录时自动打开", isOn: Binding(
                get: { login.isEnabled },
                set: { newValue in
                    _ = login.setEnabled(newValue)
                    login.refresh()
                    if let msg = login.lastMessage {
                        store.showToast(msg)
                    }
                }
            ))
            .keyboardShortcut("l", modifiers: [.command, .shift])

            Divider()
        }
    }
}

// MARK: - AppDelegate

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 外观由 TaskStore.appearance 统一控制，见 ContentView.onAppear
    }
}
