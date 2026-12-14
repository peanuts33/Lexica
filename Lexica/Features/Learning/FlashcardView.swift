import SwiftUI

struct FlashcardView: View {
    let word: Word
    let isFlipped: Bool

    @State private var pronunciation: PronunciationDisplay?
    @State private var example: ExampleSentence?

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
        // 例文が入るぶん、画面に余裕があれば縦に伸ばす。
        .frame(minHeight: 340, maxHeight: 460)
        .background(
            RoundedRectangle(cornerRadius: Theme.Corner.card)
                .fill(Theme.cardFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Corner.card)
                .strokeBorder(Theme.cardBorder, lineWidth: 1)
        )
        .animation(.spring(response: 0.55, dampingFraction: 0.85), value: isFlipped)
        .task(id: word.id) {
            pronunciation = nil
            example = nil
            let english = word.english
            let japanese = word.japanese
            let loaded = await Task.detached(priority: .userInitiated) {
                (PronunciationService.shared.display(english: english, japanese: japanese),
                 ExampleService.shared.example(english: english, japanese: japanese))
            }.value
            pronunciation = loaded.0
            example = loaded.1
        }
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
                headword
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

            if let pronunciation {
                pronunciationRows(pronunciation)
            }

            Divider().padding(.vertical, 4)

            Text(word.japanese)
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.leading)
                .minimumScaleFactor(0.5)

            if let example {
                exampleView(example)
                    .padding(.top, Theme.Spacing.xs)
                    .layoutPriority(1)
            }

            Spacer(minLength: 0)
        }
        .padding(Theme.Spacing.m)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: - 発音

    /// 裏面の見出し。読みが1つなら、強く読む母音字を色付きで示す。
    private var headword: Text {
        if let variants = pronunciation?.variants, variants.count == 1, !variants[0].spelling.isEmpty {
            return Self.highlighted(variants[0].spelling)
        }
        return Text(word.english)
    }

    @ViewBuilder
    private func pronunciationRows(_ display: PronunciationDisplay) -> some View {
        let showsSpelling = display.variants.count > 1
        VStack(alignment: .leading, spacing: 4) {
            ForEach(display.variants) { variant in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    if !variant.label.isEmpty {
                        Text(variant.label)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Theme.accent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Theme.accentSoft))
                    }
                    if showsSpelling, !variant.spelling.isEmpty {
                        Self.highlighted(variant.spelling)
                            .font(.system(size: 17, weight: .medium, design: .serif))
                    }
                    Text(variant.ipa)
                        .font(.system(size: 17))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func exampleView(_ example: ExampleSentence) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(Self.emphasizingHeadword(word.english, in: example))
                .font(.system(size: 17, design: .serif))
                .foregroundStyle(.primary)
            Text(example.japanese)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.leading)
        .minimumScaleFactor(0.7)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    private static func emphasizingHeadword(_ headword: String, in example: ExampleSentence) -> AttributedString {
        var text = AttributedString(example.english)
        if let range = ExampleService.headwordRange(in: example, headword: headword),
           let lower = AttributedString.Index(range.lowerBound, within: text),
           let upper = AttributedString.Index(range.upperBound, within: text) {
            text[lower..<upper].font = .system(size: 17, weight: .bold, design: .serif)
        }
        return text
    }

    private static func highlighted(_ segments: [PronunciationDisplay.Segment]) -> Text {
        var text = AttributedString()
        for segment in segments {
            var part = AttributedString(segment.text)
            if segment.stressed {
                part.foregroundColor = Theme.accent
                part.underlineStyle = .single
            }
            text.append(part)
        }
        return Text(text)
    }
}
