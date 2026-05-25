import SwiftUI
import SwiftData

struct SessionResultView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(SheetSelectionStore.self) private var selectionStore
    @Query private var allSheets: [WordSheet]

    @Binding var entries: [SessionEntry]
    let mode: LearningMode
    @Binding var path: NavigationPath

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                summaryHeader

                VStack(spacing: 10) {
                    ForEach($entries) { $entry in
                        resultRow(entry: $entry)
                    }
                }

                actionButtons
                    .padding(.top, Theme.Spacing.s)
            }
            .padding(Theme.Spacing.m)
        }
        .background(Theme.pageBackground)
        .navigationTitle("結果")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
    }

    private var correctCount: Int {
        entries.filter { $0.result == .correct }.count
    }

    private var summaryHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(correctCount) / \(entries.count) 正解")
                .font(.serifTitle(28))
            Text("ステータスは行ごとに変更できます")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private func resultRow(entry: Binding<SessionEntry>) -> some View {
        let e = entry.wrappedValue
        return HStack(alignment: .top, spacing: 12) {
            if let r = e.result {
                ResultGlyph(result: r)
                    .padding(.top, 2)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(e.word.english)
                    .font(.system(size: 16, weight: .semibold, design: .serif))
                Text(e.word.japanese)
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Menu {
                ForEach(LearningStatus.allCases) { status in
                    Button {
                        e.word.status = status
                        try? modelContext.save()
                    } label: {
                        if e.word.status == status {
                            Label(status.label, systemImage: "checkmark")
                        } else {
                            Text(status.label)
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    StatusBadge(status: e.word.status, compact: true)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 14)
        .background(
            RoundedRectangle(cornerRadius: Theme.Corner.card)
                .fill(Theme.cardFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Corner.card)
                .strokeBorder(Theme.cardBorder, lineWidth: 1)
        )
    }

    private var actionButtons: some View {
        VStack(spacing: 10) {
            Button {
                continueNextBatch()
            } label: {
                HStack {
                    Text("次の10問へ").font(.system(size: 16, weight: .semibold))
                    Image(systemName: "arrow.right")
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(RoundedRectangle(cornerRadius: Theme.Corner.card).fill(Theme.accent))
                .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
            .disabled(!hasMore)
            .opacity(hasMore ? 1 : 0.4)

            Button {
                path = NavigationPath()
            } label: {
                Text("学習を終える")
                    .font(.system(size: 15, weight: .medium))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(RoundedRectangle(cornerRadius: Theme.Corner.card).fill(Theme.cardFill))
                    .overlay(RoundedRectangle(cornerRadius: Theme.Corner.card).strokeBorder(Theme.cardBorder))
                    .foregroundStyle(.primary)
            }
            .buttonStyle(.plain)

            if !hasMore {
                Text("このモードに残っている単語はありません")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)
            }
        }
    }

    private var availableWords: [Word] {
        switch selectionStore.selection {
        case .all:
            return allSheets.flatMap { $0.words }
        case .sheet(let id):
            return allSheets.first { $0.id == id }?.words ?? []
        }
    }

    private var remainingForMode: Int {
        switch mode {
        case .status(let s): return availableWords.filter { $0.status == s }.count
        case .random:        return availableWords.count
        }
    }

    private var hasMore: Bool { remainingForMode > 0 }

    private func continueNextBatch() {
        path.removeLast()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            path.append(mode)
        }
    }
}
