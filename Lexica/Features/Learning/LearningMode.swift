import Foundation
import SwiftUI

enum LearningMode: Hashable, Identifiable {
    case status(LearningStatus)
    case random

    var id: String {
        switch self {
        case .status(let s): return "status_\(s.rawValue)"
        case .random:        return "random"
        }
    }

    var label: String {
        switch self {
        case .status(let s): return s.label
        case .random:        return "ランダム"
        }
    }

    var tint: Color {
        switch self {
        case .status(let s): return s.tint
        case .random:        return Theme.accent
        }
    }

    static var allModes: [LearningMode] {
        LearningStatus.allCases.map { .status($0) } + [.random]
    }
}
