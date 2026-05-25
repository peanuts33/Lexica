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
                    TextField("https://docs.google.com/.../pub?output=csv", text: $urlString, axis: .vertical)
                        .lineLimit(2...4)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .font(.system(.footnote, design: .monospaced))
                } header: {
                    Text("公開 CSV URL")
                } footer: {
                    Text("Google スプレッドシートで「ファイル → 共有 → ウェブに公開」を選び、形式を「カンマ区切り(.csv)」にして発行された URL を貼り付けてください。1 列目に英単語、2 列目に意味を記入したシートを想定しています。")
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
        !name.trimmingCharacters(in: .whitespaces).isEmpty &&
        URL(string: urlString.trimmingCharacters(in: .whitespaces)) != nil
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
