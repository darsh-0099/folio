import XCTest
import SwiftData
import UIKit
import ReadiumNavigator
import ReadiumShared
@testable import Folio

@MainActor final class ReaderPreferenceTests: XCTestCase {
    private func isolatedDefaults() -> UserDefaults { UserDefaults(suiteName: "Folio-reader-tests-\(UUID().uuidString)")! }
    func testExistingPercentageIsConvertedToReadiumMultiplier() {
        let defaults = isolatedDefaults()
        defaults.set(110.0, forKey: "readerSize")
        XCTAssertEqual(ReaderSettings.preferences(from: defaults).fontSize, 1.1)
        XCTAssertEqual(defaults.double(forKey: "readerSize"), 110, "Upgrade must preserve the stored percentage")
    }
    func testEverySliderStepProducesABoundedMultiplier() {
        for percentage in stride(from: 70.0, through: 220, by: 10) {
            XCTAssertEqual(ReaderSettings.fontScale(percent: percentage), percentage / 100, accuracy: 0.0001)
        }
        XCTAssertEqual(ReaderSettings.fontScale(percent: .nan), 1.1)
        XCTAssertEqual(ReaderSettings.fontScale(percent: .infinity), 1.1)
        XCTAssertEqual(ReaderSettings.fontScale(percent: -10), 0.7)
        XCTAssertEqual(ReaderSettings.fontScale(percent: 900), 2.2)
    }
    func testFreshInstallHasReadableDefaultsAndOneColumn() {
        let prefs = ReaderSettings.preferences(from: isolatedDefaults())
        XCTAssertEqual(prefs.fontSize, 1.1); XCTAssertEqual(prefs.columnCount, .one)
        XCTAssertEqual(prefs.lineHeight, 1.5); XCTAssertEqual(prefs.pageMargins, 1)
    }
    func testInvalidLayoutPreferencesCannotCollapseThePage() {
        let defaults = isolatedDefaults(); defaults.set(-100, forKey: "readerLine"); defaults.set(300, forKey: "readerMargin")
        let prefs = ReaderSettings.preferences(from: defaults)
        XCTAssertEqual(prefs.lineHeight, 1); XCTAssertEqual(prefs.pageMargins, 2)
    }
    func testNightThemeUsesReadableInkAndBackground() {
        let defaults = isolatedDefaults(); defaults.set("dark", forKey: "readerTheme")
        let prefs = ReaderSettings.preferences(from: defaults)
        XCTAssertEqual(prefs.theme, .dark)
        XCTAssertEqual(prefs.backgroundColor?.rawValue, 0x151719)
        XCTAssertEqual(prefs.textColor?.rawValue, 0xEEEDE8)
    }
}

/// The reader is laid out inside simulated safe bounds. This keeps the host
/// simulator's portrait notch from being applied to the wide test container.
@MainActor private final class RenderingWindow: UIWindow {
    override var safeAreaInsets: UIEdgeInsets { .zero }
}

