import SwiftUI
import ReadiumNavigator

@MainActor enum ReaderSettings {
    static let sizeRange = 70.0...220.0
    static func bounded(_ value: Double, in range: ClosedRange<Double>, fallback: Double) -> Double {
        value.isFinite ? min(range.upperBound, max(range.lowerBound, value)) : fallback
    }
    // Folio stores percentages. Readium's fontSize is a multiplier (1.0 = 100%).
    // Keep the stored unit unchanged so upgrading repairs existing installations.
    static func fontScale(percent: Double) -> Double {
        bounded(percent, in: sizeRange, fallback: 110) / 100
    }
    static var preferences: EPUBPreferences { preferences(from: .standard) }
    static func preferences(from d: UserDefaults) -> EPUBPreferences {
        let theme: Theme = d.string(forKey: "readerTheme") == "dark" ? .dark : (d.string(forKey: "readerTheme") == "sepia" ? .sepia : .light)
        return EPUBPreferences(backgroundColor: ReadiumNavigator.Color(rawValue: theme == .dark ? 0x151719 : theme == .sepia ? 0xFAF4E8 : 0xFAF9F6),
                        columnCount: .one, fontFamily: d.string(forKey: "readerFont") == "Sans" ? .sansSerif : .iowanOldStyle,
                        fontSize: fontScale(percent: d.object(forKey: "readerSize") as? Double ?? 110),
                        lineHeight: bounded(d.object(forKey: "readerLine") as? Double ?? 1.5, in: 1...2.5, fallback: 1.5),
                        pageMargins: bounded(d.object(forKey: "readerMargin") as? Double ?? 1, in: 0.3...2, fallback: 1),
                        publisherStyles: false, scroll: d.bool(forKey: "readerScroll"),
                        textColor: ReadiumNavigator.Color(rawValue: theme == .dark ? 0xEEEDE8 : 0x242622), theme: theme)
    }
}
struct ReaderAppearance: View {
    @AppStorage("readerSize") var size = 110.0
    @AppStorage("readerLine") var line = 1.5
    @AppStorage("readerMargin") var margin = 1.0
    @AppStorage("readerFont") var font = "Serif"
    @AppStorage("readerTheme") var theme = "light"
    @AppStorage("readerScroll") var scroll = false
    @State private var reset = false
    var changed: () -> Void = {}
    private var paper: SwiftUI.Color { theme == "dark" ? SwiftUI.Color(white: 0.09) : theme == "sepia" ? SwiftUI.Color(red: 0.97, green: 0.93, blue: 0.83) : .white }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("A little room to get lost.")
                        .font(.system(size: 22 * size / 110, weight: .regular, design: font == "Sans" ? .default : .serif))
                    Text("Settle into a page that feels right for you.")
                        .font(.system(size: 16 * size / 110, design: font == "Sans" ? .default : .serif))
                        .lineSpacing(max(0, (line - 1) * 10))
                }.foregroundStyle(theme == "dark" ? .white : .black.opacity(0.85))
                    .frame(maxWidth: .infinity, alignment: .leading).padding(22)
                    .background(paper, in: RoundedRectangle(cornerRadius: 20))
                    .overlay(RoundedRectangle(cornerRadius: 20).stroke(.primary.opacity(0.07)))
                    .accessibilityElement(children: .combine)
                VStack(spacing: 16) {
                    HStack { Text("Text size").font(.headline); Spacer(); Text("\(Int(size))%").monospacedDigit().foregroundStyle(.secondary) }
                    HStack(spacing: 16) {
                        Button { size = max(70, size - 10) } label: { Image(systemName: "textformat.size.smaller").frame(width: 36, height: 44) }.accessibilityLabel("Decrease font size")
                        Slider(value: $size, in: ReaderSettings.sizeRange, step: 10).accessibilityLabel("Font size")
                        Button { size = min(220, size + 10) } label: { Image(systemName: "textformat.size.larger").frame(width: 36, height: 44) }.accessibilityLabel("Increase font size")
                    }
                    Picker("Font family", selection: $font) { Text("Book serif").tag("Serif"); Text("Clean sans").tag("Sans") }.pickerStyle(.segmented)
                }
                VStack(alignment: .leading, spacing: 12) {
                    Text("Page color").font(.headline)
                    HStack(spacing: 12) {
                        themeButton("Paper", value: "light", color: .white, ink: .black)
                        themeButton("Sepia", value: "sepia", color: SwiftUI.Color(red: 0.97, green: 0.93, blue: 0.83), ink: .black)
                        themeButton("Night", value: "dark", color: SwiftUI.Color(white: 0.09), ink: .white)
                    }
                }
                VStack(alignment: .leading, spacing: 18) {
                    Text("Page layout").font(.headline)
                    Toggle("Continuous scrolling", isOn: $scroll)
                    HStack { Text("Line spacing"); Spacer(); Text(line.formatted(.number.precision(.fractionLength(1)))).foregroundStyle(.secondary).monospacedDigit() }
                    Slider(value: $line, in: 1...2.5, step: 0.1).accessibilityLabel("Line spacing")
                    HStack { Text("Margins"); Spacer(); Text(margin.formatted(.number.precision(.fractionLength(1)))).foregroundStyle(.secondary).monospacedDigit() }
                    Slider(value: $margin, in: 0.3...2, step: 0.1).accessibilityLabel("Margins")
                }
                Button("Reset reader preferences") { reset = true }.font(.subheadline).frame(maxWidth: .infinity).padding(.vertical, 6)
            }.padding(24)
        }.background(SwiftUI.Color(.systemGroupedBackground))
            .confirmationDialog("Reset reader appearance?", isPresented: $reset, titleVisibility: .visible) {
                Button("Reset preferences", role: .destructive) { size = 110; line = 1.5; margin = 1; font = "Serif"; theme = "light"; scroll = false; changed() }
            }.onAppear { size = ReaderSettings.bounded(size, in: ReaderSettings.sizeRange, fallback: 110) }
            .onChange(of: size) { changed() }.onChange(of: line) { changed() }.onChange(of: margin) { changed() }
            .onChange(of: font) { changed() }.onChange(of: theme) { changed() }.onChange(of: scroll) { changed() }
    }
    private func themeButton(_ title: String, value: String, color: SwiftUI.Color, ink: SwiftUI.Color) -> some View {
        Button { theme = value } label: {
            VStack(spacing: 8) { Text("Aa").font(.system(.title2, design: .serif)); Text(title).font(.caption.weight(.medium)) }
                .foregroundStyle(ink).frame(maxWidth: .infinity).padding(.vertical, 14)
                .background(color, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(theme == value ? SwiftUI.Color.accentColor : .primary.opacity(0.12), lineWidth: theme == value ? 2.5 : 1))
        }.buttonStyle(.plain).accessibilityLabel("\(title) theme").accessibilityAddTraits(theme == value ? .isSelected : [])
    }
}
struct ReaderAppearanceSheet: View {
    var changed: () -> Void
    var close: () -> Void
    var body: some View {
        NavigationStack {
            ReaderAppearance(changed: changed).navigationTitle("Reading style").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done", action: close).accessibilityIdentifier("appearance.done") } }
        }.tint(SwiftUI.Color("AccentColor"))
    }
}
