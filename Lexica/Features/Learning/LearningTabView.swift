import SwiftUI
import SwiftData

struct LearningTabView: View {
    @Environment(SheetSelectionStore.self) private var selectionStore
    @Query private var allSheets: [WordSheet]

    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                    header

                    if availableWords.isEmpty {
                        emptyState
                    } else {
                        modeGrid
                    }
                }
                .padding(Theme.Spacing.m)
            }
            .background(Theme.pageBackground)
            .navigationDestination(for: LearningMode.self) { mode in
                FlashcardSessionView(mode: mode, pool: availableWords, path: $path)
            }
        }
        .task {
            // 発音辞書と例文を先に読み込んでおき、最初のカードで表示が遅れないようにする。
            await Task.detached(priority: .utility) {
                PronunciationService.shared.preload()
                ExampleService.shared.preload()
            }.value
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("学習モードを選ぶ")
                .font(.system(size: 22, weight: .semibold))
            Text("出題したい単語の状態を選択してください")
                .font(.footnote)
                .foregroundStyle(.secondary)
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

    private func count(for mode: LearningMode) -> Int {
        switch mode {
        case .status(let s): return availableWords.filter { $0.status == s }.count
        case .random:        return availableWords.count
        }
    }

    private var modeGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: Theme.Spacing.s),
                            GridItem(.flexible(), spacing: Theme.Spacing.s)],
                  spacing: Theme.Spacing.s) {
            ForEach(LearningMode.allModes) { mode in
                let n = count(for: mode)
                Button {
                    if n > 0 { path.append(mode) }
                } label: {
                    modeCard(mode: mode, count: n)
                }
                .buttonStyle(.plain)
                .disabled(n == 0)
            }
        }
    }

    private func modeCard(mode: LearningMode, count: Int) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Circle()
                    .fill(mode.tint.opacity(count == 0 ? 0.15 : 0.85))
                    .frame(width: 10, height: 10)
                Spacer()
                Text("\(count)")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
            }
            Text(mode.label)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(count == 0 ? Color.secondary : Color.primary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Spacing.s)
        .frame(height: 110)
        .background(
            RoundedRectangle(cornerRadius: Theme.Corner.card)
                .fill(Theme.cardFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Corner.card)
                .strokeBorder(Theme.cardBorder, lineWidth: 1)
        )
        .opacity(count == 0 ? 0.55 : 1)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "book.closed")
                .font(.system(size: 36, weight: .light))
                .foregroundStyle(.secondary)
            Text("単語がまだありません")
                .font(.system(size: 16, weight: .medium))
            Text("画面上部のタイトルをタップしてシートを追加してください。")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 80)
    }
}
