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
        XCTAssertEqual(CatalogQuery.select(books, filters: .init(), sort: .shortest).map(\.id), ["Short", "Long", "Unknown"])
        XCTAssertEqual(CatalogQuery.select(books, filters: .init(), sort: .longest).map(\.id), ["Long", "Short", "Unknown"])
    }
    func testYearLengthGenreAndRatingCombineAndExcludeUnknowns() {
        var f = CatalogFilters(); f.minimumYear = 1800; f.maximumYear = 1899; f.maximumPages = 300; f.minimumRating = 4; f.genre = "Romance"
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
        XCTAssertEqual(CatalogQuery.select(books, filters: .init(), sort: .rating).map(\.id), ["Five", "Four", "Unknown"])
    }
    func testPopularityInterleavesSourceRanksInsteadOfComparingDifferentCounts() {
        var a = book("OL1"); a.readingLogCount = 900
        var b = book("PG1"); b.origin = "Project Gutenberg"; b.downloadCount = 100_000
        var c = book("OL2"); c.readingLogCount = 400
        var d = book("PG2"); d.origin = "Project Gutenberg"; d.downloadCount = 80_000
        let result = CatalogQuery.select([a,b,c,d], filters: .init(), sort: .popular)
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
        XCTAssertEqual(b.files.count, 1); XCTAssertTrue(b.files[0].url.path.contains("epub3.images")); XCTAssertEqual(b.authors, ["Austen, Jane"])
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
