import SwiftUI

struct PresetEditorRoute: Identifiable {
    let id = UUID()
    let preset: Preset
    let isNew: Bool
}

/// 预设设置（L1）：8 条内置默认全开、可开关、可复制为自定义；自定义可增删改排序。
struct PresetsView: View {
    @EnvironmentObject private var container: AppContainer
    @State private var presets: [Preset] = []
    @State private var editorRoute: PresetEditorRoute?
    @State private var viewingBuiltin: Preset?
    @State private var editMode: EditMode = .inactive

    private var builtins: [Preset] {
        presets.filter { $0.isBuiltin }.sorted { ($0.sortOrder, $0.id) < ($1.sortOrder, $1.id) }
    }

    private var customs: [Preset] {
        presets.filter { !$0.isBuiltin }.sorted { ($0.sortOrder, $0.createdAt) < ($1.sortOrder, $1.createdAt) }
    }

    private var enabledBuiltinTokens: Int {
        builtins.filter { $0.enabledGlobally }.reduce(0) { $0 + TokenEstimator.estimate($1.content) }
    }

    var body: some View {
        List {
            Section {
                ForEach(builtins) { preset in
                    HStack(alignment: .center, spacing: Space.xs) {
                        Button {
                            viewingBuiltin = preset
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(preset.title)
                                    .font(QLFont.body)
                                    .foregroundStyle(Color.ink)
                                Text("约 \(TokenEstimator.estimate(preset.content)) tok · 只读，点开看全文")
                                    .font(QLFont.tiny)
                                    .foregroundStyle(Color.inkTertiary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        Toggle("", isOn: Binding(
                            get: { preset.enabledGlobally },
                            set: { setEnabled(preset, enabled: $0) }
                        ))
                        .labelsHidden()
                        .accessibilityLabel(preset.title)
                    }
                    .contextMenu {
                        Button {
                            viewingBuiltin = preset
                        } label: {
                            Label("查看全文", systemImage: "doc.text")
                        }
                        Button {
                            copyAsCustom(preset)
                        } label: {
                            Label("复制为自定义", systemImage: "plus.square.on.square")
                        }
                    }
                }
            } header: {
                HStack {
                    Text("内置预设（\(builtins.count) 条，默认全开）")
                    Spacer()
                    Button("恢复默认") { restoreDefaults() }
                        .font(QLFont.pill)
                }
            } footer: {
                Text("开启的内置预设合计约 \(enabledBuiltinTokens) tok（估算）。内置只读：要改请长按该行“复制为自定义”。")
            }

            Section {
                if customs.isEmpty {
                    Text("还没有自定义预设。可新增，或在上面长按某条内置预设“复制为自定义”。")
                        .font(QLFont.secondaryBody)
                        .foregroundStyle(Color.inkSecondary)
                }
                ForEach(customs) { preset in
                    HStack(alignment: .center, spacing: Space.xs) {
                        Button {
                            editorRoute = PresetEditorRoute(preset: preset, isNew: false)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(preset.title)
                                    .font(QLFont.body)
                                    .foregroundStyle(Color.ink)
                                Text("约 \(TokenEstimator.estimate(preset.content)) tok" + (preset.category.isEmpty ? "" : " · \(preset.category)"))
                                    .font(QLFont.tiny)
                                    .foregroundStyle(Color.inkTertiary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        Toggle("", isOn: Binding(
                            get: { preset.enabledGlobally },
                            set: { setEnabled(preset, enabled: $0) }
                        ))
                        .labelsHidden()
                        .accessibilityLabel(preset.title)
                    }
                    .contextMenu {
                        Button {
                            editorRoute = PresetEditorRoute(preset: preset, isNew: false)
                        } label: {
                            Label("编辑", systemImage: "pencil")
                        }
                        Button(role: .destructive) {
                            deletePreset(preset)
                        } label: {
                            Label("删除", systemImage: "trash")
                        }
                    }
                }
                .onMove { from, to in moveCustom(from: from, to: to) }
                .onDelete { offsets in deleteCustom(offsets: offsets) }

                Button {
                    addCustom()
                } label: {
                    Label("新增自定义预设", systemImage: "plus")
                }
            } header: {
                Text("自定义预设（\(customs.count)）")
            } footer: {
                Text("自定义排在内置之后。支持宏：{{char}} 当前发言者、{{user}} 你的称呼、{{story}} 故事标题。点右上角“排序”可拖动排序，左滑删除。")
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.canvasParchment)
        .navigationTitle("预设")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if !customs.isEmpty {
                    Button(editMode == .active ? "完成" : "排序") {
                        editMode = editMode == .active ? .inactive : .active
                    }
                }
            }
        }
        .environment(\.editMode, $editMode)
        .sheet(item: $editorRoute) { route in
            PresetEditorSheet(preset: route.preset, isNew: route.isNew) { reload() }
                .environmentObject(container)
        }
        .sheet(item: $viewingBuiltin) { preset in
            BuiltinPresetView(preset: preset) {
                copyAsCustom(preset)
            }
            .environmentObject(container)
        }
        .onAppear { reload() }
    }

    private func reload() {
        presets = container.database?.presets() ?? []
    }

    private func setEnabled(_ preset: Preset, enabled: Bool) {
        container.database?.setPresetEnabled(id: preset.id, enabled: enabled)
        reload()
    }

    private func restoreDefaults() {
        guard let db = container.database else { return }
        for preset in builtins {
            db.setPresetEnabled(id: preset.id, enabled: true)
        }
        reload()
    }

    private func copyAsCustom(_ preset: Preset) {
        guard let db = container.database else { return }
        let usedTitles = Set(customs.map { $0.title })
        var title = "\(preset.title) 副本"
        if usedTitles.contains(title) {
            title = "\(preset.title) 副本 \(customs.count + 1)"
        }
        let copy = PresetLibrary.makeCustom(
            title: String(title.prefix(30)),
            content: preset.content,
            category: preset.category,
            sortOrder: (customs.map { $0.sortOrder }.max() ?? 0) + 1
        )
        db.savePreset(copy)
        viewingBuiltin = nil
        reload()
    }

    private func addCustom() {
        let preset = PresetLibrary.makeCustom(
            title: "",
            content: "",
            category: "规则",
            sortOrder: (customs.map { $0.sortOrder }.max() ?? 0) + 1
        )
        editorRoute = PresetEditorRoute(preset: preset, isNew: true)
    }

    private func deletePreset(_ preset: Preset) {
        container.database?.deletePreset(id: preset.id)
        reload()
    }

    private func deleteCustom(offsets: IndexSet) {
        guard let db = container.database else { return }
        for index in offsets where index < customs.count {
            db.deletePreset(id: customs[index].id)
        }
        reload()
    }

    private func moveCustom(from source: IndexSet, to destination: Int) {
        guard let db = container.database, let first = source.first else { return }
        let moved = PresetLibrary.reorderedCustom(customs, moving: customs[first].id, to: destination > first ? destination - 1 : destination)
        for preset in moved {
            db.savePreset(preset)
        }
        reload()
    }
}

/// 内置预设全文（只读）+ 复制为自定义。
struct BuiltinPresetView: View {
    let preset: Preset
    let onCopy: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(preset.content)
                        .font(QLFont.body)
                        .foregroundStyle(Color.ink)
                        .lineSpacing(4)
                        .textSelection(.enabled)
                } header: {
                    Text("\(preset.title) · 约 \(TokenEstimator.estimate(preset.content)) tok")
                } footer: {
                    Text("内置预设只读，不能修改；可复制为自定义后再改。")
                }

                Section {
                    Button {
                        onCopy()
                        dismiss()
                    } label: {
                        Label("复制为自定义", systemImage: "plus.square.on.square")
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Color.canvasParchment)
            .navigationTitle(preset.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}

/// 自定义预设编辑器：名称 1–30 字、内容 1–2000 字、分类、宏提示。
struct PresetEditorSheet: View {
    let preset: Preset
    let isNew: Bool
    let onSaved: () -> Void

    @EnvironmentObject private var container: AppContainer
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var category = "规则"
    @State private var content = ""
    @State private var errorText: String?
    @State private var confirmDelete = false
    @State private var didLoad = false

    private let categories = ["规则", "文风", "逻辑", "其他"]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("名称（1–30 字）", text: $title)
                    Picker("分类", selection: $category) {
                        ForEach(categories, id: \.self) { item in
                            Text(item).tag(item)
                        }
                    }
                }

                Section {
                    TextEditor(text: $content)
                        .font(QLFont.body)
                        .frame(minHeight: 200)
                } header: {
                    Text("内容（1–2000 字，当前 \(content.count) 字）")
                } footer: {
                    Text("支持宏：{{char}} 当前发言者、{{user}} 你的称呼、{{story}} 故事标题；未知宏原样保留。避免与已启用预设直接矛盾；可在故事卡里按需关闭。")
                }

                if let errorText {
                    Section {
                        Text(errorText).foregroundStyle(Color.danger)
                    }
                }

                if !isNew {
                    Section {
                        Button("删除这个自定义预设", role: .destructive) {
                            confirmDelete = true
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.canvasParchment)
            .navigationTitle(isNew ? "新增自定义预设" : "编辑自定义预设")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") {
                        if save() { dismiss() }
                    }
                }
            }
            .confirmationDialog("删除预设「\(preset.title)」？", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("删除", role: .destructive) { deletePreset() }
                Button("取消", role: .cancel) {}
            } message: {
                Text("会同时清理故事卡对它的覆盖设置。")
            }
            .onAppear { load() }
        }
    }

    private func load() {
        guard !didLoad else { return }
        didLoad = true
        title = preset.title
        content = preset.content
        category = categories.contains(preset.category) ? preset.category : "其他"
        if preset.category.isEmpty { category = "规则" }
    }

    private func save() -> Bool {
        guard let db = container.database else { return false }
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedContent = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty, trimmedTitle.count <= 30 else {
            errorText = "名称需为 1–30 个字"
            return false
        }
        guard !trimmedContent.isEmpty, trimmedContent.count <= 2000 else {
            errorText = "内容需为 1–2000 个字（当前 \(trimmedContent.count) 字）"
            return false
        }
        var updated = preset
        updated.title = trimmedTitle
        updated.content = trimmedContent
        updated.category = category
        updated.isBuiltin = false
        updated.builtinKey = nil
        updated.updatedAt = Date()
        db.savePreset(updated)
        LogRing.shared.append(category: "db", message: "保存自定义预设「\(trimmedTitle)」")
        onSaved()
        return true
    }

    private func deletePreset() {
        container.database?.deletePreset(id: preset.id)
        onSaved()
        dismiss()
    }
}
