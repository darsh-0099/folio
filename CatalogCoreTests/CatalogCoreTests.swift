import XCTest
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import FolioCatalogCore

final class CatalogFilterTests: XCTestCase {
    func book(_ id: String, pages: Int? = nil, year: Int? = nil, rating: Double? = nil) -> Book {
        Book(id: id, title: id, authors: ["Author"], subjects: ["Love stories", "Fantasy fiction"], year: year, source: URL(string: "https://openlibrary.org/works/\(id)")!, origin: "Open Library", pageCount: pages, rating: rating)
    }
    func testUnknownLengthRemainsLastInBothDirections() {
        let books = [book("Unknown"), book("Long", pages: 500), book("Short", pages: 100)]
        XCTAssertEqual(CatalogQuery.select(books, filters: .broadCatalog, sort: .shortest).map(\.id), ["Short", "Long", "Unknown"])
        XCTAssertEqual(CatalogQuery.select(books, filters: .broadCatalog, sort: .longest).map(\.id), ["Long", "Short", "Unknown"])
    }
    func testYearLengthGenreAndRatingCombineAndExcludeUnknowns() {
        var f = CatalogFilters.broadCatalog; f.minimumYear = 1800; f.maximumYear = 1899; f.maximumPages = 300; f.minimumRating = 4; f.genre = "Romance"
        let books = [book("Match", pages: 200, year: 1813, rating: 4.2), book("Unknown"), book("Too long", pages: 600, year: 1813, rating: 5), book("Wrong year", pages: 150, year: 1950, rating: 4.5)]
        XCTAssertEqual(CatalogQuery.select(books, filters: f, sort: .rating).map(\.id), ["Match"])
    }
    func testInvalidFilterRangesAreRejected() {
        var f = CatalogFilters(); f.minimumPages = 300; f.maximumPages = 100; XCTAssertThrowsError(try f.validated())
        f = .init(); f.minimumRating = .nan; XCTAssertThrowsError(try f.validated())
        f = .init(); f.minimumYear = 2000; f.maximumYear = 1800; XCTAssertThrowsError(try f.validated())
    }
    func testAlternateEditionMetadataIsKeptSeparateButAvailableAsAnEstimate() {
        var b = book("A"); b.alternateEditions = [book("B", pages: 351, year: 1813, rating: 4.2)]
        XCTAssertNil(b.pageCount); XCTAssertEqual(b.catalogPages, 351); XCTAssertEqual(b.catalogYear, 1813)
    }
    func testRatingsDoNotInventValuesForUnknownBooks() {
        let books = [book("Unknown"), book("Four", rating: 4), book("Five", rating: 5)]
        XCTAssertEqual(CatalogQuery.select(books, filters: .broadCatalog, sort: .rating).map(\.id), ["Five", "Four", "Unknown"])
    }
    func testPopularityInterleavesSourceRanksInsteadOfComparingDifferentCounts() {
        var a = book("OL1"); a.readingLogCount = 900
        var b = book("PG1"); b.origin = "Project Gutenberg"; b.downloadCount = 100_000
        var c = book("OL2"); c.readingLogCount = 400
        var d = book("PG2"); d.origin = "Project Gutenberg"; d.downloadCount = 80_000
        let result = CatalogQuery.select([a,b,c,d], filters: .broadCatalog, sort: .popular)
        XCTAssertEqual(Set(result.prefix(2).map(\.id)), Set(["OL1","PG1"]))
    }
    func testNewOptionalMetadataDoesNotBreakExistingSavedBooks() throws {
        let data = try JSONEncoder().encode(book("old"))
        let decoded = try JSONDecoder().decode(Book.self, from: data)
        XCTAssertNil(decoded.pageCount); XCTAssertNil(decoded.rating); XCTAssertEqual(decoded.title, "old")
    }
    func testRealOpenLibraryMetadataDecodes() throws {
        let json = #"{"docs":[{"key":"/works/OL66554W","title":"Pride and Prejudice","first_publish_year":1813,"number_of_pages_median":351,"ratings_average":4.2,"ratings_count":432,"readinglog_count":8493}]}"#
        let b = try JSONDecoder().decode(OpenLibraryPage.self, from: Data(json.utf8)).docs[0].book
        XCTAssertEqual(b.pageCount, 351); XCTAssertEqual(b.rating, 4.2); XCTAssertEqual(b.ratingCount, 432)
    }
}
final class OPDSTests: XCTestCase {
    func fixture(_ name: String) throws -> Data { try Data(contentsOf: XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "xml", subdirectory: "Fixtures"))) }
    func testOfficialSearchListingsNeverAssumeDownloadRights() throws {
        let books = try GutenbergOPDS.parse(fixture("search")).books
        XCTAssertEqual(books.first?.id, "gutenberg:1342"); XCTAssertTrue(books.allSatisfy { $0.files.isEmpty })
    }
    func testOfficialRightsAndFormatsPreferEPUB3WithImages() throws {
        let b = try XCTUnwrap(GutenbergOPDS.parse(fixture("edition")).books.first)
        XCTAssertEqual(b.files.count, 2); XCTAssertTrue(b.files[0].url.path.contains("epub3.images")); XCTAssertEqual(b.authors, ["Austen, Jane"])
        XCTAssertNil(b.year, "Gutenberg issue date is not the work's first publication year")
        XCTAssertTrue(b.subjects.contains("Love stories")); XCTAssertEqual(b.languages, ["en"])
    }
    func testUnknownAndCopyrightedRightsNeverOfferFiles() throws {
        let text = String(decoding: try fixture("edition"), as: UTF8.self)
        for rights in ["Copyright protected.", "Unknown", "Not public domain in the USA."] {
            let books = try GutenbergOPDS.parse(Data(text.replacingOccurrences(of: "Public domain in the USA.", with: rights).utf8)).books
            XCTAssertTrue(books.allSatisfy { $0.files.isEmpty })
        }
    }
    func testExternalEntitiesAndMalformedXMLAreRejected() {
        XCTAssertThrowsError(try GutenbergOPDS.parse(Data("<!DOCTYPE feed SYSTEM 'file:///etc/passwd'><feed/>".utf8)))
        XCTAssertThrowsError(try GutenbergOPDS.parse(Data("<feed><entry>".utf8)))
    }
    func testOfficialPaginationUsesTheVerifiedPageSize() {
        let url = GutenbergOPDS.searchURL("pride", page: 2)
        XCTAssertTrue(url.absoluteString.contains("start_index=26"))
    }
}

