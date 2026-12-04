import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - 侧边栏

struct SidebarView: View {
    @EnvironmentObject var store: TaskStore

    @State private var editingList: TaskList? = nil
    @State private var isCreatingList = false
    /// 正在拖拽的智能清单 id
    @State private var draggingItem: String? = nil
    /// 拖拽过程中的临时顺序：只在松手时一次性写回 store，避免拖动中反复触发全量刷新
    @State private var stagedOrder: [String]? = nil

    /// 拖拽中优先用临时顺序，松手后回落到已保存的顺序；隐藏项不参与显示
    private var displayItems: [SmartItem] {
        let raw = stagedOrder ?? store.sidebarOrder
        var items = raw.compactMap { SmartItem(rawValue: $0) }
        for item in SmartItem.allCases where !items.contains(item) { items.append(item) }
        return items.filter { !store.isSmartItemHidden($0) }
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 1) {
                    ForEach(displayItems) { item in
                        smartRow(item)
                            .onDrag {
                                withAnimation(.easeOut(duration: 0.12)) {
                                    draggingItem = item.rawValue
                                    stagedOrder = displayItems.map(\.rawValue)
                                }
                                return NSItemProvider(object: item.rawValue as NSString)
                            }
                            .onDrop(of: [.text],
                                    delegate: SidebarDropDelegate(target: item.rawValue,
                                                                  order: $stagedOrder,
                                                                  dragging: $draggingItem,
                                                                  onEnd: commitStagedOrder))
                    }

                    sectionHeader("我的清单")

                    ForEach(store.customLists) { list in
                        listRow(list)
                    }

                    newListRow

                    Divider()
                        .padding(.vertical, 5)

                    statisticsRow
                }
                .padding(.horizontal, 8)
                .padding(.top, 8)
                .padding(.bottom, 12)
            }
            .background(Theme.sidebarCanvas)

            Divider().opacity(0.5)
            settingsBar
        }
        .background(Theme.sidebarCanvas)
        .sheet(isPresented: $isCreatingList) {
            ListEditorSheet(mode: .create)
                .environmentObject(store)
        }
        .sheet(item: $editingList) { list in
            ListEditorSheet(mode: .edit(list))
                .environmentObject(store)
        }
        .sheet(isPresented: $store.isShowingSettings) {
            SettingsSheet()
                .environmentObject(store)
                .environment(\.appFontScale, store.fontScale)
        }
    }

    // MARK: 左下角设置入口

    private var settingsBar: some View {
        HStack(spacing: 2) {
            Button {
                store.isShowingSettings = true
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "gearshape")
                        .scaledFont(12, weight: .medium)
                        .frame(width: 18)
                    Text("设置")
                        .scaledFont(12.5)
                    Spacer(minLength: 0)
                    Text(store.fontZoom.title)
                        .scaledFont(10)
                        .foregroundColor(Theme.faintText)
                }
                .foregroundColor(Theme.subtleText)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(SidebarBarButtonStyle())
            .help("外观与字号设置")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(Theme.sidebarCanvas)
    }

    // MARK: 组成

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .scaledFont(10.5, weight: .semibold)
            .foregroundColor(Theme.faintText)
            .padding(.horizontal, 8)
            .padding(.top, 10)
            .padding(.bottom, 3)
    }

    /// 松手后把临时顺序写回 store（一次写入，只触发一次保存与刷新）。
    /// 临时序列里只有可见项，隐藏项按原有相对顺序补在末尾，重新显示时才不会丢顺序。
    private func commitStagedOrder() {
        if let staged = stagedOrder {
            let visibleSet = Set(staged)
            let merged = staged + store.sidebarOrder.filter { !visibleSet.contains($0) }
            if merged != store.sidebarOrder { store.sidebarOrder = merged }
        }
        stagedOrder = nil
        draggingItem = nil
    }

    /// 拖拽被中途取消（拖到窗口外、按 Esc）时不会有 performDrop，
    /// 这里在下次点击时把临时状态清掉，避免界面顺序和已保存顺序不一致。
    private func resetDragState() {
        guard draggingItem != nil || stagedOrder != nil else { return }
        stagedOrder = nil
        draggingItem = nil
    }

    private func select(_ selection: SidebarSelection) {
        resetDragState()
        store.selection = selection
    }

    private func smartRow(_ item: SmartItem) -> some View {
        let badge = store.count(for: item.selection)
        let selected = store.selection == item.selection
        let highlight: Bool = {
            switch item {
            case .today: return store.overdueCount > 0
            case .matrix: return store.matrixCount(.q1) > 0
            default: return false
            }
        }()
        return SidebarRow(selected: selected) {
            select(item.selection)
        } content: {
            HStack(spacing: 9) {
                Image(systemName: item.icon)
                    .scaledFont(12, weight: .semibold)
                    .foregroundColor(selected ? Color.white : item.color)
                    .frame(width: 18)
                Text(item.title)
                    .scaledFont(13)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if badge > 0 {
                    Text("\(badge)")
                        .scaledFont(10.5, weight: .medium)
                        .monospacedDigit()
                        .foregroundColor(selected ? Color.white.opacity(0.85)
                                                  : (highlight ? Theme.danger : Theme.faintText))
                }
            }
        }
    }

    private func listRow(_ list: TaskList) -> some View {
        let count = store.count(for: .list(list.id))
        let selected = store.selection == .list(list.id)
        return SidebarRow(selected: selected) {
            select(.list(list.id))
        } content: {
            HStack(spacing: 9) {
                Image(systemName: list.icon)
                    .scaledFont(11, weight: .semibold)
                    .foregroundColor(selected ? Color.white : list.color)
                    .frame(width: 18)
                Text(list.name)
                    .scaledFont(13)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if count > 0 {
                    Text("\(count)")
                        .scaledFont(10.5, weight: .medium)
                        .monospacedDigit()
                        .foregroundColor(selected ? Color.white.opacity(0.85) : Theme.faintText)
                }
            }
        }
        .contextMenu {
            Button("重命名 / 修改") { editingList = list }
            Button("清空已完成任务") {
                let ids = store.tasks.filter { $0.isCompleted && $0.listID == list.id }.map { $0.id }
                store.deleteTasks(ids: ids)
                store.showToast("已清理 \(ids.count) 条已完成任务")
            }
            Divider()
            Button("删除清单", role: .destructive) {
                store.deleteList(list.id)
            }
        }
    }

    private var newListRow: some View {
        SidebarRow(selected: false) {
            resetDragState()
            isCreatingList = true
        } content: {
            HStack(spacing: 9) {
                Image(systemName: "plus")
                    .scaledFont(11, weight: .semibold)
                    .frame(width: 18)
                Text("新建清单")
                    .scaledFont(12.5)
                Spacer(minLength: 0)
            }
            .foregroundColor(Theme.subtleText)
        }
    }

    private var statisticsRow: some View {
        let selected = store.selection == .statistics
        return SidebarRow(selected: selected) {
            select(.statistics)
        } content: {
            HStack(spacing: 9) {
                Image(systemName: "chart.bar.xaxis")
                    .scaledFont(12, weight: .semibold)
                    .foregroundColor(selected ? Color.white : Theme.accent)
                    .frame(width: 18)
                Text("统计")
                    .scaledFont(13)
                Spacer(minLength: 0)
            }
        }
    }
}

