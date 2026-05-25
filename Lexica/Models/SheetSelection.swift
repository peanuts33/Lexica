import Foundation
import SwiftUI

enum SheetSelection: Equatable, Hashable {
    case all
    case sheet(UUID)

    var displayLabel: String {
        switch self {
        case .all: return "全シート"
        case .sheet: return ""
        }
    }
}

@Observable
final class SheetSelectionStore {
    var selection: SheetSelection = .all
}
