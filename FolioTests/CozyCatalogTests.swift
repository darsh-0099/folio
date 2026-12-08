import XCTest
import UIKit
import SwiftUI
@testable import Folio

@MainActor final class CozyCatalogTests: XCTestCase {
    func testGenreChoiceDoesNotSilentlyChangeTheSearchField() {
        let model = CatalogViewModel(); model.query = "Pride and Prejudice"
        model.chooseGenre("Fiction")
        XCTAssertEqual(model.request.field, "q"); XCTAssertEqual(model.request.query, "Pride and Prejudice")
        XCTAssertEqual(model.request.genre, "Fiction")
        model.chooseGenre("Fiction"); XCTAssertTrue(model.request.genre.isEmpty)
    }
    func testDetailedFiltersAndLocalSortDoNotDiscardLoadedSearchPages() {
        let model = CatalogViewModel(); model.query = "Pride"
        let request = model.request
        model.filters.maximumPages = 200; model.filters.minimumRating = 4; model.sort = .shortest
        XCTAssertEqual(model.request, request)
    }
    func testSourceAndLanguageChangeTheRemoteRequest() {
        let model = CatalogViewModel(); let initial = model.request
        model.filters.language = "fr"; XCTAssertNotEqual(model.request, initial)
        let french = model.request; model.filters.source = .gutenberg; XCTAssertNotEqual(model.request, french)
    }
    func testDefaultShelvesRequireReadableFilesAndScopeChangesReload() {
        let model = CatalogViewModel()
        XCTAssertEqual(model.filters.availability, .downloadable); XCTAssertEqual(model.filters.activeCount, 0)
        let original = model.request; model.filters.availability = .all
        XCTAssertNotEqual(model.request, original)
        model.resetFilters(); XCTAssertEqual(model.filters.availability, .downloadable)
    }
    func testLibraryAtmospherePersistsAndUpdatesTheReaderPaper() {
        let appearance = LibraryAppearance.shared, previous = LibraryAppearance.shared.theme
        defer { appearance.theme = previous }
        appearance.theme = .card
        XCTAssertEqual(LibraryTheme.current, .card)
        XCTAssertEqual(ReaderSettings.preferences.backgroundColor?.rawValue, LibraryTheme.card.readerPaperHex)
    }
    func testEveryPaletteHasReadableTextAndSelectedControlsInBothModes() {
        func luminance(_ color: UIColor) -> Double {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            color.getRed(&r, green: &g, blue: &b, alpha: &a)
            func linear(_ c: CGFloat) -> Double { let c = Double(c); return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
        }
        for theme in LibraryTheme.allCases {
            for style in [UIUserInterfaceStyle.light, .dark] {
                let traits = UITraitCollection(userInterfaceStyle: style)
                for pair in [(theme.ink, theme.canvas), (theme.secondaryInk, theme.canvas), (theme.onAccent, theme.accent)] {
                    let a = luminance(UIColor(pair.0).resolvedColor(with: traits)), b = luminance(UIColor(pair.1).resolvedColor(with: traits))
                    XCTAssertGreaterThanOrEqual((max(a,b) + 0.05) / (min(a,b) + 0.05), 4.5, "\(theme.name) \(style) contrast")
                }
            }
        }
    }

}