// MARK: - 侧边栏行容器
//
// 不用系统 List(selection:)：它和行上的 onDrag/onDrop 组合时会吞掉单击选择，
// 表现为「点侧边栏没反应」。这里自绘行，点击走 onTapGesture，拖拽走 onDrag，
// 两者互不干扰，也省掉了 List 的重型包装，滚动与点击都更跟手。

struct SidebarRow<Content: View>: View {
    let selected: Bool
    let action: () -> Void
    @ViewBuilder let content: Content

    @State private var hovering = false

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(selected ? Theme.accent
                                   : (hovering ? Theme.rowHover : Color.clear))
            )
            .foregroundColor(selected ? .white : Color(nsColor: .labelColor))
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .onTapGesture { action() }
    }
}

// MARK: - 清单编辑面板

struct ListEditorSheet: View {
    enum Mode {
        case create
        case edit(TaskList)

        var isEdit: Bool {
            if case .edit = self { return true }
            return false
        }
    }

    @EnvironmentObject var store: TaskStore
    @Environment(\.dismiss) private var dismiss

    let mode: Mode

    @State private var name: String = ""
    @State private var colorHex: String = Theme.listPalette[0]
    @State private var icon: String = Theme.listIcons[0]
    @FocusState private var nameFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(mode.isEdit ? "编辑清单" : "新建清单")
                    .scaledFont(14, weight: .semibold)
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 14)

            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    FieldLabel(text: "名称")
                    HStack(spacing: 8) {
                        Image(systemName: icon)
                            .scaledFont(12, weight: .semibold)
                            .foregroundColor(Color(hex: colorHex))
                            .frame(width: 18)
                        TextField("例如：工作", text: $name)
                            .textFieldStyle(.plain)
                            .scaledFont(13)
                            .focused($nameFocused)
                            .onSubmit { commit() }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color(nsColor: .textBackgroundColor))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Theme.divider, lineWidth: 0.6)
                    )
                }

                VStack(alignment: .leading, spacing: 8) {
                    FieldLabel(text: "颜色")
                    HStack(spacing: 8) {
                        ForEach(Theme.listPalette, id: \.self) { hex in
                            Circle()
                                .fill(Color(hex: hex))
                                .frame(width: 20, height: 20)
                                .overlay(
                                    Circle()
                                        .strokeBorder(Color.primary.opacity(colorHex == hex ? 0.6 : 0), lineWidth: 1.6)
                                        .padding(-3)
                                )
                                .onTapGesture { colorHex = hex }
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    FieldLabel(text: "图标")
                    // 用自适应列宽而不是固定 10 列：图标格子随字号缩放后，
                    // 固定列数会把内容撑得比面板还宽，导致整块内容被居中裁掉
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: Theme.metric(30, store.fontScale),
                                                           maximum: Theme.metric(36, store.fontScale)),
                                                  spacing: 8,
                                                  alignment: .leading)],
                              alignment: .leading,
                              spacing: 8) {
                        ForEach(Theme.listIcons, id: \.self) { symbol in
                            Image(systemName: symbol)
                                .scaledFont(12, weight: .medium)
                                .foregroundColor(icon == symbol ? Color(hex: colorHex) : Theme.subtleText)
                                .frame(width: Theme.metric(28, store.fontScale),
                                       height: Theme.metric(26, store.fontScale))
                                .background(
                                    RoundedRectangle(cornerRadius: 6)
                                        .fill(icon == symbol ? Color(hex: colorHex).opacity(0.12) : Color.clear)
                                )
                                .onTapGesture { icon = symbol }
                        }
                    }
                }
            }
            .padding(.horizontal, 20)

            Divider().padding(.top, 18)

            HStack(spacing: 10) {
                if mode.isEdit {
                    Button(role: .destructive) {
                        if case .edit(let list) = mode {
                            store.deleteList(list.id)
                        }
                        dismiss()
                    } label: {
                        Text("删除")
                            .scaledFont(12)
                            .foregroundColor(Theme.danger)
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                Button("取消") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("保存") { commit() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(16)
        }
        .frame(width: 380 + 40 * (store.fontScale - 1))
        .onAppear {
            if case .edit(let list) = mode {
                name = list.name
                colorHex = list.colorHex
                icon = list.icon
            }
            nameFocused = true
        }
    }

    private func commit() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if case .edit(let list) = mode {
            var updated = list
            updated.name = trimmed
            updated.colorHex = colorHex
            updated.icon = icon
            store.updateList(updated)
        } else {
            let list = store.addList(name: trimmed, colorHex: colorHex, icon: icon)
            store.selection = .list(list.id)
        }
        dismiss()
    }
}

