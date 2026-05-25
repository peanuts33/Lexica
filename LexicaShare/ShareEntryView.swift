import SwiftUI
import SwiftData
import UIKit

struct ShareEntryView: View {
    let initialEnglish: String
    let onCancel: () -> Void
    let onSave: () -> Void

    private let container = ModelContainerFactory.makeShared()

    var body: some View {
        ShareEntryFormView(
            initialEnglish: initialEnglish,
            onCancel: onCancel,
            onSave: onSave
        )
        .modelContainer(container)
    }
}

private struct ShareEntryFormView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \WordSheet.createdAt, order: .forward) private var sheets: [WordSheet]

    let initialEnglish: String
    let onCancel: () -> Void
    let onSave: () -> Void

    @State private var english: String = ""
    @State private var japanese: String = ""
    @State private var selectedSheetID: UUID?
    @State private var showDictionary = false
    @State private var translateRequest: TranslateRequest?
    @State private var isTranslating = false
    @State private var translationError: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("単語またはフレーズ", text: $english, axis: .vertical)
                        .lineLimit(1...3)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    if UIPasteboard.general.hasStrings {
                        Button {
                            pasteFromClipboard()
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "doc.on.clipboard")
                                Text("クリップボードから貼り付け").font(.footnote)
                            }
                        }
                        .buttonStyle(.borderless)
                    }
                } header: {
                    Text("英語")
                }

                Section("シート") {
                    if sheets.isEmpty {
                        Text("シートがありません。先に本体アプリでシートを追加してください。")
                            .foregroundStyle(.secondary)
                            .font(.footnote)
                    } else {
                        Picker("追加先", selection: $selectedSheetID) {
                            ForEach(sheets) { sheet in
                                Text(sheet.name).tag(Optional(sheet.id))
                            }
                        }
                    }
                }

                Section("日本語") {
                    TextField("意味", text: $japanese, axis: .vertical)
                        .lineLimit(1...4)

                    HStack(spacing: 12) {
                        if TranslationAvailability.isSupported {
                            Button {
                                requestTranslation()
                            } label: {
                                HStack(spacing: 6) {
                                    if isTranslating {
                                        ProgressView().controlSize(.small)
                                    } else {
                                        Image(systemName: "globe")
                                    }
                                    Text("翻訳する").font(.footnote)
                                }
                            }
                            .buttonStyle(.borderless)
                            .disabled(trimmedEnglish.isEmpty || isTranslating)
                        }

                        Button {
                            showDictionary = true
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "book")
                                Text("辞書で見る").font(.footnote)
                            }
                        }
                        .buttonStyle(.borderless)
                        .disabled(trimmedEnglish.isEmpty)
                    }

                    if let translationError {
                        Text(translationError)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Lexicaに追加")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("キャンセル", action: onCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .disabled(!canSave)
                }
            }
            .sheet(isPresented: $showDictionary) {
                DictionaryView(term: trimmedEnglish)
                    .ignoresSafeArea()
            }
            .background(TranslationGate(
                request: $translateRequest,
                onResult: { text in
                    japanese = text
                    isTranslating = false
                    translationError = nil
                },
                onError: { error in
                    isTranslating = false
                    translationError = "翻訳に失敗しました: \(error.localizedDescription)"
                }
            ))
            .onAppear {
                english = initialEnglish
                selectInitialSheet()
                if initialEnglish.isEmpty {
                    autoPasteIfReasonable()
                }
            }
        }
    }

    private var trimmedEnglish: String {
        english.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canSave: Bool {
        !trimmedEnglish.isEmpty && selectedSheetID != nil
    }

    private func selectInitialSheet() {
        if let last = SharedDefaults.lastUsedSheetID, sheets.contains(where: { $0.id == last }) {
            selectedSheetID = last
        } else {
            selectedSheetID = sheets.first?.id
        }
    }

    private func requestTranslation() {
        translationError = nil
        isTranslating = true
        translateRequest = TranslateRequest(trimmedEnglish)
    }

    private func pasteFromClipboard() {
        guard let raw = UIPasteboard.general.string else { return }
        let cleaned = TextSanitizer.sanitizeForWordEntry(raw)
        guard !cleaned.isEmpty else { return }
        english = cleaned
    }

    private func autoPasteIfReasonable() {
        guard UIPasteboard.general.hasStrings,
              let raw = UIPasteboard.general.string else { return }
        let cleaned = TextSanitizer.sanitizeForWordEntry(raw)
        guard !cleaned.isEmpty, cleaned.count <= 200 else { return }
        english = cleaned
    }

    private func save() {
        guard let sheetID = selectedSheetID,
              let sheet = sheets.first(where: { $0.id == sheetID }) else { return }

        let en = trimmedEnglish
        let ja = japanese.trimmingCharacters(in: .whitespacesAndNewlines)

        if let existing = sheet.words.first(where: { $0.english.lowercased() == en.lowercased() }) {
            if !ja.isEmpty { existing.japanese = ja }
        } else {
            let word = Word(english: en, japanese: ja, sheet: sheet)
            modelContext.insert(word)
            sheet.words.append(word)
        }

        try? modelContext.save()
        SharedDefaults.lastUsedSheetID = sheetID
        onSave()
    }
}
