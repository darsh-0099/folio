import Foundation
#if canImport(SQLite3)
import SQLite3
#else
import CSQLite
#endif

/// Read-only, bundled metadata. Rights and download URLs are resolved by the
/// official edition API before an indexed candidate enters the readable shelf.
final class GutenbergIndex: @unchecked Sendable {
    struct Snapshot: Sendable { var count: Int; var generated: String }
    struct Page: Sendable { var books: [Book]; var hasNext: Bool }
    static let bundled = Bundle.main.url(forResource: "Gutenberg", withExtension: "sqlite").flatMap { try? GutenbergIndex(url: $0) }
    let snapshot: Snapshot
    private let database: OpaquePointer
    private let lock = NSLock()
    init(url: URL) throws {
        var handle: OpaquePointer?
        guard sqlite3_open_v2(url.path, &handle, SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK, let handle else {
            if let handle { sqlite3_close(handle) }
            throw FolioError.message("The bundled book catalog could not be opened.")
        }
        database = handle
        do {
            let version = try Self.scalar(handle, sql: "PRAGMA user_version")
            guard version == "1" else { throw FolioError.message("The bundled book catalog uses an unsupported version.") }
            let count = Int(try Self.scalar(handle, sql: "SELECT value FROM metadata WHERE key = 'count'")) ?? 0
            let generated = try Self.scalar(handle, sql: "SELECT value FROM metadata WHERE key = 'generated'")
            guard count > 0 else { throw FolioError.message("The bundled book catalog is empty.") }
            snapshot = Snapshot(count: count, generated: generated)
        } catch { sqlite3_close(handle); throw error }
    }
    deinit { sqlite3_close(database) }
    private static func scalar(_ db: OpaquePointer, sql: String) throws -> String {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw FolioError.message("The bundled book catalog could not be read.")
        }
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW, let value = sqlite3_column_text(statement, 0) else { return "" }
        return String(cString: value)
    }
    func search(_ query: String, field: String, language: String, genre: String, page: Int) throws -> Page {
        lock.lock(); defer { lock.unlock() }
        let tokens = query.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.prefix(20)
        guard !tokens.isEmpty else { return Page(books: [], hasNext: false) }
        let column = ["title", "author", "subject"].contains(field) ? ["title": "title", "author": "authors", "subject": "subjects"][field] : nil
        let terms = tokens.map { "\"\($0)\"*" }.joined(separator: " AND ")
        var expression = column.map { "\($0) : (\(terms))" } ?? "(\(terms))"
        if !genre.isEmpty {
            let aliases = CatalogQuery.genreTerms(genre)
            expression += " AND subjects : (" + aliases.map { "\"\($0.replacingOccurrences(of: "\"", with: ""))\"*" }.joined(separator: " OR ") + ")"
        }
        let sql = """
        SELECT b.id, b.title, b.authors, b.languages, b.subjects FROM search
        JOIN books b ON b.id = search.rowid
        WHERE search MATCH ? AND (? = '' OR instr(';' || replace(b.languages, ' ', '') || ';', ';' || ? || ';') > 0)
        ORDER BY bm25(search, 8.0, 4.0, 1.0), b.id LIMIT 25 OFFSET ?
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw FolioError.message("The local catalog search is unavailable. Please retry using the online catalog.")
        }
        defer { sqlite3_finalize(statement) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for (index, value) in [expression, language, language].enumerated() { sqlite3_bind_text(statement, Int32(index + 1), value, -1, transient) }
        sqlite3_bind_int64(statement, 4, Int64(max(0, page - 1)) * 24)
        var books: [Book] = []
        var status = sqlite3_step(statement)
        while status == SQLITE_ROW {
            func text(_ column: Int32) -> String { sqlite3_column_text(statement, column).map { String(cString: $0) } ?? "" }
            func values(_ column: Int32) -> [String] { text(column).components(separatedBy: ";").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty } }
            let id = sqlite3_column_int64(statement, 0)
            books.append(Book(id: "gutenberg:\(id)", title: text(1), authors: values(2), languages: values(3), subjects: values(4),
                              source: URL(string: "https://www.gutenberg.org/ebooks/\(id)")!, origin: "Project Gutenberg", availability: "Check free edition"))
            status = sqlite3_step(statement)
        }
        guard status == SQLITE_DONE else { throw FolioError.message("The local catalog search could not finish. Please retry.") }
        return Page(books: Array(books.prefix(24)), hasNext: books.count > 24)
    }
}