/// Exercises actual Readium/WKWebView layout. The old 110x setting fails these
/// assertions even though the web view opens and navigation buttons work.
@MainActor final class ReaderRenderingTests: XCTestCase {
    private let keys = ["readerSize", "readerLine", "readerMargin", "readerFont", "readerTheme", "readerScroll"]
    private func metrics(_ controller: EPUBController, width: Double, minimumFont: Double = 10, maximumFont: Double = 42, minimumHeight: Double = 0) async throws -> [String: Double] {
        let deadline = Date().addingTimeInterval(40)
        let script = #"""
        (() => {
            const p = document.querySelector('p'); if (!p) return null;
            const range = document.createRange(); range.selectNodeContents(p);
            const lines = Array.from(range.getClientRects()).filter(r => r.width > 0);
            const visible = lines.filter(r => r.left < innerWidth && r.right > 0 && r.top < innerHeight && r.bottom > 0);
            return {font: parseFloat(getComputedStyle(p).fontSize), width: innerWidth,
                scale: visualViewport ? visualViewport.scale : 1,
                lineWidth: Math.max(...lines.map(r => r.width)), visibleLines: visible.length, height: innerHeight};
        })()
        """#
        var last: [String: Double] = [:]
        while Date() < deadline {
            if let navigator = controller.navigator, navigator.currentLocation != nil, let result = try? await navigator.evaluateJavaScript(script).get(), let numbers = result as? [String: NSNumber] {
                last = numbers.mapValues(\.doubleValue)
                if let font = last["font"], font >= minimumFont, font <= maximumFont, abs((last["width"] ?? 0) - width) < 4, (last["height"] ?? 0) > minimumHeight { return last }
            }
            try await Task.sleep(for: .milliseconds(150))
        }
        XCTFail("Readium did not produce a readable viewport: \(last)")
        throw FolioError.message("Rendered text or viewport is outside readable bounds: \(last)")
    }
    private func exercise(width: CGFloat, height: CGFloat, adjustSize: Bool) async throws {
        let defaults = UserDefaults.standard
        let saved = Dictionary(uniqueKeysWithValues: keys.map { ($0, defaults.object(forKey: $0)) })
        defer { for key in keys { if let value = saved[key] ?? nil { defaults.set(value, forKey: key) } else { defaults.removeObject(forKey: key) } } }
        defaults.set(110.0, forKey: "readerSize"); defaults.set(1.5, forKey: "readerLine"); defaults.set(1.0, forKey: "readerMargin")
        defaults.set("Serif", forKey: "readerFont"); defaults.set("light", forKey: "readerTheme"); defaults.set(false, forKey: "readerScroll")
        let store = try ModelContainer(for: LibraryBook.self, Annotation.self, ReadingDay.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = ModelContext(store)
        let fixture = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "Minimal", withExtension: "epub"))
        let record = try await BookImporter.importBook(at: fixture, context: context)
        defer { try? LibraryFiles.remove(record) }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first { $0.isKeyWindow }
        let window = RenderingWindow(windowScene: scene)
        let host = UIViewController(); window.rootViewController = host
        let reader = EPUBController(record: record, context: context)
        let navigation = UINavigationController(rootViewController: reader); navigation.setNavigationBarHidden(true, animated: false)
        window.makeKeyAndVisible()
        host.addChild(navigation); host.view.addSubview(navigation.view); navigation.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([navigation.view.leadingAnchor.constraint(equalTo: host.view.leadingAnchor), navigation.view.topAnchor.constraint(equalTo: host.view.safeAreaLayoutGuide.topAnchor), navigation.view.widthAnchor.constraint(equalToConstant: width), navigation.view.heightAnchor.constraint(equalToConstant: height)])
        navigation.didMove(toParent: host); host.view.layoutIfNeeded()
        defer { reader.clock?.stop(); window.isHidden = true; window.rootViewController = nil; previous?.makeKeyAndVisible() }
        let first = try await metrics(reader, width: Double(width))
        XCTAssertEqual(try XCTUnwrap(first["scale"]), 1, accuracy: 0.05)
        XCTAssertGreaterThan(try XCTUnwrap(first["lineWidth"]), 60)
        XCTAssertLessThanOrEqual(try XCTUnwrap(first["lineWidth"]), Double(width) + 2)
        XCTAssertGreaterThan(try XCTUnwrap(first["visibleLines"]), 0, "The first paragraph must actually be visible")
        print("FOLIO_RENDER_METRICS \(Int(width))x\(Int(height)): \(first)")
        attach(reader, name: "Reader-\(Int(width))x\(Int(height))-110-percent")
        reader.chrome.bookmark.sendActions(for: .touchUpInside)
        let savedBookmark = try XCTUnwrap(context.fetch(FetchDescriptor<Annotation>()).first)
        XCTAssertEqual(savedBookmark.bookID, record.id)
        XCTAssertNotNil(try Locator(jsonString: savedBookmark.locator))
        XCTAssertNotNil(record.locator)
        let startingHeight = try XCTUnwrap(first["height"])
        if reader.chrome.focused {
            // Wide layouts start in focus mode so short viewports remain readable.
            reader.toggleFocus(); host.view.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(400))
            let controls = try await metrics(reader, width: Double(width))
            XCTAssertLessThan(try XCTUnwrap(controls["height"]), startingHeight)
            reader.toggleFocus(); host.view.layoutIfNeeded()
            _ = try await metrics(reader, width: Double(width), minimumHeight: try XCTUnwrap(controls["height"]) + 20)
        } else {
            reader.toggleFocus(); host.view.layoutIfNeeded()
            let expanded = try await metrics(reader, width: Double(width), minimumHeight: startingHeight + 20)
            XCTAssertGreaterThan(try XCTUnwrap(expanded["height"]), startingHeight)
        }
        XCTAssertTrue(reader.chrome.header.isHidden); XCTAssertFalse(reader.chrome.reveal.isHidden)
        attach(reader, name: "Reader-\(Int(width))x\(Int(height))-focus")
        if adjustSize { reader.toggleFocus(); host.view.layoutIfNeeded() }
        if adjustSize {
            defaults.set(220.0, forKey: "readerSize"); reader.applyAppearance()
            let large = try await metrics(reader, width: Double(width), minimumFont: try XCTUnwrap(first["font"]) * 1.8, maximumFont: try XCTUnwrap(first["font"]) * 2.2)
            XCTAssertEqual(try XCTUnwrap(large["font"]) / XCTUnwrap(first["font"]), 2, accuracy: 0.2)
            attach(reader, name: "Reader-\(Int(width))x\(Int(height))-220-percent")
        }
    }
    private func attach(_ reader: UIViewController, name: String) {
        let renderer = UIGraphicsImageRenderer(bounds: reader.view.bounds)
        let image = renderer.image { _ in reader.view.drawHierarchy(in: reader.view.bounds, afterScreenUpdates: true) }
        let attachment = XCTAttachment(image: image); attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
    func testNarrowReaderRendersNormalTextAndRespondsToFontChanges() async throws { try await exercise(width: 320, height: 640, adjustSize: true) }
    func testWideReaderRetainsLegibleTextAndFocusMode() async throws { try await exercise(width: 640, height: 320, adjustSize: false) }
}
