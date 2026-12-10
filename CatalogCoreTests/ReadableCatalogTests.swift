import XCTest
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import FolioCatalogCore

final class ReadableCatalogTests: XCTestCase {
    func fixture(_ name: String, ext: String = "xml") throws -> Data { try Data(contentsOf: XCTUnwrap(Bundle.module.url(forResource: name, withExtension: ext, subdirectory: "Fixtures"))) }
    func testPublisherAPIMapsLiveLicensedPDFAndRealLocale() throws {
        let page = try JSONDecoder().decode(OpenStaxPage.self, from: fixture("openstax", ext: "json"))
        let b = try XCTUnwrap(page.items.first?.book)
        XCTAssertEqual(b.origin, "OpenStax"); XCTAssertEqual(b.title, "Additive Manufacturing Essentials")
        XCTAssertEqual(b.languages, ["en"]); XCTAssertEqual(b.files.first?.format, "pdf")
        XCTAssertTrue(b.hasReadableDownload); XCTAssertTrue(b.files[0].rights.contains("by-nc-sa/4.0"))
        XCTAssertNil(b.cover); XCTAssertFalse(b.summary.contains("<p")); XCTAssertEqual(b.year, 2025)
    }
    func testPublisherRejectsUnreleasedMissingLicenseAndUntrustedFiles() throws {
        let original = try XCTUnwrap(JSONDecoder().decode(OpenStaxPage.self, from: fixture("openstax", ext: "json")).items.first)
        var b = original; b.book_state = "coming_soon"; XCTAssertNil(b.book)
        b = original; b.license_url = nil; XCTAssertNil(b.book)
        b = original; b.license_url = "https://creativecommons.org.evil.invalid/licenses/by/4.0/"; XCTAssertNil(b.book)
        b = original; b.pdf_url = "https://evil.invalid/book.pdf"; XCTAssertNil(b.book)
        b = original; b.pdf_url = "https://assets.openstax.org/file.exe"; XCTAssertNil(b.book)
    }
    func testDefaultShelvesExcludeMetadataLoansAndUnsupportedFiles() throws {
        let confirmed = try XCTUnwrap(GutenbergOPDS.parse(fixture("edition")).books.first)
        var metadata = confirmed; metadata.id = "metadata"; metadata.files = []; metadata.availability = "Borrow through source"
        var unsupported = confirmed; unsupported.id = "unsupported"; unsupported.files = Array(unsupported.files.prefix(1)); unsupported.files[0].format = "mobi"
        let f = CatalogFilters(); XCTAssertEqual(f.availability, .downloadable); XCTAssertEqual(f.activeCount, 0)
        XCTAssertEqual(CatalogQuery.select([confirmed, metadata, unsupported], filters: f, sort: .title).map(\.id), [confirmed.id])
        XCTAssertEqual(CatalogQuery.select([confirmed, metadata, unsupported], filters: .broadCatalog, sort: .title).count, 3)
    }
    func testMatchingRequiresTitleAuthorAndCompatibleLanguage() throws {
        let b = try XCTUnwrap(GutenbergOPDS.parse(fixture("edition")).books.first)
        var a = b; a.authors = ["Jane Austen, 1775-1817"]; XCTAssertTrue(b.matchesWork(a))
        a.authors = ["Other Author"]; XCTAssertFalse(b.matchesWork(a))
        a = b; a.title += " Study Guide"; XCTAssertFalse(b.matchesWork(a))
        a = b; a.languages = ["fr"]; XCTAssertFalse(b.matchesWork(a))
        a = b; a.authors = []; XCTAssertFalse(b.matchesWork(a))
        a = b; a.title = "Prejudice and Pride"; XCTAssertFalse(b.matchesWork(a))
    }
    func testArchiveLookupFindsReorderedAuthorsAndPrioritizesLicensedCandidates() throws {
        let b = Book(id: "test", title: "Pride and Prejudice", authors: ["Jane Austen"], source: URL(string: "https://openlibrary.org")!, origin: "Open Library")
        let url = try XCTUnwrap(CatalogService.archiveEditionSearchURL(for: b))
        let q = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "q" }?.value)
        XCTAssertTrue(q.contains("creator:(\"Jane\" AND \"Austen\")"))
        XCTAssertTrue(q.contains("licenseurl:")); XCTAssertTrue(q.contains("creativecommons.org/publicdomain/zero/1.0/"))
        var missingAuthor = b; missingAuthor.authors = []; XCTAssertNil(CatalogService.archiveEditionSearchURL(for: missingAuthor))
    }
    func testMetadataOnlyPagesDoNotOfferMoreEmptyFreeShelves() {
        var c = CatalogCursor(gutenberg: nil, openLibrary: 2)
        XCTAssertTrue(c.hasMore(for: .all)); XCTAssertFalse(c.hasMore(for: .downloadable))
        c.openStax = 2; XCTAssertTrue(c.hasMore(for: .downloadable))
        c.openStax = nil; c.gutenberg = 2; XCTAssertTrue(c.hasMore(for: .downloadable))
    }
    func testCompactEPUBRetainsRightsAndMaintenanceFallbackDoesNotBypassAccessErrors() throws {
        let b = try XCTUnwrap(GutenbergOPDS.parse(fixture("edition")).books.first)
        let compact = try XCTUnwrap(b.files.first(where: \.isCompactEPUB))
        XCTAssertLessThan(try XCTUnwrap(compact.expectedBytes), 1_000_000)
        XCTAssertTrue(compact.rights.contains("public domain")); XCTAssertTrue(compact.downloadLabel.contains("Text only"))
        XCTAssertEqual(GutenbergMirror.url(for: compact.url, status: 503)?.absoluteString, "https://gutenberg.pglaf.org/cache/epub/1342/pg1342.epub")
        for status in [401, 403, 404, 429] { XCTAssertNil(GutenbergMirror.url(for: compact.url, status: status)) }
    }
    func testPartialVerificationDoesNotConsumeTheNextPage() {
        var c = CatalogCursor(openStax: 1)
        c.apply(CatalogUpdate(source: .gutenberg, next: 2, isPartial: true)); XCTAssertEqual(c.gutenberg, 1)
        c.apply(CatalogUpdate(source: .gutenberg, next: 2)); XCTAssertEqual(c.gutenberg, 2)
        c.apply(CatalogUpdate(source: .openStax, next: nil)); XCTAssertNil(c.openStax)
    }
    func testFreeShelvesVerifyBeforeYieldingAndNeverLeakMetadataOnly() async throws {
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [ReadableStub.self]
        let service = CatalogService(session: URLSession(configuration: config))
        var received: [Book] = [], sawPartial = false
        let f = CatalogFilters(source: .gutenberg)
        for await update in await service.updates("Pride", filters: f) {
            XCTAssertTrue(update.books.allSatisfy(\.hasReadableDownload)); received += update.books
            sawPartial = sawPartial || update.isPartial
        }
        XCTAssertTrue(sawPartial); XCTAssertEqual(received.map(\.id), ["gutenberg:1342"])
    }
    func testFreeEditionFinderMatchesAcrossSourcesAndKeepsLicenseChecks() async throws {
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [ReadableStub.self]
        let service = CatalogService(session: URLSession(configuration: config))
        let original = Book(id: "ol:test", title: "Pride and Prejudice", authors: ["Jane Austen"], source: URL(string: "https://openlibrary.org/works/test")!, origin: "Open Library")
        let result = await service.freeEditions(for: original)
        let editions = result.books.flatMap { [$0] + $0.alternateEditions }
        XCTAssertTrue(result.messages.isEmpty, result.messages.joined(separator: " · ")); XCTAssertEqual(Set(editions.map(\.origin)), ["Project Gutenberg", "Internet Archive"])
        XCTAssertTrue(editions.allSatisfy(\.hasReadableDownload)); XCTAssertFalse(editions.contains { $0.id == "archive:restricted" })
    }
}
private final class ReadableStub: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let url = request.url else { return }
        do {
            var data: Data
            if url.host == "www.gutenberg.org" {
                let name = url.path.contains("search.opds") ? "search" : "edition"
                data = try Data(contentsOf: XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "xml", subdirectory: "Fixtures")))
                if name == "edition", url.lastPathComponent == "26301.opds" {
                    let text = String(decoding: data, as: UTF8.self).replacingOccurrences(of: "1342", with: "26301")
                        .replacingOccurrences(of: "Public domain in the USA.", with: "Unknown")
                    data = Data(text.utf8)
                }
            } else if url.host == "openstax.org" { data = Data(#"{"meta":{"total_count":0},"items":[]}"#.utf8) }
            else if url.host == "wolnelektury.pl" { data = Data("[]".utf8) }
            else if url.path.contains("advancedsearch") {
                data = Data(#"{"response":{"docs":[{"identifier":"licensed","title":"Pride and Prejudice","creator":"Austen, Jane"},{"identifier":"restricted","title":"Pride and Prejudice","creator":["Jane Austen"]}]}}"#.utf8)
            } else {
                let restricted = url.path.hasSuffix("restricted")
                data = Data(("{\"metadata\":{\"licenseurl\":\"https://creativecommons.org/publicdomain/zero/1.0/\",\"access_restricted_item\":\(restricted)},\"files\":[{\"name\":\"book.epub\",\"size\":\"5000\"}]}").utf8)
            }
            client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: nil)!, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data); client?.urlProtocolDidFinishLoading(self)
        } catch { client?.urlProtocol(self, didFailWithError: error) }
    }
    override func stopLoading() {}
}
