import SwiftUI

enum LibraryTheme: String, CaseIterable, Identifiable {
    case candle, card, rain
    var id: String { rawValue }
    static var current: Self { Self(rawValue: UserDefaults.standard.string(forKey: "libraryTheme") ?? "candle") ?? .candle }
    var name: String { switch self { case .candle: return "Candlelit Reading Room"; case .card: return "Vintage Library Card"; case .rain: return "Rainy Bookshop" } }
    var subtitle: String { switch self { case .candle: return "Ivory, walnut & a touch of brass"; case .card: return "Paper cards & well-loved green ink"; case .rain: return "Parchment, dusty blue & quiet corners" } }
    var invitation: String { switch self { case .candle: return "A little quiet.\nA world of stories."; case .card: return "Keep a little\nwonder on file."; case .rain: return "For rainy days\n& quiet hours." } }
    var symbol: String { switch self { case .candle: return "flame"; case .card: return "rectangle.stack"; case .rain: return "cloud.rain" } }
    var paperHex: Int { switch self { case .candle: return 0xF4EBDD; case .card: return 0xF4EEDC; case .rain: return 0xF1ECE3 } }
    var readerPaperHex: Int { switch self { case .candle: return 0xF9F2E5; case .card: return 0xFAF5E8; case .rain: return 0xF6F1E9 } }
    var accentHex: Int { switch self { case .candle: return 0x773A35; case .card: return 0x34523C; case .rain: return 0x506877 } }
    var accent: Color { adaptive(accentHex, dark: self == .card ? 0xA9C2A0 : self == .rain ? 0xB1C9D8 : 0xE5B1A1) }
    var onAccent: Color { adaptive(0xFFF9F0, dark: 0x201B18) }
    var canvas: Color { adaptive(paperHex, dark: 0x201B18) }
    var surface: Color { adaptive(self == .rain ? 0xFAF6EE : 0xFCF5E7, dark: 0x2D2520) }
    var ink: Color { adaptive(0x3F3026, dark: 0xF1E4CF) }
    var secondaryInk: Color { adaptive(0x756353, dark: 0xC0AB94) }
    var rule: Color { adaptive(0xD8C6A9, dark: 0x675341) }
    private func adaptive(_ light: Int, dark: Int) -> Color { Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? Self.uiColor(dark) : Self.uiColor(light) }) }
    static func uiColor(_ hex: Int) -> UIColor { UIColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1) }
}
@MainActor final class LibraryAppearance: ObservableObject {
    static let shared = LibraryAppearance()
    @Published var theme = LibraryTheme.current { didSet { UserDefaults.standard.set(theme.rawValue, forKey: "libraryTheme") } }
}
enum FolioStyle {
    static var canvas: Color { LibraryTheme.current.canvas }
    static var surface: Color { LibraryTheme.current.surface }
    static var accent: Color { LibraryTheme.current.accent }
    static var onAccent: Color { LibraryTheme.current.onAccent }
    static var ink: Color { LibraryTheme.current.ink }
    static var muted: Color { LibraryTheme.current.secondaryInk }
    static var rule: Color { LibraryTheme.current.rule }
}
struct PaperBackdrop: View {
    @ObservedObject private var appearance = LibraryAppearance.shared
    var body: some View {
        appearance.theme.canvas.overlay {
            Canvas { context, size in
                // A fixed, quiet paper grain; no bitmap, flashing or moving texture.
                let grain = FolioStyle.ink.opacity(0.055)
                for row in stride(from: 0, to: Int(size.height), by: 19) {
                    for col in stride(from: 0, to: Int(size.width), by: 23) {
                        let x = CGFloat(col + (row * 7 % 17)), y = CGFloat(row)
                        context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 0.8, height: 0.8)), with: .color(grain))
                    }
                }
            }.allowsHitTesting(false).accessibilityHidden(true)
        }.ignoresSafeArea()
    }
}
struct LibraryRule: View {
    var body: some View { HStack(spacing: 10) { Rectangle().frame(height: 0.5); Image(systemName: "diamond.fill").font(.system(size: 5)); Rectangle().frame(height: 0.5) }.foregroundStyle(FolioStyle.rule).accessibilityHidden(true) }
}
