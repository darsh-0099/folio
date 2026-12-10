import XCTest
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import FolioCatalogCore

final class WolneLekturyTests: XCTestCase {
    private func fixture(_ name: String) throws -> Data { try Data(contentsOf: XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))) }
    func testOfficialPublisherEditionOffersEPUBAndPreservesLanguageAndCredits() throws {
        let edition = try JSONDecoder().decode(WolneLekturyCatalog.Edition.self, from: fixture("wolne-edition"))
        let book = try XCTUnwrap(edition.book(slug: "lalka"))
        XCTAssertEqual(book.id, "wolne:lalka"); XCTAssertEqual(book.title, "Lalka")
        XCTAssertEqual(book.authors, ["Bolesław Prus"]); XCTAssertEqual(book.languages, ["pol"])
        XCTAssertEqual(book.files.map(\.format), ["epub", "pdf"]); XCTAssertTrue(book.hasReadableDownload)
        XCTAssertTrue(book.files.allSatisfy { $0.rights.contains(WolneLekturyCatalog.termsURL.absoluteString) })
        XCTAssertTrue(book.subjects.contains("Fiction")); XCTAssertNil(book.year)
    }
    func testPreviewsAndUnknownPreviewStatusNeverBecomeFreeBooks() throws {
        var edition = try JSONDecoder().decode(WolneLekturyCatalog.Edition.self, from: fixture("wolne-edition"))
        edition.preview = true; XCTAssertFalse(try XCTUnwrap(edition.book(slug: "lalka")).hasReadableDownload)
        edition.preview = nil; XCTAssertFalse(try XCTUnwrap(edition.book(slug: "lalka")).hasReadableDownload)
    }
    func testUntrustedAndUnrelatedFileURLsAreRejected() throws {
        var edition = try JSONDecoder().decode(WolneLekturyCatalog.Edition.self, from: fixture("wolne-edition"))
        edition.epub = "https://wolnelektury.pl.evil.invalid/media/book/epub/lalka.epub"
        edition.pdf = "https://wolnelektury.pl/media/book/pdf/another.pdf"
        XCTAssertFalse(try XCTUnwrap(edition.book(slug: "lalka")).hasReadableDownload)
        edition.url = "https://untrusted.invalid/katalog/lektura/lalka/"; XCTAssertNil(edition.book(slug: "lalka"))
        XCTAssertNil(WolneLekturyCatalog.detailURL("../lalka")); XCTAssertNil(WolneLekturyCatalog.detailURL("lalka?query=1"))
    }
    func testPublisherListingCannotGrantRightsAndSearchHandlesDiacritics() throws {
        let entry = try JSONDecoder().decode([WolneLekturyCatalog.Entry].self, from: fixture("wolne-list")).first
        let book = try XCTUnwrap(entry?.book)
        XCTAssertFalse(book.hasReadableDownload)
        XCTAssertTrue(WolneLekturyCatalog.matches(book, query: "Boleslaw Prus", field: "author"))
        XCTAssertFalse(WolneLekturyCatalog.matches(book, query: "Boleslaw", field: "title"))
    }
    func testPolishFilteringAndGroupingPreserveDifferentLanguagesAndTitles() throws {
        let edition = try JSONDecoder().decode(WolneLekturyCatalog.Edition.self, from: fixture("wolne-edition"))
        let book = try XCTUnwrap(edition.book(slug: "lalka"))
        let f = CatalogFilters(language: "pl", source: .wolneLektury)
        XCTAssertEqual(CatalogQuery.select([book], filters: f, sort: .title).count, 1)
        var other = book; other.id = "gutenberg:test"; other.origin = "Project Gutenberg"; other.languages = ["en"]; other.files = []
        XCTAssertEqual(Book.deduplicate([book, other]).count, 2)
        other.languages = ["pl"]; XCTAssertEqual(Book.deduplicate([book, other]).count, 1)
        other.title = "Lalka study guide"; XCTAssertEqual(Book.deduplicate([book, other]).count, 2)
    }
    func testPublisherPaginationIsIndependentAndFreeCursorDoesNotStopEarly() {
        var cursor = CatalogCursor(gutenberg: nil, openLibrary: nil, wolneLektury: 1)
        XCTAssertTrue(cursor.hasMore(for: .downloadable))
        cursor.apply(CatalogUpdate(source: .wolneLektury, next: 2, isPartial: true)); XCTAssertEqual(cursor.wolneLektury, 1)
        cursor.apply(CatalogUpdate(source: .wolneLektury, next: nil)); XCTAssertFalse(cursor.hasMore)
    }
    func testLiveClientPathVerifiesBeforeStreamingAndFiltersLanguage() async throws {
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [WolneStub.self]
        let service = CatalogService(session: URLSession(configuration: config))
        let cursor = CatalogCursor(gutenberg: nil, openLibrary: nil, wolneLektury: 1)
        let page = await service.search("Lalka", language: "pl", cursor: cursor, filters: CatalogFilters(language: "pl", source: .wolneLektury))
        XCTAssertTrue(page.messages.isEmpty, page.messages.joined(separator: " · ")); XCTAssertEqual(page.books.map(\.id), ["wolne:lalka"])
        XCTAssertTrue(page.books.allSatisfy(\.hasReadableDownload)); XCTAssertFalse(page.next.hasMore)
        let english = await service.search("Lalka", language: "en", cursor: cursor, filters: CatalogFilters(language: "en", source: .wolneLektury))
        XCTAssertTrue(english.books.isEmpty)
    }
}

private final class WolneStub: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { request.url?.host == "wolnelektury.pl" }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let url = request.url else { return }
        do {
            let name = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")) == "api/books" ? "wolne-list" : "wolne-edition"
            let data = try Data(contentsOf: XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures")))
            client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: nil)!, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data); client?.urlProtocolDidFinishLoading(self)
        } catch { client?.urlProtocol(self, didFailWithError: error) }
    }
    override func stopLoading() {}
}
