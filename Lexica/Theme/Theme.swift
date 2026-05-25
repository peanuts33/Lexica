import SwiftUI

enum Theme {
    static let accent     = Color(red: 0.76, green: 0.58, blue: 0.27)
    static let accentSoft = Color(red: 0.76, green: 0.58, blue: 0.27).opacity(0.14)
    static let cardBorder = Color.primary.opacity(0.06)
    static let cardFill   = Color(.secondarySystemBackground)
    static let pageBackground = Color(.systemBackground)

    enum Spacing {
        static let xs: CGFloat  = 8
        static let s:  CGFloat  = 16
        static let m:  CGFloat  = 24
        static let l:  CGFloat  = 32
    }

    enum Corner {
        static let card: CGFloat = 16
        static let chip: CGFloat = 10
        static let pill: CGFloat = 999
    }
}

extension Font {
    static func serifTitle(_ size: CGFloat) -> Font {
        .system(size: size, weight: .semibold, design: .serif)
    }
}
