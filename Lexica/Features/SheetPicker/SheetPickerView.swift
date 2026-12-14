import SwiftUI
import SwiftData

struct SheetPickerView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(SheetSelectionStore.self) private var selectionStore

    @Query(sort: \WordSheet.createdAt, order: .forward) private var sheets: [WordSheet]

    @State private var showAdd = false
    @State private var renamingSheet: WordSheet?
    @State private var renameText: String = ""
    @State private var resettingSheet: WordSheet?
    @State private var deletingSheet: WordSheet?
    @State private var syncingIDs: Set<UUID> = []
    @State private var isAddingBundled = false
    @State private var syncError: String?
    @State private var syncMessage: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    selectionRow(label: "全シート",
                                 detail: "\(totalWordCount) 語",
                                 selected: selectionStore.selection == .all) {
                        selectionStore.selection = .all
                        dismiss()
                    }
                }

                if !sheets.isEmpty {
                    Section("シート") {
                        ForEach(sheets) { sheet in
                            sheetRow(sheet)
                        }
                    }
                }

                Section {
                    Button {
                        showAdd = true
                    } label: {
                        Label("シートを追加", systemImage: "plus.circle.fill")
                            .foregroundStyle(Theme.accent)
                    }

                    if !hasBundledSheet {
                        Button {
                            Task { await addBundledSheet() }
                        } label: {
                            HStack {
                                Label("「\(BundledWordList.name)」を追加", systemImage: "books.vertical.fill")
                                    .foregroundStyle(Theme.accent)
                                if isAddingBundled {
                                    Spacer()
                                    ProgressView()
                                }
                            }
                        }
                        .disabled(isAddingBundled)
                    }
                }

                if let syncError {
                    Section {
                        Text(syncError)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }
                if let syncMessage {
                    Section {
                        Text(syncMessage)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("シート")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完了") { dismiss() }
                }
            }
            .sheet(isPresented: $showAdd) {
                AddSheetView()
            }
            .alert("名前を変更", isPresented: Binding(
                get: { renamingSheet != nil },
                set: { if !$0 { renamingSheet = nil } }
            )) {
                TextField("シート名", text: $renameText)
                Button("キャンセル", role: .cancel) { renamingSheet = nil }
                Button("保存") {
                    if let sheet = renamingSheet {
                        let trimmed = renameText.trimmingCharacters(in: .whitespaces)
                        if !trimmed.isEmpty { sheet.name = trimmed }
                    }
                    renamingSheet = nil
                }
            }
            .alert("全削除して再取得しますか？", isPresented: Binding(
                get: { resettingSheet != nil },
                set: { if !$0 { resettingSheet = nil } }
            ), presenting: resettingSheet) { sheet in
                Button("キャンセル", role: .cancel) {}
                Button("全削除して再取得", role: .destructive) {
                    Task { await resetAndSync(sheet) }
                }
            } message: { sheet in
                Text("「\(sheet.name)」の学習履歴と、アプリで追加した単語はすべて消えます。")
            }
            .alert("シートを削除しますか？", isPresented: Binding(
                get: { deletingSheet != nil },
                set: { if !$0 { deletingSheet = nil } }
            ), presenting: deletingSheet) { sheet in
                Button("キャンセル", role: .cancel) {}
                Button("削除", role: .destructive) { delete(sheet) }
            } message: { sheet in
                Text("「\(sheet.name)」の単語 \(sheet.words.count) 語と学習履歴がすべて消えます。")
            }
        }
    }

    private var hasBundledSheet: Bool {
        guard let id = SharedDefaults.bundledSheetID else { return false }
        return sheets.contains { $0.id == id }
    }

    private var totalWordCount: Int {
        sheets.reduce(0) { $0 + $1.words.count }
    }

    @ViewBuilder
    private func selectionRow(label: String, detail: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(label).foregroundStyle(.primary)
                    Text(detail).font(.footnote).foregroundStyle(.secondary)
                }
                Spacer()
                if selected {
                    Image(systemName: "checkmark")
                        .foregroundStyle(Theme.accent)
                }
            }
        }
    }

    @ViewBuilder
    private func sheetRow(_ sheet: WordSheet) -> some View {
        let isSelected = selectionStore.selection == .sheet(sheet.id)
        let isSyncing = syncingIDs.contains(sheet.id)

        HStack(spacing: 12) {
            Button {
                selectionStore.selection = .sheet(sheet.id)
                dismiss()
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(sheet.name).foregroundStyle(.primary)
                    Text(detailString(sheet))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)
            .contentShape(Rectangle())

            Spacer()

            if isSelected {
                Image(systemName: "checkmark")
                    .foregroundStyle(Theme.accent)
            }

            Menu {
                if sheet.csvURL != nil {
                    Button {
                        Task { await sync(sheet) }
                    } label: {
                        Label("更新", systemImage: "arrow.clockwise")
                    }
                }
                Button {
                    renameText = sheet.name
                    renamingSheet = sheet
                } label: {
                    Label("名前を変更", systemImage: "pencil")
                }
                Divider()
                if sheet.csvURL != nil {
                    Button(role: .destructive) {
                        resettingSheet = sheet
                    } label: {
                        Label("全削除して再取得", systemImage: "arrow.triangle.2.circlepath")
                    }
                }
                Button(role: .destructive) {
                    deletingSheet = sheet
                } label: {
                    Label("シートを削除", systemImage: "trash")
                }
            } label: {
                if isSyncing {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "ellipsis.circle")
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func detailString(_ sheet: WordSheet) -> String {
        let count = "\(sheet.words.count) 語"
        if let last = sheet.lastSyncedAt {
            let fmt = RelativeDateTimeFormatter()
            fmt.locale = Locale(identifier: "ja_JP")
            fmt.unitsStyle = .short
            return "\(count) ・ 同期 \(fmt.localizedString(for: last, relativeTo: Date()))"
        }
        return count
    }

    @MainActor
    private func sync(_ sheet: WordSheet) async {
        syncError = nil
        syncMessage = nil
        syncingIDs.insert(sheet.id)
        defer { syncingIDs.remove(sheet.id) }
        do {
            let service = SheetSyncService(modelContext: modelContext)
            let summary = try await service.sync(sheet)
            syncMessage = "「\(sheet.name)」を同期しました(追加 \(summary.added) / 更新 \(summary.updated) / 合計 \(summary.total))"
        } catch {
            syncError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    @MainActor
    private func resetAndSync(_ sheet: WordSheet) async {
        syncError = nil
        syncMessage = nil
        syncingIDs.insert(sheet.id)
        defer { syncingIDs.remove(sheet.id) }
        do {
            let service = SheetSyncService(modelContext: modelContext)
            let summary = try await service.resetAndSync(sheet)
            syncMessage = "「\(sheet.name)」をリセットして再取得しました(\(summary.total) 語)"
        } catch {
            syncError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    @MainActor
    private func addBundledSheet() async {
        syncError = nil
        syncMessage = nil
        isAddingBundled = true
        defer { isAddingBundled = false }
        // Let the spinner appear before the import occupies the main thread.
        try? await Task.sleep(for: .milliseconds(50))
        do {
            let sheet = try SheetSyncService(modelContext: modelContext).addBundledSheet()
            syncMessage = "「\(sheet.name)」を追加しました(\(sheet.words.count) 語)"
        } catch {
            syncError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    private func delete(_ sheet: WordSheet) {
        if selectionStore.selection == .sheet(sheet.id) {
            selectionStore.selection = .all
        }
        modelContext.delete(sheet)
    }
}
