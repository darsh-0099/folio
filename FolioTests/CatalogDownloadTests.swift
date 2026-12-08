import XCTest
@testable import Folio

@MainActor final class CatalogDownloadTests: XCTestCase {
    func testAdvisoryCatalogSizeAllowsARealRegeneratedEPUBButStrictSizesStillReject() async throws {
        let fixture = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "Minimal", withExtension: "epub"))
        var descriptor = BookFile(url: fixture, format: "epub", rights: "Original MIT test publication", expectedBytes: 1, catalogSizeIsAdvisory: true)
        try await ReaderEngine.shared.validate(fixture, file: descriptor)
        descriptor.catalogSizeIsAdvisory = nil
        do { try await ReaderEngine.shared.validate(fixture, file: descriptor); XCTFail("Strict size accepted an incomplete file") } catch { XCTAssertTrue(error.localizedDescription.contains("incomplete")) }
    }
    func testAdvisorySizeDoesNotBypassFormatValidationOrChecksums() async throws {
        let source = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".epub")
        defer { try? FileManager.default.removeItem(at: source) }
        try Data("Not an EPUB".utf8).write(to: source)
        let descriptor = BookFile(url: source, format: "epub", rights: "Test", expectedBytes: 1, catalogSizeIsAdvisory: true)
        do { try await ReaderEngine.shared.validate(source, file: descriptor); XCTFail("Invalid format accepted") } catch { XCTAssertFalse(error.localizedDescription.isEmpty) }
        let fixture = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "Minimal", withExtension: "epub"))
        var checked = descriptor; checked.md5 = "00000000000000000000000000000000"
        do { try await ReaderEngine.shared.validate(fixture, file: checked); XCTFail("Bad checksum accepted") } catch { XCTAssertTrue(error.localizedDescription.contains("integrity")) }
    }
}
