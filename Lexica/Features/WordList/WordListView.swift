import SwiftUI
import SwiftData

struct WordListView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(SheetSelectionStore.self) private var selectionStore
    @Query private var allSheets: [WordSheet]

    @State private var filter: StatusFilter = .all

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
        VStack(spacing: 0) {
            filterBar
                .padding(.horizontal, Theme.Spacing.m)
                .padding(.top, Theme.Spacing.s)
                .padding(.bottom, Theme.Spacing.s)

            if filteredWords.isEmpty {
                emptyState
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(filteredWords) { word in
                            wordRow(word)
                        }
                    }
                    .padding(.horizontal, Theme.Spacing.m)
                    .padding(.bottom, Theme.Spacing.l)
                }
            }
        }
        .background(Theme.pageBackground)
    }

    private var allWords: [Word] {
        let words: [Word]
        switch selectionStore.selection {
        case .all:
            words = allSheets.flatMap { $0.words }
        case .sheet(let id):
            words = allSheets.first { $0.id == id }?.words ?? []
        }
        return words.sorted { $0.english.lowercased() < $1.english.lowercased() }
    }

    private var filteredWords: [Word] {
        switch filter {
        case .all:
            return allWords
        case .status(let s):
            return allWords.filter { $0.status == s }
        }
    }

    private var filterOptions: [StatusFilter] {
        [.all] + LearningStatus.allCases.map { .status($0) }
    }

    private var filterBar: some View {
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
    }

    private func wordRow(_ word: Word) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(word.english)
                    .font(.system(size: 16, weight: .semibold, design: .serif))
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

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "text.book.closed")
                .font(.system(size: 36, weight: .light))
                .foregroundStyle(.secondary)
            Text("該当する単語がありません")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.bottom, 80)
    }
}
