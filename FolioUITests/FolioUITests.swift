import XCTest

final class FolioUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }
    func testFiveTabsAndReaderSettings() {
        let app = XCUIApplication(); app.launch()
        for title in ["Search", "Library", "Activity", "Settings", "Discover"] {
            let tab = app.tabBars.buttons[title]
            XCTAssertTrue(tab.waitForExistence(timeout: 20)); tab.tap()
        }
        app.tabBars.buttons["Settings"].tap()
        app.buttons["Reader preferences"].tap()
        XCTAssertTrue(app.switches["Continuous scrolling"].waitForExistence(timeout: 10))
        for _ in 0..<5 where !app.switches["Continuous scrolling"].isHittable { app.swipeUp() }
        app.switches["Continuous scrolling"].tap()
    }
    func testDiscoverGenreDoesNotTurnTitleSearchIntoSubjectSearch() {
        let app = XCUIApplication(); app.launch()
        let genre = app.buttons["genre.Fiction"]
        XCTAssertTrue(genre.waitForExistence(timeout: 15)); genre.tap()
        let search = app.textFields["catalog.query"]
        XCTAssertTrue(search.waitForExistence(timeout: 10)); search.tap(); search.typeText("Pride and Prejudice\n")
        app.buttons["catalog.filters"].tap()
        let field = app.descendants(matching: .any).matching(identifier: "filters.field").firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10)); XCTAssertTrue(field.label.contains("All"))
        let short = app.buttons["Under 200"]
        for _ in 0..<5 where !short.isHittable { app.swipeUp() }
        XCTAssertTrue(short.waitForExistence(timeout: 10)); short.tap()
        let filterCapture = XCTAttachment(screenshot: app.screenshot()); filterCapture.name = "Folio — length, year and rating filters"; filterCapture.lifetime = .keepAlways; add(filterCapture)
        app.buttons["filters.apply"].tap()
        XCTAssertTrue(app.buttons["catalog.filters"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["catalog.filters"].label.contains("2"))
        XCTAssertEqual(app.textFields["catalog.query"].value as? String, "Pride and Prejudice")
        let capture = XCTAttachment(screenshot: app.screenshot()); capture.name = "Cozy Discover search and filters"; capture.lifetime = .keepAlways; add(capture)
    }
    func testCozyLibraryPalettes() {
        let app = XCUIApplication(); app.launch()
        for theme in ["Candlelit Reading Room", "Vintage Library Card", "Rainy Bookshop"] {
            app.tabBars.buttons["Settings"].tap()
            let picker = app.buttons["settings.libraryTheme"]
            XCTAssertTrue(picker.waitForExistence(timeout: 10)); picker.tap()
            app.buttons[theme].tap()
            app.tabBars.buttons["Discover"].tap()
            XCTAssertTrue(app.textFields["catalog.query"].waitForExistence(timeout: 10))
            _ = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "book.")).firstMatch.waitForExistence(timeout: 3)
            let capture = XCTAttachment(screenshot: app.screenshot()); capture.name = "Folio — " + theme; capture.lifetime = .keepAlways; add(capture)
        }
        app.tabBars.buttons["Settings"].tap(); app.buttons["settings.libraryTheme"].tap(); app.buttons["Candlelit Reading Room"].tap()
    }
    func testReadableShelvesDefaultAndBroaderCatalogIsAnExplicitChoice() {
        let app = XCUIApplication(); app.launch()
        app.buttons["catalog.filters"].tap()
        let scope = app.buttons["filters.availability"]
        XCTAssertTrue(scope.waitForExistence(timeout: 10)); XCTAssertTrue(scope.label.contains("Free ebooks to read"))
        scope.tap(); app.buttons["Broader catalog"].tap()
        app.buttons["filters.apply"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Broader catalog ·")).firstMatch.waitForExistence(timeout: 10))
        app.buttons["catalog.filters"].tap()
        app.buttons["filters.availability"].tap(); app.buttons["Free ebooks to read"].tap()
        app.buttons["filters.apply"].tap()
        let banner = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Broader catalog ·")).firstMatch
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: banner)], timeout: 10), .completed)
    }
    // Real network integration: no hardcoded results or fake EPUB.
    // Availability of public services is required.
    func testLiveGutenbergDownloadReaderAndRelaunch() throws {
        try liveDownloadReaderAndRelaunch(query: "Pride and Prejudice", id: "gutenberg:1342", downloadIdentifier: "download.epub.compact")
    }
    func testLiveWolneLekturyDownloadReaderAndRelaunch() throws {
        try liveDownloadReaderAndRelaunch(query: "Lalka", id: "wolne:lalka", downloadIdentifier: "download.epub")
    }
    private func liveDownloadReaderAndRelaunch(query: String, id: String, downloadIdentifier: String) throws {
        let app = XCUIApplication(); app.launch()
        app.tabBars.buttons["Search"].tap()
        let search = app.textFields["catalog.query"]
        XCTAssertTrue(search.waitForExistence(timeout: 20))
        search.tap(); search.typeText(query + "\n")
        let book = app.descendants(matching: .any).matching(identifier: "book." + id).firstMatch
        if !book.waitForExistence(timeout: 45) {
            let retry = app.buttons["catalog.retry"]
            if retry.exists && retry.isHittable { retry.tap() }
        }
        let found = book.waitForExistence(timeout: 45)
        if !found {
            print("FOLIO CATALOG DIAGNOSTIC: " + app.debugDescription)
            let capture = XCTAttachment(screenshot: app.screenshot()); capture.lifetime = .keepAlways; add(capture)
        }
        if !found && id.hasPrefix("gutenberg:") && app.staticTexts.allElementsBoundByIndex.contains(where: {
            $0.label.hasPrefix("Project Gutenberg:") && ($0.label.localizedCaseInsensitiveContains("timed out") || $0.label.localizedCaseInsensitiveContains("did not respond in time"))
        }) {
            throw XCTSkip("Live Gutendex timed out. Reader rendering/offline tests run separately; search/download flow is unverified for this run. See attached diagnostics.")
        }
        XCTAssertTrue(found, "Live search did not return \(id); see catalog diagnostic"); book.tap()
        // Exercise a real compact EPUB; illustrated scans can be tens of MB.
        let download = app.buttons[downloadIdentifier].firstMatch
        for _ in 0..<5 where !download.isHittable { app.swipeUp() }
        if download.exists { download.tap() }
        let read = app.buttons["reader.open"]
        let readiness = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            read.exists || app.staticTexts["download.error"].exists
        }, object: nil)
        let result = XCTWaiter.wait(for: [readiness], timeout: 300)
        let readable = result == .completed && read.exists
        if !readable {
            print("FOLIO DOWNLOAD DIAGNOSTIC: " + app.debugDescription)
            let capture = XCTAttachment(screenshot: app.screenshot()); capture.lifetime = .keepAlways; add(capture)
        }
        XCTAssertTrue(readable, "Downloaded edition did not become readable; see diagnostic hierarchy")
        for _ in 0..<5 where !read.isHittable { app.swipeDown() }
        read.tap()
        XCTAssertTrue(app.webViews.firstMatch.waitForExistence(timeout: 90))
        let screenshot = XCTAttachment(screenshot: app.screenshot()); screenshot.name = "Live book — reader controls"; screenshot.lifetime = .keepAlways; add(screenshot)
        app.buttons["Reader options"].tap()
        app.buttons["Hide reading controls"].tap()
        XCTAssertTrue(app.buttons["Show reading controls"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Reader appearance"].isHittable)
        app.buttons["Show reading controls"].tap()
        app.buttons["Reader appearance"].tap()
        let size = app.sliders["Font size"]
        XCTAssertTrue(size.waitForExistence(timeout: 10))
        size.adjust(toNormalizedSliderPosition: 0.5)
        app.buttons["appearance.done"].tap()
        let bookmark = app.buttons["Bookmark this position"]
        XCTAssertTrue(bookmark.waitForExistence(timeout: 20)); bookmark.tap()
        app.webViews.firstMatch.swipeLeft()
        app.terminate(); app.launch()
        app.tabBars.buttons["Library"].tap()
        let saved = app.descendants(matching: .any).matching(identifier: "library." + id).firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 30)); saved.tap()
        let resume = app.buttons["reader.open"]
        for _ in 0..<5 where !resume.isHittable { app.swipeUp() }
        XCTAssertTrue(resume.waitForExistence(timeout: 20)); resume.tap()
        XCTAssertTrue(app.webViews.firstMatch.waitForExistence(timeout: 90))
        app.buttons["Chapters, search and annotations"].tap()
        app.buttons["Bookmarks, highlights and notes"].tap()
        XCTAssertTrue(app.navigationBars["Annotations"].waitForExistence(timeout: 10))
        let savedAnnotation = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "annotation.")).firstMatch
        XCTAssertTrue(savedAnnotation.waitForExistence(timeout: 10), "A saved bookmark must survive relaunch")
        XCTAssertFalse(app.staticTexts["Save a bookmark or highlight to find it here."].exists)
        app.buttons["Done"].tap()
        let close = app.buttons["reader.close"]
        if close.waitForExistence(timeout: 5) { close.tap() }
        let delete = app.buttons["Delete download"]
        for _ in 0..<5 where !delete.isHittable { app.swipeUp() }
        XCTAssertTrue(delete.waitForExistence(timeout: 10)); delete.tap()
        XCTAssertTrue(app.buttons["Delete file"].waitForExistence(timeout: 10))
        app.buttons["Delete file"].tap()
        let removed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.buttons["reader.open"])
        XCTAssertEqual(XCTWaiter.wait(for: [removed], timeout: 10), .completed, "The removed file must no longer be offered for reading")
        XCTAssertTrue(app.buttons["download.epub"].firstMatch.waitForExistence(timeout: 10))
        let deletedCapture = XCTAttachment(screenshot: app.screenshot()); deletedCapture.name = "Deleted download — library record retained"; deletedCapture.lifetime = .keepAlways; add(deletedCapture)
        // Reopen after termination to verify this is persistent state, not a transient UI.
        app.terminate(); app.launch(); app.tabBars.buttons["Library"].tap()
        let retained = app.descendants(matching: .any).matching(identifier: "library." + id).firstMatch
        XCTAssertTrue(retained.waitForExistence(timeout: 20)); retained.tap()
        XCTAssertTrue(app.buttons["download.epub"].firstMatch.waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["reader.open"].exists)
        // Persistence values are asserted by disk-reopen unit tests. A physical
        // device with airplane mode is still required by docs/ACCEPTANCE.md.
    }
}
