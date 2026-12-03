import SwiftUI
import UniformTypeIdentifiers

// MARK: - 四象限视图

struct MatrixView: View {
    @EnvironmentObject var store: TaskStore

    var body: some View {
        GeometryReader { geo in
            let spacing: CGFloat = 9
            let cardWidth = max(120, (geo.size.width - spacing) / 2)
            let cardHeight = max(120, (geo.size.height - spacing) / 2)

            VStack(spacing: spacing) {
                HStack(spacing: spacing) {
                    MatrixCard(quadrant: .q1)
                        .frame(width: cardWidth, height: cardHeight)
                    MatrixCard(quadrant: .q2)
                        .frame(width: cardWidth, height: cardHeight)
                }
                HStack(spacing: spacing) {
                    MatrixCard(quadrant: .q3)
                        .frame(width: cardWidth, height: cardHeight)
                    MatrixCard(quadrant: .q4)
                        .frame(width: cardWidth, height: cardHeight)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }
}

// MARK: - 单个象限

struct MatrixCard: View {
    let quadrant: Quadrant

    @EnvironmentObject var store: TaskStore
    @State private var newTitle = ""
    @State private var isTargeted = false
    /// 顶部输入框是否展开（点 + 或点空白格时展开）
    @State private var isAdding = false
    @State private var plusHovering = false
    @FocusState private var addFocused: Bool

    private var tasks: [TodoTask] { store.matrixTasks(quadrant) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider().opacity(0.35)

            ScrollViewReader { proxy in
                VStack(alignment: .leading, spacing: 0) {
                    if isAdding {
                        addField(proxy: proxy)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                        Divider().opacity(0.2)
                    }

                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 1) {
                            if tasks.isEmpty {
                                emptyHint
                            } else {
                                ForEach(tasks) { task in
                                    MatrixRow(task: task, accent: quadrant.color)
                                        .id(task.id)
                                }
                            }
                        }
                        .padding(.vertical, 3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(quadrant.color.opacity(isTargeted ? 0.12 : 0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(quadrant.color.opacity(isTargeted ? 0.6 : 0.18),
                              style: StrokeStyle(lineWidth: isTargeted ? 1.4 : 0.8, dash: isTargeted ? [4, 3] : []))
        )
        .contentShape(Rectangle())
        .onDrop(of: [UTType.text], delegate: MatrixDropDelegate(quadrant: quadrant,
                                                               store: store,
                                                               isTargeted: $isTargeted))
        .animation(.easeOut(duration: 0.12), value: isTargeted)
    }

    private var header: some View {
        HStack(spacing: 5) {
            Image(systemName: quadrant.symbol)
                .scaledFont(9.5, weight: .semibold)
                .foregroundColor(quadrant.color)
            Text("\(quadrant.rawValue)")
                .scaledFont(9, weight: .bold, design: .rounded)
                .foregroundColor(.white)
                .frame(width: 13, height: 13)
                .background(Circle().fill(quadrant.color))
            Text(quadrant.shortTitle)
                .scaledFont(11, weight: .semibold)
                .foregroundColor(Color(nsColor: .labelColor))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 2)
            Text("\(tasks.count)")
                .scaledFont(10, weight: .medium)
                .monospacedDigit()
                .foregroundColor(quadrant.color.opacity(0.85))
            addButton
        }
        .padding(.leading, 9)
        .padding(.trailing, 6)
        .padding(.top, 8)
        .padding(.bottom, 6)
        .help("\(quadrant.title) · \(quadrant.hint)")
    }

    /// 头部右侧的「+」：点开本象限的输入框；已展开时再点只是重新聚焦
    private var addButton: some View {
        Button {
            openAdd()
        } label: {
            Image(systemName: "plus")
                .scaledFont(10.5, weight: .bold)
                .foregroundColor(quadrant.color.opacity(isAdding ? 1 : (plusHovering ? 1 : 0.7)))
                .frame(width: 19, height: 19)
                .background(
                    RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                        .fill(quadrant.color.opacity(isAdding ? 0.16 : (plusHovering ? 0.12 : 0)))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { plusHovering = $0 }
        .help("在「\(quadrant.shortTitle)」新建任务")
    }

    private var emptyHint: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("暂无任务")
                .scaledFont(10.5)
                .foregroundColor(Theme.faintText)
            Text("点右上角 + 新建，或把任务拖进来")
                .scaledFont(10)
                .foregroundColor(Theme.faintText.opacity(0.8))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .onTapGesture { openAdd() }
    }

    /// 顶部就地输入：回车即创建，创建后输入框保持打开，可以连着录
    private func addField(proxy: ScrollViewProxy) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "plus")
                .scaledFont(9, weight: .bold)
                .foregroundColor(addFocused ? quadrant.color : Theme.faintText)

            TextField("新任务，回车添加", text: $newTitle)
                .textFieldStyle(.plain)
                .scaledFont(11.5)
                .focused($addFocused)
                .onSubmit { commit(proxy: proxy) }

            Button {
                closeAdd()
            } label: {
                Image(systemName: "xmark")
                    .scaledFont(8, weight: .semibold)
                    .foregroundColor(Theme.faintText)
                    .frame(width: 13, height: 13)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("收起（Esc）")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(quadrant.color.opacity(0.07))
        .contentShape(Rectangle())
        .onTapGesture { addFocused = true }
        .onExitCommand { closeAdd() }
    }

    private func openAdd() {
        if !isAdding {
            withAnimation(.easeOut(duration: 0.14)) { isAdding = true }
        }
        // 输入框插入视图树之后再抢焦点，否则聚焦会落空
        DispatchQueue.main.async { addFocused = true }
    }

    private func closeAdd() {
        withAnimation(.easeOut(duration: 0.12)) {
            isAdding = false
            newTitle = ""
        }
        addFocused = false
    }

    private func commit(proxy: ScrollViewProxy) {
        guard let task = store.addMatrixTask(newTitle, in: quadrant) else { return }
        newTitle = ""
        addFocused = true
        // 新任务按优先级排序后可能不在末尾，滚动过去让它可见
        DispatchQueue.main.async {
            withAnimation(.easeOut(duration: 0.2)) {
                proxy.scrollTo(task.id, anchor: .center)
            }
        }
    }
}

// MARK: - 象限内任务行

struct MatrixRow: View {
    let task: TodoTask
    var accent: Color

    @EnvironmentObject var store: TaskStore
    @State private var hovering = false

    private var isSelected: Bool { store.selectedTaskID == task.id }

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            TaskCheckbox(isOn: task.isCompleted, color: accent, size: 13) {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                    store.toggleCompletion(task.id)
                }
            }
            .padding(.top, 1.5)

            VStack(alignment: .leading, spacing: 2) {
                Text(task.title.isEmpty ? "未命名任务" : task.title)
                    .scaledFont(11.5)
                    .strikethrough(task.isCompleted, color: Theme.faintText)
                    .foregroundColor(task.isCompleted ? Theme.faintText : Color(nsColor: .labelColor))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                HStack(spacing: 5) {
                    if task.dueDate != nil {
                        DueChip(task: task)
                    }
                    if task.hasSubtasks {
                        HStack(spacing: 2) {
                            ProgressRing(progress: task.subtaskProgress, size: 8, lineWidth: 1.2,
                                         color: task.allSubtasksDone ? Theme.success : Theme.accent)
                            Text("\(task.completedSubtaskCount)/\(task.subtasks.count)")
                                .scaledFont(9)
                                .monospacedDigit()
                                .foregroundColor(Theme.faintText)
                        }
                    }
                    if task.quadrantOverride != nil {
                        Image(systemName: "hand.point.up.left")
                            .scaledFont(7.5)
                            .foregroundColor(Theme.faintText)
                            .help("手动指定象限")
                    }
                }
                .opacity(task.dueDate == nil && !task.hasSubtasks && task.quadrantOverride == nil ? 0 : 1)
            }

            Spacer(minLength: 2)

            if task.priority != .none {
                PriorityFlag(priority: task.priority)
                    .padding(.top, 2)
            }
        }
        .padding(.vertical, 4.5)
        .padding(.horizontal, 7)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(isSelected ? Theme.accent.opacity(0.12) : (hovering ? Theme.rowHover : Color.clear))
        )
        .contentShape(Rectangle())
        .onTapGesture { store.selectedTaskID = task.id }
        .onHover { hovering = $0 }
        .onDrag {
            NSItemProvider(object: task.id.uuidString as NSString)
        }
        .contextMenu {
            Button(task.isCompleted ? "标记为未完成" : "标记为完成") {
                store.toggleCompletion(task.id)
            }
            Menu("移动到象限") {
                ForEach(Quadrant.allCases) { q in
                    Button {
                        store.setQuadrant(q, for: task.id)
                    } label: {
                        if task.quadrant == q {
                            Label("\(q.rawValue) \(q.title)", systemImage: "checkmark")
                        } else {
                            Text("\(q.rawValue) \(q.title)")
                        }
                    }
                }
                Divider()
                Button("恢复自动判定") {
                    store.setQuadrant(nil, for: task.id)
                }
            }
            Divider()
            Button("删除任务", role: .destructive) {
                store.delete(task.id)
            }
        }
    }
}

// MARK: - 拖拽接收

struct MatrixDropDelegate: DropDelegate {
    let quadrant: Quadrant
    let store: TaskStore
    @Binding var isTargeted: Bool

    func validateDrop(info: DropInfo) -> Bool {
        info.hasItemsConforming(to: [UTType.text])
    }

    func dropEntered(info: DropInfo) {
        if !isTargeted { isTargeted = true }
    }

    func dropExited(info: DropInfo) {
        isTargeted = false
    }

    func performDrop(info: DropInfo) -> Bool {
        isTargeted = false
        guard let provider = info.itemProviders(for: [UTType.text]).first else { return false }
        provider.loadObject(ofClass: NSString.self) { object, _ in
            guard let text = object as? String, let id = UUID(uuidString: text) else { return }
            DispatchQueue.main.async {
                store.setQuadrant(quadrant, for: id)
                if let task = store.task(with: id) {
                    store.showToast("已移至「\(quadrant.title)」：\(task.title)")
                }
            }
        }
        return true
    }
}
