import SwiftUI
import SwiftData

struct AddSheetView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var name: String = ""
    @State private var urlString: String = ""
    @State private var isSyncing = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("シート名") {
                    TextField("例: TOEIC 頻出 600", text: $name)
                        .textInputAutocapitalization(.never)
                }

                Section {
                    TextField("https://docs.google.com/spreadsheets/d/.../edit", text: $urlString, axis: .vertical)
                        .lineLimit(2...4)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .font(.system(.footnote, design: .monospaced))
                } header: {
                    Text("Google スプレッドシート URL (任意)")
                } footer: {
                    Text("空のまま追加すると、共有メニューや単語一覧から1語ずつ追加していくシートになります。\n\nスプレッドシートから一括取り込みする場合: 1列目に英単語、2列目に意味を記入したシートのリンクを貼ってください。「ファイル → 共有 → リンクを知っている全員」に設定しておく必要があります。")
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                            .font(.footnote)
                    }
                }
            }
            .navigationTitle("シートを追加")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("キャンセル") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task { await addSheet() }
                    } label: {
                        if isSyncing {
                            ProgressView()
                        } else {
                            Text("追加")
                        }
                    }
                    .disabled(!canSubmit || isSyncing)
                }
            }
        }
    }

    private var canSubmit: Bool {
        let trimmedName = name.trimmingCharacters(in: .whitespaces)
        let trimmedURL = urlString.trimmingCharacters(in: .whitespaces)
        guard !trimmedName.isEmpty else { return false }
        if trimmedURL.isEmpty { return true }
        return URL(string: trimmedURL) != nil
    }

    @MainActor
    private func addSheet() async {
        errorMessage = nil
        isSyncing = true
        defer { isSyncing = false }

        let trimmedName = name.trimmingCharacters(in: .whitespaces)
        let trimmedURL = urlString.trimmingCharacters(in: .whitespaces)

        let sheet = WordSheet(name: trimmedName, csvURLString: trimmedURL)
        modelContext.insert(sheet)

        guard !trimmedURL.isEmpty else {
            try? modelContext.save()
            dismiss()
            return
        }

        do {
            let service = SheetSyncService(modelContext: modelContext)
            _ = try await service.sync(sheet)
            dismiss()
        } catch {
            modelContext.delete(sheet)
            errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }
}
