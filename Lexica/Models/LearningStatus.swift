import Foundation
import SwiftUI

enum LearningStatus: String, Codable, CaseIterable, Identifiable {
    case unlearned = "unlearned"
    case weak      = "weak"
    case vague     = "vague"
    case familiar  = "familiar"
    case mastered  = "mastered"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .unlearned: return "未学習"
        case .weak:      return "苦手"
        case .vague:     return "うろ覚え"
        case .familiar:  return "ほぼ覚えた"
        case .mastered:  return "完璧"
        }
    }

    var tint: Color {
        switch self {
        case .unlearned: return Color(.systemGray)
        case .weak:      return Color(red: 0.85, green: 0.40, blue: 0.40)
        case .vague:     return Color(red: 0.90, green: 0.65, blue: 0.30)
        case .familiar:  return Color(red: 0.40, green: 0.70, blue: 0.70)
        case .mastered:  return Color(red: 0.45, green: 0.72, blue: 0.50)
        }
    }

    var order: Int {
        LearningStatus.allCases.firstIndex(of: self) ?? 0
    }

    static func next(from current: LearningStatus, result: SessionResult) -> LearningStatus {
        switch (current, result) {
        case (.unlearned, .correct):   return .vague
        case (.unlearned, .incorrect): return .weak
        case (.weak,      .correct):   return .vague
        case (.weak,      .incorrect): return .weak
        case (.vague,     .correct):   return .familiar
        case (.vague,     .incorrect): return .weak
        case (.familiar,  .correct):   return .mastered
        case (.familiar,  .incorrect): return .vague
        case (.mastered,  .correct):   return .mastered
        case (.mastered,  .incorrect): return .familiar
        }
    }
}

enum SessionResult: String, Codable {
    case correct   = "correct"
    case incorrect = "incorrect"

    var glyph: String {
        switch self {
        case .correct:   return "○"
        case .incorrect: return "×"
        }
    }

    var tint: Color {
        switch self {
        case .correct:   return Color(red: 0.45, green: 0.72, blue: 0.50)
        case .incorrect: return Color(red: 0.85, green: 0.40, blue: 0.40)
        }
    }
}
