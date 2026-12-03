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
    @FocusState private var addFocused: Bool

    private var tasks: [TodoTask] { store.matrixTasks(quadrant) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider().opacity(0.35)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 1) {
                    if tasks.isEmpty {
                        Text("暂无任务，可拖入或添加")
                            .scaledFont(10.5)
                            .foregroundColor(Theme.faintText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 12)
                    } else {
                        ForEach(tasks) { task in
                            MatrixRow(task: task, accent: quadrant.color)
                        }
                    }
                }
                .padding(.vertical, 3)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            addField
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
        }
        .padding(.horizontal, 9)
        .padding(.top, 8)
        .padding(.bottom, 6)
        .help("\(quadrant.title) · \(quadrant.hint)")
    }

    private var addField: some View {
        HStack(spacing: 5) {
            Image(systemName: "plus")
                .scaledFont(8.5, weight: .bold)
                .foregroundColor(addFocused ? quadrant.color : Theme.faintText)
            TextField("添加任务", text: $newTitle)
                .textFieldStyle(.plain)
                .scaledFont(11)
                .focused($addFocused)
                .onSubmit {
                    guard !newTitle.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                    store.addMatrixTask(newTitle, in: quadrant)
                    newTitle = ""
                    addFocused = true
                }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(Color(nsColor: .labelColor).opacity(0.03))
        .contentShape(Rectangle())
        .onTapGesture { addFocused = true }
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
