import XCTest
@testable import Folio

final class GutenbergIndexTests: XCTestCase {
    func testShippedFullCatalogSearchesOfflineWithVerifiedSchema() throws {
        let index = try XCTUnwrap(GutenbergIndex.bundled)
        XCTAssertGreaterThan(index.snapshot.count, 10_000)
        let page = try index.search("Pride and Prejudice", field: "title", language: "en", genre: "", page: 1)
        XCTAssertTrue(page.books.contains { $0.id == "gutenberg:1342" })
        XCTAssertTrue(page.books.allSatisfy { $0.files.isEmpty }, "CSV metadata alone cannot grant download rights")
        XCTAssertTrue(page.books.allSatisfy { $0.year == nil }, "Gutenberg issue dates cannot become first-publication years")
        XCTAssertTrue(page.books.allSatisfy { $0.languages.contains("en") })
    }
    func testLanguageSubjectAndAuthorFiltersUseTheLocalIndex() throws {
        let index = try XCTUnwrap(GutenbergIndex.bundled)
        let authors = try index.search("Jane Austen", field: "author", language: "en", genre: "Romance", page: 1)
        XCTAssertTrue(authors.books.contains { $0.id == "gutenberg:1342" })
        let wrongLanguage = try index.search("Pride and Prejudice", field: "title", language: "ja", genre: "", page: 1)
        XCTAssertFalse(wrongLanguage.books.contains { $0.id == "gutenberg:1342" })
        XCTAssertTrue(try index.search("\" OR * ' ; --", field: "title", language: "", genre: "", page: 1).books.isEmpty)
    }
    func testIndexPaginationHasNoDuplicateRows() throws {
        let index = try XCTUnwrap(GutenbergIndex.bundled)
        let first = try index.search("history", field: "subject", language: "en", genre: "", page: 1)
        let next = try index.search("history", field: "subject", language: "en", genre: "", page: 2)
        XCTAssertEqual(first.books.count, 24); XCTAssertTrue(first.hasNext)
        XCTAssertEqual(next.books.count, 24)
        XCTAssertTrue(Set(first.books.map(\.id)).isDisjoint(with: Set(next.books.map(\.id))))
    }
    func testMissingAndCorruptIndicesFailCleanly() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        XCTAssertThrowsError(try GutenbergIndex(url: url))
        try Data("Invalid SQLite".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertThrowsError(try GutenbergIndex(url: url))
    }
}