private final class StreamStub: URLProtocol, @unchecked Sendable {
    static let lock = NSLock()
    static var cancelled = false
    var work: Task<Void, Never>?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let url = request.url else { return }
        let slow = url.host == "www.gutenberg.org"
        work = Task {
            if slow { try? await Task.sleep(for: .seconds(4)) }
            guard !Task.isCancelled else { return }
            let data = Data((slow ? "<feed xmlns='http://www.w3.org/2005/Atom'/>" : #"{"numFound":1,"docs":[{"key":"/works/OL1W","title":"Fast result"}]}"#).utf8)
            client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: nil)!, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data); client?.urlProtocolDidFinishLoading(self)
        }
    }
    override func stopLoading() { Self.lock.lock(); Self.cancelled = true; Self.lock.unlock(); work?.cancel() }
    static func reset() { lock.lock(); cancelled = false; lock.unlock() }
    static func didCancel() -> Bool { lock.lock(); defer { lock.unlock() }; return cancelled }
}
final class ProgressiveSearchTests: XCTestCase {
    func testFastSourceAppearsBeforeSlowSourceAndCancellationStopsRequests() async {
        StreamStub.reset()
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [StreamStub.self]
        let service = CatalogService(session: URLSession(configuration: config))
        let received = expectation(description: "Fast source streamed")
        let consumer = Task {
            for await update in await service.updates("test") {
                if update.source == .openLibrary { XCTAssertEqual(update.books.first?.title, "Fast result"); received.fulfill() }
            }
        }
        await fulfillment(of: [received], timeout: 2)
        consumer.cancel(); _ = await consumer.result
        try? await Task.sleep(for: .milliseconds(100))
        XCTAssertTrue(StreamStub.didCancel())
    }
    func testCancelledTypeAheadDoesNotReserveFutureRateLimitSlots() async throws {
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [StreamStub.self]
        let service = CatalogService(session: URLSession(configuration: config))
        _ = try await service.get(URL(string: "https://openlibrary.org/test?query=initial")!, as: OpenLibraryPage.self)
        let waiting = (1...5).map { index in Task { try await service.get(URL(string: "https://openlibrary.org/test?query=\(index)")!, as: OpenLibraryPage.self) } }
        try await Task.sleep(for: .milliseconds(50))
        waiting.forEach { $0.cancel() }
        for task in waiting { _ = await task.result }
        let start = Date()
        _ = try await service.get(URL(string: "https://openlibrary.org/test?query=latest")!, as: OpenLibraryPage.self)
        XCTAssertLessThan(Date().timeIntervalSince(start), 2.5, "Cancelled requests must not queue six seconds of unused throttle slots")
    }

}

final class TransferIntegrityTests: XCTestCase {
    func testPartialIdentityTransferAndEmptyFilesAreRejected() {
        XCTAssertThrowsError(try TransferIntegrity.check(bytes: 50, declaredLength: 100, contentEncoding: nil))
        XCTAssertThrowsError(try TransferIntegrity.check(bytes: 0, declaredLength: -1, contentEncoding: nil))
    }
    func testCompleteAndDecodedTransfersUseTheCorrectLengthSemantics() {
        XCTAssertNoThrow(try TransferIntegrity.check(bytes: 100, declaredLength: 100, contentEncoding: nil))
        XCTAssertNoThrow(try TransferIntegrity.check(bytes: 200, declaredLength: 100, contentEncoding: "gzip"))
        XCTAssertNoThrow(try TransferIntegrity.check(bytes: 100, declaredLength: -1, contentEncoding: nil))
    }
}