// MARK: - 侧边栏拖拽重排

struct SidebarDropDelegate: DropDelegate {
    let target: String
    /// 拖拽期间的临时顺序（nil 表示当前没有拖拽）
    @Binding var order: [String]?
    @Binding var dragging: String?
    /// 松手后回调，用于把临时顺序一次性提交
    let onEnd: () -> Void

    func dropEntered(info: DropInfo) {
        guard let dragging, dragging != target,
              var next = order,
              let from = next.firstIndex(of: dragging),
              let to = next.firstIndex(of: target) else { return }
        let moved = next.remove(at: from)
        // 删除后目标元素会前移一位时，插入点仍是 to（相当于落在它后面）
        next.insert(moved, at: min(to, next.count))
        order = next
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        dragging = nil
        onEnd()
        return true
    }

    func dropExited(info: DropInfo) {
        // 拖出单元格不做处理，保持在 dropEntered 里累积的顺序
    }
}

// MARK: - 侧边栏按钮样式

struct SidebarBarButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        SidebarBarButtonBody(configuration: configuration)
    }
}

private struct SidebarBarButtonBody: View {
    let configuration: SidebarBarButtonStyle.Configuration
    @State private var hovering = false

    var body: some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color(nsColor: .labelColor)
                        .opacity(configuration.isPressed ? 0.14 : (hovering ? 0.07 : 0)))
            )
            .onHover { hovering = $0 }
    }
}

