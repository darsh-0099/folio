import SwiftUI

/// Shared, adaptive surfaces keep the library and reader's surrounding UI coherent.
enum FolioStyle {
    static let canvas = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(red: 0.06, green: 0.08, blue: 0.08, alpha: 1) : UIColor(red: 0.97, green: 0.96, blue: 0.94, alpha: 1)
    })
    static let surface = Color(uiColor: .secondarySystemGroupedBackground)
}
