import SwiftUI

struct StatusBadge: View {
    let status: LearningStatus
    var compact: Bool = false

    var body: some View {
        Text(status.label)
            .font(.system(size: compact ? 11 : 12, weight: .medium))
            .foregroundStyle(status.tint)
            .padding(.horizontal, compact ? 8 : 10)
            .padding(.vertical, compact ? 3 : 4)
            .background(
                Capsule().fill(status.tint.opacity(0.14))
            )
    }
}

struct ResultGlyph: View {
    let result: SessionResult

    var body: some View {
        Text(result.glyph)
            .font(.system(size: 22, weight: .semibold, design: .serif))
            .foregroundStyle(result.tint)
            .frame(width: 28, height: 28)
    }
}
