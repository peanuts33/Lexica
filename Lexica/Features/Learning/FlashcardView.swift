import SwiftUI

struct FlashcardView: View {
    let word: Word
    let isFlipped: Bool

    var body: some View {
        ZStack {
            front
                .opacity(isFlipped ? 0 : 1)
            back
                .opacity(isFlipped ? 1 : 0)
                .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
        }
        .rotation3DEffect(.degrees(isFlipped ? 180 : 0), axis: (x: 0, y: 1, z: 0))
        .frame(maxWidth: .infinity)
        .frame(height: 380)
        .background(
            RoundedRectangle(cornerRadius: Theme.Corner.card)
                .fill(Theme.cardFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Corner.card)
                .strokeBorder(Theme.cardBorder, lineWidth: 1)
        )
        .animation(.spring(response: 0.55, dampingFraction: 0.85), value: isFlipped)
    }

    private var front: some View {
        VStack(spacing: Theme.Spacing.m) {
            Spacer()
            Text(word.english)
                .font(.serifTitle(40))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, Theme.Spacing.m)

            Button {
                SpeechService.shared.speak(word.english)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "speaker.wave.2.fill")
                    Text("発音を聞く").font(.footnote)
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Capsule().fill(Color.primary.opacity(0.05)))
            }
            .buttonStyle(.plain)

            Spacer()

            Text("カードをタップして意味を確認")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .padding(.bottom, Theme.Spacing.s)
        }
    }

    private var back: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            HStack(alignment: .firstTextBaseline) {
                Text(word.english)
                    .font(.serifTitle(24))
                Spacer()
                Button {
                    SpeechService.shared.speak(word.english)
                } label: {
                    Image(systemName: "speaker.wave.2.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            Divider().padding(.vertical, 4)

            Text(word.japanese)
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.leading)

            Spacer()
        }
        .padding(Theme.Spacing.m)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
