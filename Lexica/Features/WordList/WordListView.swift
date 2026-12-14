import SwiftUI
import SwiftData

struct WordListView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(SheetSelectionStore.self) private var selectionStore
    @Query private var allSheets: [WordSheet]

    @State private var filter: StatusFilter = .all
    @State private var sortOrder: SortOrder = .alphabetical
    @State private var editorMode: WordEditorMode?
    @State private var pendingDelete: Word?

    enum SortOrder: String, CaseIterable, Identifiable {
        case alphabetical
        case newest

        var id: String { rawValue }
        var label: String {
            switch self {
            case .alphabetical: return "A→Z"
            case .newest:       return "追加順"
            }
        }
        var icon: String {
            switch self {
            case .alphabetical: return "textformat"
            case .newest:       return "clock"
            }
        }
    }

    enum StatusFilter: Hashable, Identifiable {
        case all
        case status(LearningStatus)
        var id: String {
            switch self {
            case .all: return "all"
            case .status(let s): return s.rawValue
            }
        }
        var label: String {
            switch self {
            case .all: return "すべて"
            case .status(let s): return s.label
            }
        }
    }

    var body: some View {
        // Evaluate once per render: filtering and sorting is costly with thousands of words.
        let words = visibleWords
        return VStack(spacing: 0) {
            topBar
                .padding(.horizontal, Theme.Spacing.m)
                .padding(.top, Theme.Spacing.s)
                .padding(.bottom, Theme.Spacing.s)

            if words.isEmpty {
                emptyState
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(words) { word in
                            wordRow(word)
                        }
                    }
                    .padding(.horizontal, Theme.Spacing.m)
                    .padding(.bottom, Theme.Spacing.l)
                }
            }
        }
        .background(Theme.pageBackground)
        .sheet(item: editorBinding) { mode in
            WordEditorView(mode: mode)
        }
        .confirmationDialog(
            pendingDelete.map { "「\($0.english)」を削除しますか？" } ?? "",
            isPresented: deleteConfirmBinding,
            titleVisibility: .visible
        ) {
            Button("削除", role: .destructive) {
                if let word = pendingDelete {
                    modelContext.delete(word)
                    try? modelContext.save()
                }
                pendingDelete = nil
            }
            Button("キャンセル", role: .cancel) { pendingDelete = nil }
        }
    }

    private var visibleWords: [Word] {
        var words: [Word]
        switch selectionStore.selection {
        case .all:
            words = allSheets.flatMap { $0.words }
        case .sheet(let id):
            words = allSheets.first { $0.id == id }?.words ?? []
        }
        if case .status(let s) = filter {
            words = words.filter { $0.status == s }
        }
        switch sortOrder {
        case .alphabetical:
            // Read each model once up front; doing it inside the comparator is far slower.
            return words
                .map { (key: $0.english.lowercased(), word: $0) }
                .sorted { $0.key < $1.key }
                .map(\.word)
        case .newest:
            return words
                .map { (key: $0.createdAt, word: $0) }
                .sorted { $0.key > $1.key }
                .map(\.word)
        }
    }

    private var filterOptions: [StatusFilter] {
        [.all] + LearningStatus.allCases.map { .status($0) }
    }

    private var currentSheetID: UUID? {
        if case .sheet(let id) = selectionStore.selection { return id }
        return nil
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(filterOptions) { option in
                        let selected = option == filter
                        Button {
                            filter = option
                        } label: {
                            Text(option.label)
                                .font(.system(size: 13, weight: .medium))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(
                                    Capsule().fill(selected ? Theme.accent.opacity(0.18) : Color.primary.opacity(0.05))
                                )
                                .foregroundStyle(selected ? Theme.accent : Color.primary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Menu {
                Picker("並び替え", selection: $sortOrder) {
                    ForEach(SortOrder.allCases) { order in
                        Label(order.label, systemImage: order.icon).tag(order)
                    }
                }
            } label: {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.plain)

            Button {
                editorMode = .add(defaultSheetID: currentSheetID)
            } label: {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 26))
                    .foregroundStyle(Theme.accent)
            }
            .buttonStyle(.plain)
            .disabled(allSheets.isEmpty)
        }
    }

    private func wordRow(_ word: Word) -> some View {
        Button {
            editorMode = .edit(word)
        } label: {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(word.english)
                        .font(.system(size: 16, weight: .semibold, design: .serif))
                        .foregroundStyle(.primary)
                    Text(word.japanese)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    HStack(spacing: 6) {
                        if let last = word.lastResult {
                            Text(last.glyph)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(last.tint)
                        }
                        Menu {
                            ForEach(LearningStatus.allCases) { status in
                                Button {
                                    word.status = status
                                    try? modelContext.save()
                                } label: {
                                    if word.status == status {
                                        Label(status.label, systemImage: "checkmark")
                                    } else {
                                        Text(status.label)
                                    }
                                }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                StatusBadge(status: word.status, compact: true)
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(.top, 2)
                }

                Spacer()

                Button {
                    SpeechService.shared.speak(word.english)
                } label: {
                    Image(systemName: "speaker.wave.2.fill")
                        .foregroundStyle(.secondary)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: Theme.Corner.card)
                    .fill(Theme.cardFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Corner.card)
                    .strokeBorder(Theme.cardBorder, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                editorMode = .edit(word)
            } label: {
                Label("編集", systemImage: "pencil")
            }
            Button(role: .destructive) {
                pendingDelete = word
            } label: {
                Label("削除", systemImage: "trash")
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "text.book.closed")
                .font(.system(size: 36, weight: .light))
                .foregroundStyle(.secondary)
            Text("該当する単語がありません")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.secondary)
            if !allSheets.isEmpty {
                Button {
                    editorMode = .add(defaultSheetID: currentSheetID)
                } label: {
                    Label("単語を追加", systemImage: "plus.circle.fill")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Theme.accent)
                }
                .buttonStyle(.plain)
                .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.bottom, 80)
    }

    private var editorBinding: Binding<WordEditorMode?> {
        Binding(get: { editorMode }, set: { editorMode = $0 })
    }

    private var deleteConfirmBinding: Binding<Bool> {
        Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })
    }
}
