import SwiftUI
import SwiftData
import UIKit

enum WordEditorMode: Identifiable {
    case add(defaultSheetID: UUID?)
    case edit(Word)

    var id: String {
        switch self {
        case .add(let id): return "add-\(id?.uuidString ?? "none")"
        case .edit(let word): return "edit-\(word.id.uuidString)"
        }
    }
}

struct WordEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \WordSheet.createdAt, order: .forward) private var sheets: [WordSheet]

    let mode: WordEditorMode

    @State private var english: String = ""
    @State private var japanese: String = ""
    @State private var selectedSheetID: UUID?
    @State private var showDeleteConfirm = false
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

                    if case .add = mode, UIPasteboard.general.hasStrings {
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

                if !sheets.isEmpty {
                    Section("シート") {
                        Picker("追加先", selection: $selectedSheetID) {
                            ForEach(sheets) { sheet in
                                Text(sheet.name).tag(Optional(sheet.id))
                            }
                        }
                    }
                }

                if case .edit(let word) = mode {
                    Section {
                        HStack {
                            Text("追加日")
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(formatted(word.createdAt))
                                .foregroundStyle(.secondary)
                        }
                        .font(.footnote)
                    }

                    Section {
                        Button(role: .destructive) {
                            showDeleteConfirm = true
                        } label: {
                            HStack {
                                Spacer()
                                Label("この単語を削除", systemImage: "trash")
                                Spacer()
                            }
                        }
                    }
                }
            }
            .navigationTitle(titleText)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("キャンセル") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }.disabled(!canSave)
                }
            }
            .onAppear(perform: setupInitialState)
            .confirmationDialog("削除しますか？", isPresented: $showDeleteConfirm) {
                Button("削除", role: .destructive) { deleteWord() }
                Button("キャンセル", role: .cancel) {}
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
        }
    }

    private var trimmedEnglish: String {
        english.trimmingCharacters(in: .whitespacesAndNewlines)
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

    private var titleText: String {
        switch mode {
        case .add: return "単語を追加"
        case .edit: return "単語を編集"
        }
    }

    private var canSave: Bool {
        !english.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        selectedSheetID != nil
    }

    private func setupInitialState() {
        switch mode {
        case .add(let defaultSheetID):
            if let defaultSheetID, sheets.contains(where: { $0.id == defaultSheetID }) {
                selectedSheetID = defaultSheetID
            } else if let last = SharedDefaults.lastUsedSheetID, sheets.contains(where: { $0.id == last }) {
                selectedSheetID = last
            } else {
                selectedSheetID = sheets.first?.id
            }
        case .edit(let word):
            english = word.english
            japanese = word.japanese
            selectedSheetID = word.sheet?.id ?? sheets.first?.id
        }
    }

    private func save() {
        let en = english.trimmingCharacters(in: .whitespacesAndNewlines)
        let ja = japanese.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !en.isEmpty,
              let sheetID = selectedSheetID,
              let targetSheet = sheets.first(where: { $0.id == sheetID }) else { return }

        switch mode {
        case .add:
            if let existing = targetSheet.words.first(where: { $0.english.lowercased() == en.lowercased() }) {
                if !ja.isEmpty { existing.japanese = ja }
            } else {
                let word = Word(english: en, japanese: ja, sheet: targetSheet)
                modelContext.insert(word)
                targetSheet.words.append(word)
            }
        case .edit(let word):
            word.english = en
            word.japanese = ja
            if word.sheet?.id != targetSheet.id {
                word.sheet = targetSheet
            }
        }

        try? modelContext.save()
        SharedDefaults.lastUsedSheetID = sheetID
        dismiss()
    }

    private func deleteWord() {
        guard case .edit(let word) = mode else { return }
        modelContext.delete(word)
        try? modelContext.save()
        dismiss()
    }

    private func formatted(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ja_JP")
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
}
