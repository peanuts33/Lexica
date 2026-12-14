import SwiftUI
import SwiftData

struct SessionEntry: Identifiable {
    let id = UUID()
    let word: Word
    var result: SessionResult?
    var statusBefore: LearningStatus
    var statusAfter: LearningStatus?
}

struct FlashcardSessionView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    let mode: LearningMode
    let pool: [Word]
    @Binding var path: NavigationPath

    @State private var entries: [SessionEntry] = []
    @State private var index: Int = 0
    @State private var isFlipped: Bool = false
    @State private var showResult: Bool = false
    @State private var feedbackTrigger: Int = 0

    private let batchSize = 10

    var body: some View {
        VStack(spacing: Theme.Spacing.m) {
            progressBar
                .padding(.horizontal, Theme.Spacing.m)
                .padding(.top, Theme.Spacing.s)

            if let entry = currentEntry {
                FlashcardView(word: entry.word, isFlipped: isFlipped)
                    // 単語ごとに別のカードとして作り直す。同じカードを裏→表へ戻すと、
                    // 戻る途中で次の単語の裏面（意味）が見えてしまうため。
                    .id(entry.id)
                    .padding(.horizontal, Theme.Spacing.m)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        withAnimation { isFlipped.toggle() }
                    }
                    .layoutPriority(1)
            }

            Spacer()

            actionButtons
                .padding(.horizontal, Theme.Spacing.m)
                .padding(.bottom, Theme.Spacing.s)
        }
        .background(Theme.pageBackground)
        .navigationTitle(mode.label)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("中断") { dismiss() }
            }
        }
        .navigationDestination(isPresented: $showResult) {
            SessionResultView(entries: $entries, mode: mode, path: $path)
        }
        .onAppear { buildBatch() }
        .onChange(of: index) { _, _ in speakCurrent() }
        .sensoryFeedback(.selection, trigger: feedbackTrigger)
    }

    private var currentEntry: SessionEntry? {
        guard index < entries.count else { return nil }
        return entries[index]
    }

    private var progressBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(mode.label)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(min(index + 1, entries.count)) / \(entries.count)")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
            }
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.08))
                    .frame(height: 4)
                Capsule()
                    .fill(mode.tint)
                    .frame(width: max(0, progressWidth), height: 4)
                    .animation(.easeInOut(duration: 0.25), value: index)
            }
        }
    }

    private var progressWidth: CGFloat {
        guard !entries.isEmpty else { return 0 }
        let total = UIScreen.main.bounds.width - Theme.Spacing.m * 2
        return total * CGFloat(index) / CGFloat(entries.count)
    }

    private var actionButtons: some View {
        HStack(spacing: 12) {
            answerButton(label: "知らない",
                         icon: "xmark",
                         color: Color(red: 0.85, green: 0.40, blue: 0.40),
                         enabled: isFlipped) {
                record(.incorrect)
            }
            answerButton(label: "知ってる",
                         icon: "checkmark",
                         color: Color(red: 0.45, green: 0.72, blue: 0.50),
                         enabled: isFlipped) {
                record(.correct)
            }
        }
    }

    private func answerButton(label: String, icon: String, color: Color, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                Text(label).font(.system(size: 16, weight: .semibold))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .background(
                RoundedRectangle(cornerRadius: Theme.Corner.card)
                    .fill(enabled ? color.opacity(0.18) : Color.primary.opacity(0.05))
            )
            .foregroundStyle(enabled ? color : Color.secondary)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    private func buildBatch() {
        guard entries.isEmpty else { return }
        let candidates: [Word]
        switch mode {
        case .status(let s):
            candidates = pool.filter { $0.status == s }
        case .random:
            candidates = pool
        }
        let shuffled = candidates.shuffled()
        let picked = Array(shuffled.prefix(batchSize))
        entries = picked.map { SessionEntry(word: $0, statusBefore: $0.status) }
        index = 0
        isFlipped = false
        speakCurrent()
    }

    private func speakCurrent() {
        guard let entry = currentEntry else { return }
        SpeechService.shared.speak(entry.word.english)
    }

    private func record(_ result: SessionResult) {
        guard index < entries.count else { return }
        feedbackTrigger += 1
        var entry = entries[index]
        entry.result = result
        let nextStatus = LearningStatus.next(from: entry.statusBefore, result: result)
        entry.statusAfter = nextStatus
        entry.word.status = nextStatus
        entry.word.lastResult = result
        entry.word.lastReviewedAt = Date()
        entries[index] = entry
        try? modelContext.save()

        if index + 1 < entries.count {
            isFlipped = false
            index += 1
        } else {
            showResult = true
        }
    }
}