// MARK: - 设置面板

struct SettingsSheet: View {
    @EnvironmentObject var store: TaskStore
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var login = LaunchAtLogin.shared

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("设置")
                    .scaledFont(15, weight: .semibold)
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .scaledFont(15)
                        .foregroundColor(Theme.faintText)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 12)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    appearanceBlock
                    fontBlock
                    Divider()
                    sidebarBlock
                    Divider()
                    startupBlock
                    dataBlock
                }
                .padding(20)
            }

            Divider()

            HStack {
                Spacer()
                Button("完成") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(14)
        }
        // 面板尺寸跟随字号，避免大字号下内容挤成滚动条
        .frame(width: 400 + 30 * (store.fontScale - 1),
               height: 742 + 225 * (store.fontScale - 1))
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear {
            login.refresh()
        }
    }

    // MARK: 外观

    private var appearanceBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            blockTitle("外观")
            HStack(spacing: 8) {
                ForEach(AppearanceMode.allCases) { mode in
                    let active = store.appearance == mode
                    Button {
                        store.appearance = mode
                    } label: {
                        VStack(spacing: 7) {
                            Image(systemName: mode.icon)
                                .scaledFont(15, weight: .regular)
                            Text(mode.title)
                                .scaledFont(11)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(active ? Theme.accent.opacity(0.14)
                                             : Color(nsColor: .controlBackgroundColor))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(active ? Theme.accent : Theme.divider.opacity(0.8),
                                              lineWidth: active ? 1.4 : 0.8)
                        )
                        .foregroundColor(active ? Theme.accent : Color(nsColor: .labelColor))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: 字号

    private var fontBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                blockTitle("字体大小")
                Spacer()
                Text("\(Int((store.fontScale * 100).rounded()))%")
                    .scaledFont(11, weight: .medium)
                    .monospacedDigit()
                    .foregroundColor(Theme.subtleText)
            }

            Slider(value: Binding(
                get: { Double(store.fontZoom.rawValue) },
                set: { value in
                    store.setFontZoom(FontZoom(rawValue: Int(value.rounded())) ?? .standard)
                }
            ), in: 0...Double(FontZoom.allCases.count - 1), step: 1)

            HStack(spacing: 0) {
                ForEach(FontZoom.allCases) { zoom in
                    Text(zoom.title)
                        .scaledFont(9.5)
                        .foregroundColor(store.fontZoom == zoom ? Theme.accent : Theme.faintText)
                    if zoom != FontZoom.allCases.last { Spacer(minLength: 0) }
                }
            }

            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .scaledFont(13)
                        .foregroundColor(Theme.success)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("整理这周的工作笔记")
                            .scaledFont(13)
                        Text("今天 18:00 · 工作")
                            .scaledFont(10.5)
                            .foregroundColor(Theme.subtleText)
                    }
                    Spacer(minLength: 0)
                }
                Text("上面这行就是列表里的实际字号，拖动滑块即可预览。")
                    .scaledFont(9.5)
                    .foregroundColor(Theme.faintText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
        }
    }

    // MARK: 侧边栏

    private var sidebarBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                blockTitle("侧边栏")
                Spacer()
                Text("\(store.visibleSmartItems.count)/\(SmartItem.allCases.count) 显示中")
                    .scaledFont(10)
                    .monospacedDigit()
                    .foregroundColor(Theme.faintText)
            }
            Text("点一下即可隐藏或显示某一项")
                .scaledFont(10)
                .foregroundColor(Theme.faintText)

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 76 * store.fontScale), spacing: 6)], alignment: .leading, spacing: 6) {
                ForEach(store.orderedSmartItems) { item in
                    let hidden = store.isSmartItemHidden(item)
                    Button {
                        store.setSmartItemHidden(item, hidden: !hidden)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: item.icon)
                                .scaledFont(9, weight: .semibold)
                                .foregroundColor(hidden ? Theme.faintText : item.color)
                            Text(item.title)
                                .scaledFont(10.5)
                                .foregroundColor(hidden ? Theme.faintText : Color(nsColor: .labelColor))
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(hidden ? Color(nsColor: .labelColor).opacity(0.03)
                                             : item.color.opacity(0.10))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .strokeBorder(hidden ? Theme.divider.opacity(0.9) : item.color.opacity(0.28),
                                              style: StrokeStyle(lineWidth: 0.8, dash: hidden ? [3, 2] : []))
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(hidden ? "点击显示「\(item.title)」" : "点击隐藏「\(item.title)」")
                }
            }
        }
    }

    // MARK: 启动

    private var startupBlock: some View {
        Toggle(isOn: Binding(
            get: { login.isEnabled },
            set: { newValue in
                _ = login.setEnabled(newValue)
                login.refresh()
                if let msg = login.lastMessage {
                    store.showToast(msg)
                }
            }
        )) {
            VStack(alignment: .leading, spacing: 2) {
                Text("登录时自动打开")
                    .scaledFont(12)
                Text("下次登录 macOS 后自动启动熊猫清单")
                    .scaledFont(10)
                    .foregroundColor(Theme.faintText)
            }
        }
        .toggleStyle(.switch)
    }

    // MARK: 数据

    private var dataBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            blockTitle("数据")
            HStack(spacing: 7) {
                Image(systemName: "folder")
                    .scaledFont(11)
                    .foregroundColor(Theme.subtleText)
                Text(store.storeDirectoryURL.path)
                    .scaledFont(10)
                    .foregroundColor(Theme.subtleText)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 4)
                Button("在 Finder 中显示") {
                    NSWorkspace.shared.selectFile(nil,
                                                  inFileViewerRootedAtPath: store.storeDirectoryURL.path)
                }
                .buttonStyle(.link)
                .scaledFont(10.5)
            }
            Text("任务、清单、纪念日与偏好设置都存在本机这个文件夹里，不上传任何服务器。")
                .scaledFont(9.5)
                .foregroundColor(Theme.faintText)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 4) {
                Text("版本 \(appVersion)")
                    .scaledFont(9.5)
                    .foregroundColor(Theme.faintText)
                    .monospacedDigit()
                Text("· 更新后若界面没变化，⌘Q 退出再打开即可")
                    .scaledFont(9.5)
                    .foregroundColor(Theme.faintText.opacity(0.75))
            }
        }
    }

    /// 构建时把提交号写进 CFBundleVersion，界面上能确认装的是哪一版
    private var appVersion: String {
        let v = (Bundle.main.infoDictionary?["CFBundleVersion"] as? String) ?? ""
        return v.isEmpty || v == "1" ? "开发版" : v
    }

    private func blockTitle(_ text: String) -> some View {
        Text(text)
            .scaledFont(12, weight: .semibold)
            .foregroundColor(Color(nsColor: .labelColor))
    }
}
