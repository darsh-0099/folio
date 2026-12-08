import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

enum GutenbergRoute: String, Sendable { case official, gutendex }
struct CatalogCursor: Equatable, Sendable {
    var gutenberg: Int? = 1
    var openLibrary: Int? = 1
    var gutenbergRoute: GutenbergRoute = .official
    var hasMore: Bool { gutenberg != nil || openLibrary != nil }
    mutating func apply(_ update: CatalogUpdate) {
        if update.source == .gutenberg { gutenberg = update.next; if let route = update.route { gutenbergRoute = route } }
        else { openLibrary = update.next }
    }
}
struct CatalogPage: Sendable { var books: [Book]; var messages: [String]; var next: CatalogCursor }
struct CatalogUpdate: Sendable {
    var source: CatalogSource
    var books: [Book] = []
    var next: Int?
    var error: String?
    var route: GutenbergRoute?
}
struct CatalogHTTPError: LocalizedError {
    var status: Int
    var errorDescription: String? { status == 429 ? "This catalog is busy. Please wait before retrying." : "This catalog returned HTTP \(status). Please retry later." }
}

actor CatalogService {
    static let shared = CatalogService()
    private var lastRequest: [String: Date] = [:]
    private var cache: [URL: (Date, Data)] = [:]
    private let session: URLSession
    init(session: URLSession? = nil) {
        if let session { self.session = session }
        else {
            let config = URLSessionConfiguration.default
            config.timeoutIntervalForRequest = 8
            config.timeoutIntervalForResource = 12
            config.urlCache = URLCache(memoryCapacity: 16_000_000, diskCapacity: 40_000_000, diskPath: nil)
            self.session = URLSession(configuration: config)
        }
    }
    private func data(_ url: URL) async throws -> Data {
        guard url.scheme == "https" else { throw FolioError.message("An insecure catalog URL was rejected.") }
        if let (date, data) = cache[url], Date().timeIntervalSince(date) < 900 {
            return data
        }
        let host = url.host ?? ""
        // Only dispatched requests consume a slot. A cancelled type-ahead
        // request must not leave a future reservation that delays the next query.
        while true {
            try Task.checkCancellation()
            let delay = (lastRequest[host] ?? .distantPast).addingTimeInterval(1.1).timeIntervalSinceNow
            if delay > 0 { try await Task.sleep(for: .seconds(delay)); continue }
            lastRequest[host] = Date(); break
        }
        var request = URLRequest(url: url)
        request.setValue("Folio/1.4 (https://github.com/darsh-0099/folio; personal ebook reader)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        try Task.checkCancellation()
        guard let response = response as? HTTPURLResponse else { throw FolioError.message("This catalog returned an unreadable response.") }
        guard (200...299).contains(response.statusCode) else { throw CatalogHTTPError(status: response.statusCode) }
        cache = cache.filter { Date().timeIntervalSince($0.value.0) < 900 }
        if cache.count >= 128, let oldest = cache.min(by: { $0.value.0 < $1.value.0 })?.key { cache[oldest] = nil }
        cache[url] = (Date(), data)
        return data
    }
    func get<T: Decodable>(_ url: URL, as: T.Type = T.self) async throws -> T { try JSONDecoder().decode(T.self, from: await data(url)) }
    /// Each source yields independently: an unavailable Gutenberg never holds
    /// Open Library results hostage. Stream termination cancels outstanding work.
    func updates(_ query: String, field: String = "q", language: String = "", cursor: CatalogCursor = CatalogCursor(), filters: CatalogFilters = CatalogFilters(), sort: CatalogSort = .popular) -> AsyncStream<CatalogUpdate> {
        AsyncStream { continuation in
            let task = Task {
                await withTaskGroup(of: CatalogUpdate.self) { group in
                    if filters.source != .openLibrary {
                        group.addTask { await self.gutenbergSearch(query, field: field, language: language, page: cursor.gutenberg, route: cursor.gutenbergRoute, filters: filters, sort: sort) }
                    }
                    if filters.source != .gutenberg {
                        group.addTask { await self.openLibrarySearch(query, field: field, language: language, page: cursor.openLibrary, filters: filters, sort: sort) }
                    }
                    for await update in group {
                        if Task.isCancelled { group.cancelAll(); break }
                        continuation.yield(update)
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
    func search(_ query: String, field: String = "q", language: String = "", cursor: CatalogCursor = CatalogCursor(), filters: CatalogFilters = CatalogFilters(), sort: CatalogSort = .popular) async -> CatalogPage {
        var received: [CatalogSource: CatalogUpdate] = [:], next = cursor
        for await update in updates(query, field: field, language: language, cursor: cursor, filters: filters, sort: sort) { received[update.source] = update; next.apply(update) }
        if filters.source == .gutenberg { next.openLibrary = nil }
        if filters.source == .openLibrary { next.gutenberg = nil }
        return CatalogPage(books: Book.deduplicate((received[.gutenberg]?.books ?? []) + (received[.openLibrary]?.books ?? [])), messages: CatalogSource.allCases.compactMap { received[$0]?.error }, next: next)
    }
    nonisolated static func gutenbergURL(_ query: String, field: String, language: String, page: Int) -> URL {
        var c = URLComponents(string: "https://gutendex.com/books/")!
        // Gutendex search is case-insensitive. Use one canonical URL and its
        // default first page; enforce the copyright declaration on decoded books.
        c.queryItems = query.isEmpty ? nil : [.init(name: field == "subject" ? "topic" : "search", value: query.lowercased())]
        if page > 1 { c.queryItems = (c.queryItems ?? []) + [.init(name: "page", value: String(page))] }
        if !language.isEmpty { c.queryItems = (c.queryItems ?? []) + [.init(name: "languages", value: language)] }
        return c.url!
    }
    private func gutenbergSearch(_ query: String, field: String, language: String, page: Int?, route: GutenbergRoute, filters: CatalogFilters, sort: CatalogSort) async -> CatalogUpdate {
        guard let page else { return CatalogUpdate(source: .gutenberg) }
        do {
            if route == .gutendex {
                do { return try await gutendexResult(query, field: field, language: language, page: page) }
                catch { if !canFallback(error) { throw error } }
            }
            do {
                let text = query.isEmpty ? filters.genre : query
                let feed = try GutenbergOPDS.parse(await data(GutenbergOPDS.searchURL(text, page: page, sort: sort)))
                var books = feed.books
                if field == "title" || field == "author" {
                    let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
                    books = books.filter { book in let text = field == "title" ? book.title : book.author; return words.allSatisfy { text.localizedCaseInsensitiveContains($0) } }
                }
                return CatalogUpdate(source: .gutenberg, books: books, next: feed.hasNext ? page + 1 : nil, route: .official)
            } catch {
                guard route == .official, canFallback(error) else { throw error }
                return try await gutendexResult(query, field: field, language: language, page: page)
            }
        } catch {
            if Task.isCancelled { return CatalogUpdate(source: .gutenberg) }
            return CatalogUpdate(source: .gutenberg, next: page, error: "Project Gutenberg: \(friendly(error))", route: route)
        }
    }
    private func gutendexResult(_ query: String, field: String, language: String, page: Int) async throws -> CatalogUpdate {
        let response = try await gutenbergPage(query, field: field, language: language, page: page)
        return CatalogUpdate(source: .gutenberg, books: response.results.filter { $0.copyright == false }.map(\.book), next: response.next == nil ? nil : page + 1, route: .gutendex)
    }
    private func canFallback(_ error: Error) -> Bool {
        if error is CancellationError || (error as? URLError)?.code == .cancelled { return false }
        if let error = error as? CatalogHTTPError { return (500...599).contains(error.status) }
        return error is URLError || error is DecodingError
    }
    private func friendly(_ error: Error) -> String {
        if (error as? URLError)?.code == .timedOut { return "This source did not respond in time. Other shelves and your offline library remain available." }
        return error.localizedDescription
    }
    private func gutenbergPage(_ query: String, field: String, language: String, page: Int) async throws -> GutenbergPage {
        do { return try await get(Self.gutenbergURL(query, field: field, language: language, page: page)) }
        catch let error as URLError where error.code == .timedOut {
            let words = query.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
            guard words.count > 1, let first = words.first else { throw error }
            // Some multiword queries stall upstream while the broader endpoint is
            // available. Retry once, then apply EVERY original term to metadata.
            // Rights checks still run on each returned book. No fixed IDs/results.
            var result: GutenbergPage = try await get(Self.gutenbergURL(first, field: field, language: language, page: page))
            result.results = result.results.filter { book in
                let text: String
                switch field {
                case "title": text = book.title
                case "author": text = book.authors.map(\.name).joined(separator: " ")
                case "subject": text = book.subjects.joined(separator: " ")
                default: text = book.title + " " + book.authors.map(\.name).joined(separator: " ")
                }
                return words.allSatisfy { text.localizedCaseInsensitiveContains($0) }
            }
            return result
        }
    }
    private func openLibrarySearch(_ query: String, field: String, language: String, page: Int?, filters: CatalogFilters, sort: CatalogSort) async -> CatalogUpdate {
        guard let page else { return CatalogUpdate(source: .openLibrary) }
        do {
            var c = URLComponents(string: "https://openlibrary.org/search.json")!
            let field = ["q", "title", "author", "subject"].contains(field) ? field : "q"
            c.queryItems = [.init(name: field, value: query.isEmpty ? "public domain" : query),
                            .init(name: "limit", value: "24"), .init(name: "page", value: String(page)),
                            .init(name: "fields", value: "key,title,author_name,first_publish_year,cover_i,language,ia,edition_key,subject,ebook_access,number_of_pages_median,ratings_average,ratings_count,readinglog_count")]
            if !language.isEmpty { c.queryItems?.append(.init(name: "language", value: Self.olLanguage(language))) }
            if !filters.genre.isEmpty, field != "subject" { c.queryItems?.append(.init(name: "subject", value: filters.genre)) }
            if let sort = sort.openLibraryValue { c.queryItems?.append(.init(name: "sort", value: sort)) }
            let response: OpenLibraryPage = try await get(c.url!)
            let more = response.numFound.map { page * 24 < $0 } ?? (response.docs.count == 24)
            return CatalogUpdate(source: .openLibrary, books: response.docs.map(\.book), next: more && !response.docs.isEmpty ? page + 1 : nil)
        } catch { return CatalogUpdate(source: .openLibrary, next: page, error: Task.isCancelled ? nil : "Open Library: \(friendly(error))") }
    }
    static func olLanguage(_ code: String) -> String {
        ["en":"eng", "fr":"fre", "de":"ger", "es":"spa", "it":"ita", "pt":"por"][code] ?? code
    }
    func enrich(_ original: Book) async throws -> Book {
        var book = original
        if book.origin == "Open Library" {
            struct Work: Decodable {
                struct Text: Decodable { var value: String }
                var description: String?
                enum CodingKeys: String, CodingKey { case description }
                init(from decoder: Decoder) throws {
                    let c = try decoder.container(keyedBy: CodingKeys.self)
                    description = (try? c.decode(String.self, forKey: .description)) ?? (try? c.decode(Text.self, forKey: .description).value)
                }
            }
            let work: Work = try await get(book.source.appendingPathExtension("json"))
            book.summary = work.description ?? "No description supplied by Open Library."
            for id in book.archiveIDs {
                let files = (try? await archiveFiles(id)) ?? []
                book.files.append(contentsOf: files)
            }
            book.files = BookFile.deduplicate(book.files)
            if !book.files.isEmpty { book.availability = "Openly licensed edition available" }
        } else if book.origin == "Project Gutenberg", let id = Int(book.id.replacingOccurrences(of: "gutenberg:", with: "")) {
            let feed = try GutenbergOPDS.parse(await data(GutenbergOPDS.detailURL(id: id)))
            if let edition = feed.books.first(where: { $0.id == book.id }) {
                book.summary = edition.summary; book.subjects = edition.subjects; book.languages = edition.languages
                book.authors = edition.authors.isEmpty ? book.authors : edition.authors
                book.cover = edition.cover ?? book.cover; book.files = edition.files; book.availability = edition.availability
            }
        }
        return book
    }
    func archiveFiles(_ identifier: String) async throws -> [BookFile] {
        guard identifier.range(of: "^[A-Za-z0-9_.-]+$", options: .regularExpression) != nil else { return [] }
        let item: ArchiveItem = try await get(URL(string: "https://archive.org/metadata/\(identifier)")!)
        return item.downloads(identifier: identifier)
    }
}
private extension KeyedDecodingContainer {
    func archiveFlag(forKey key: Key) -> Bool? {
        guard contains(key), (try? decodeNil(forKey: key)) != true else { return nil }
        if let value = try? decode(Bool.self, forKey: key) { return value }
        if let value = try? decode(Int.self, forKey: key) { return value != 0 }
        if let value = try? decode(String.self, forKey: key) {
            return !["false", "0"].contains(value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
        }
        return true // Unrecognized access flags are restricted, never guessed public.
    }
}
struct ArchiveItem: Decodable {
    struct Metadata: Decodable {
        var licenseurl: String?; var rights: String?; var access_restricted_item: Bool?
        enum CodingKeys: String, CodingKey { case licenseurl, rights, access_restricted_item }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            licenseurl = try? c.decode(String.self, forKey: .licenseurl)
            rights = try? c.decode(String.self, forKey: .rights)
            access_restricted_item = c.archiveFlag(forKey: .access_restricted_item)
        }
    }
    struct File: Decodable {
        var name: String; var size: String?; var md5: String?; var isPrivate: Bool?
        enum CodingKeys: String, CodingKey { case name, size, md5; case isPrivate = "private" }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            name = try c.decode(String.self, forKey: .name)
            size = (try? c.decode(String.self, forKey: .size)) ?? (try? c.decode(Int64.self, forKey: .size)).map(String.init)
            md5 = try? c.decode(String.self, forKey: .md5)
            isPrivate = c.archiveFlag(forKey: .isPrivate)
        }
    }
    var metadata: Metadata; var files: [File]; var is_dark: Bool?
    enum CodingKeys: String, CodingKey { case metadata, files, is_dark }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        metadata = try c.decode(Metadata.self, forKey: .metadata)
        files = try c.decode([File].self, forKey: .files)
        is_dark = c.archiveFlag(forKey: .is_dark)
    }
    func downloads(identifier: String) -> [BookFile] {
        guard var license = URLComponents(string: (metadata.licenseurl ?? "").trimmingCharacters(in: .whitespacesAndNewlines)),
              ["http", "https"].contains(license.scheme?.lowercased() ?? ""), license.host?.lowercased() == "creativecommons.org",
              license.user == nil, license.password == nil, license.port == nil, license.query == nil, license.fragment == nil else { return [] }
        var path = license.path.lowercased()
        if !path.hasSuffix("/") { path += "/" }
        guard ["/publicdomain/zero/1.0/", "/publicdomain/mark/1.0/", "/licenses/by/4.0/", "/licenses/by-sa/4.0/"].contains(path),
              is_dark != true, metadata.access_restricted_item != true else { return [] }
        license.scheme = "https"; license.host = "creativecommons.org"; license.path = path
        guard let rights = license.url?.absoluteString else { return [] }
        return BookFile.deduplicate(files.compactMap { file in
            guard file.isPrivate != true, !file.name.contains(".."), !file.name.contains("/"), !file.name.contains("\\"),
                  let ext = file.name.split(separator: ".").last.map(String.init)?.lowercased(), ["epub", "pdf", "txt"].contains(ext) else { return nil }
            let bytes = file.size.flatMap(Int64.init)
            if let bytes, bytes <= 0 { return nil }
            let url = URL(string: "https://archive.org/download/\(identifier)/")!.appendingPathComponent(file.name)
            return BookFile(url: url, format: ext, rights: rights, expectedBytes: bytes, md5: file.md5)
        })
    }
}
