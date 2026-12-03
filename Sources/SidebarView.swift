import SwiftUI

// MARK: - 侧边栏

struct SidebarView: View {
    @EnvironmentObject var store: TaskStore

    @State private var editingList: TaskList? = nil
    @State private var isCreatingList = false

    var body: some View {
        VStack(spacing: 0) {
            List(selection: $store.selection) {
                Section {
                    smartRow(.today, icon: "star.circle.fill", color: Theme.accent, badge: store.count(for: .today), highlightBadge: store.overdueCount > 0)
                    smartRow(.tomorrow, icon: "sun.max", color: Color(hex: "F5A623"), badge: store.count(for: .tomorrow), highlightBadge: false)
                    smartRow(.week, icon: "calendar.badge.clock", color: Color(hex: "9B6BDF"), badge: store.count(for: .week), highlightBadge: false)
                    smartRow(.calendar, icon: "calendar", color: Color(hex: "00A9A5"), badge: store.count(for: .calendar), highlightBadge: false)
                    smartRow(.matrix, icon: "square.grid.2x2.fill", color: Color(hex: "E8684A"), badge: store.count(for: .matrix), highlightBadge: store.matrixCount(.q1) > 0)
                    smartRow(.all, icon: "tray.full", color: Color(hex: "64748B"), badge: store.count(for: .all), highlightBadge: false)
                    smartRow(.inbox, icon: "tray", color: Color(hex: "6B7280"), badge: store.count(for: .inbox), highlightBadge: false)
                    smartRow(.completed, icon: "checkmark.circle", color: Theme.success, badge: store.count(for: .completed), highlightBadge: false)
                    smartRow(.anniversary, icon: "party.popper.fill", color: Color(hex: "D946A8"), badge: store.count(for: .anniversary), highlightBadge: false)
                }

                Section(header: sectionHeader("我的清单")) {
                    ForEach(store.customLists) { list in
                        listRow(list)
                    }
                    Button {
                        isCreatingList = true
                    } label: {
                        HStack(spacing: 9) {
                            Image(systemName: "plus")
                                .scaledFont(11, weight: .semibold)
                                .frame(width: 18)
                            Text("新建清单")
                                .scaledFont(12.5)
                            Spacer()
                        }
                        .foregroundColor(Theme.subtleText)
                        .padding(.vertical, 3)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                Section {
                    HStack(spacing: 9) {
                        Image(systemName: "chart.bar.xaxis")
                            .scaledFont(12, weight: .semibold)
                            .foregroundColor(Theme.accent)
                            .frame(width: 18)
                        Text("统计")
                            .scaledFont(13)
                        Spacer()
                    }
                    .padding(.vertical, 3)
                    .tag(SidebarSelection.statistics)
                }
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
            .background(Theme.sidebarCanvas)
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
    }

    // MARK: 组成

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .scaledFont(10.5, weight: .semibold)
            .foregroundColor(Theme.faintText)
            .textCase(nil)
            .padding(.top, 6)
    }

    private func smartRow(_ sel: SidebarSelection, icon: String, color: Color, badge: Int, highlightBadge: Bool) -> some View {
        HStack(spacing: 9) {
            Image(systemName: icon)
                .scaledFont(12, weight: .semibold)
                .foregroundColor(color)
                .frame(width: 18)
            Text(sel.title)
                .scaledFont(13)
                .lineLimit(1)
            Spacer(minLength: 4)
            if badge > 0 {
                Text("\(badge)")
                    .scaledFont(10.5, weight: .medium)
                    .monospacedDigit()
                    .foregroundColor(highlightBadge ? Theme.danger : Theme.faintText)
            }
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
        .tag(sel)
    }

    private func listRow(_ list: TaskList) -> some View {
        let count = store.count(for: .list(list.id))
        return HStack(spacing: 9) {
            Image(systemName: list.icon)
                .scaledFont(11, weight: .semibold)
                .foregroundColor(list.color)
                .frame(width: 18)
            Text(list.name)
                .scaledFont(13)
                .lineLimit(1)
            Spacer(minLength: 4)
            if count > 0 {
                Text("\(count)")
                    .scaledFont(10.5, weight: .medium)
                    .monospacedDigit()
                    .foregroundColor(Theme.faintText)
            }
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
        .tag(SidebarSelection.list(list.id))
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
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(30), spacing: 8), count: 10), spacing: 8) {
                        ForEach(Theme.listIcons, id: \.self) { symbol in
                            Image(systemName: symbol)
                                .scaledFont(12, weight: .medium)
                                .foregroundColor(icon == symbol ? Color(hex: colorHex) : Theme.subtleText)
                                .frame(width: 28, height: 26)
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
        .frame(width: 340)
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
