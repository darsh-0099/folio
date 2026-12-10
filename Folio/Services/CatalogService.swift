import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

enum GutenbergRoute: String, Sendable { case official, gutendex }
struct CatalogCursor: Equatable, Sendable {
    var gutenberg: Int? = 1
    var openLibrary: Int? = 1
    var openStax: Int? = nil
    var wolneLektury: Int? = nil
    var gutenbergRoute: GutenbergRoute = .official
    var hasMore: Bool { gutenberg != nil || openLibrary != nil || openStax != nil || wolneLektury != nil }
    func hasMore(for availability: CatalogAvailability) -> Bool { availability == .downloadable ? gutenberg != nil || openStax != nil || wolneLektury != nil : hasMore }
    mutating func apply(_ update: CatalogUpdate) {
        guard !update.isPartial else { return }
        if update.source == .gutenberg { gutenberg = update.next; if let route = update.route { gutenbergRoute = route } }
        else if update.source == .openLibrary { openLibrary = update.next }
        else if update.source == .openStax { openStax = update.next }
        else { wolneLektury = update.next }
    }
}
struct CatalogPage: Sendable { var books: [Book]; var messages: [String]; var next: CatalogCursor }
struct CatalogUpdate: Sendable {
    var source: CatalogSource
    var books: [Book] = []
    var next: Int?
    var error: String?
    var route: GutenbergRoute?
    var isPartial = false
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
    private let index: GutenbergIndex?
    init(session: URLSession? = nil, index: GutenbergIndex? = nil) {
        self.index = index ?? (session == nil ? GutenbergIndex.bundled : nil)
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
        request.setValue("Folio/1.6 (https://github.com/darsh-0099/folio; personal ebook reader)", forHTTPHeaderField: "User-Agent")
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
    func updates(_ query: String, field: String = "q", language: String = "", cursor: CatalogCursor = CatalogCursor(), filters: CatalogFilters = .broadCatalog, sort: CatalogSort = .popular) -> AsyncStream<CatalogUpdate> {
        AsyncStream { continuation in
            let task = Task {
                await withTaskGroup(of: CatalogUpdate.self) { group in
                    if filters.source == nil || filters.source == .gutenberg {
                        group.addTask {
                            if filters.availability == .downloadable {
                                return await self.verifiedGutenbergSearch(query, field: field, language: language, cursor: cursor, filters: filters, sort: sort, continuation: continuation)
                            }
                            return await self.gutenbergSearch(query, field: field, language: language, page: cursor.gutenberg, route: cursor.gutenbergRoute, filters: filters, sort: sort)
                        }
                    }
                    if (filters.source == nil || filters.source == .openStax), cursor.openStax != nil {
                        group.addTask { await self.openStaxSearch(query, field: field, page: cursor.openStax, genre: filters.genre) }
                    }
                    if (filters.source == nil || filters.source == .wolneLektury), cursor.wolneLektury != nil {
                        group.addTask { await self.wolneSearch(query, field: field, language: language, page: cursor.wolneLektury, filters: filters, continuation: continuation) }
                    }
                    if filters.source == nil || filters.source == .openLibrary {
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
    func search(_ query: String, field: String = "q", language: String = "", cursor: CatalogCursor = CatalogCursor(), filters: CatalogFilters = .broadCatalog, sort: CatalogSort = .popular) async -> CatalogPage {
        var received: [CatalogSource: CatalogUpdate] = [:], next = cursor
        for await update in updates(query, field: field, language: language, cursor: cursor, filters: filters, sort: sort) {
            var merged = update; merged.books = Book.deduplicate((received[update.source]?.books ?? []) + update.books)
            received[update.source] = merged; next.apply(update)
        }
        if filters.source != nil && filters.source != .gutenberg { next.gutenberg = nil }
        if filters.source != nil && filters.source != .openLibrary { next.openLibrary = nil }
        if filters.source != nil && filters.source != .openStax { next.openStax = nil }
        if filters.source != nil && filters.source != .wolneLektury { next.wolneLektury = nil }
        let orderedSources: [CatalogSource] = [.gutenberg, .wolneLektury, .openStax, .openLibrary]
        let books = orderedSources.flatMap { received[$0]?.books ?? [] }
        return CatalogPage(books: Book.deduplicate(books), messages: CatalogSource.allCases.compactMap { received[$0]?.error }, next: next)
    }
    private func verifiedGutenbergSearch(_ query: String, field: String, language: String, cursor: CatalogCursor, filters: CatalogFilters, sort: CatalogSort, continuation: AsyncStream<CatalogUpdate>.Continuation) async -> CatalogUpdate {
        let listing = await gutenbergSearch(query, field: field, language: language, page: cursor.gutenberg, route: cursor.gutenbergRoute, filters: filters, sort: sort)
        guard listing.error == nil else { return listing }
        var failures = 0, consecutiveFailures = 0
        for candidate in listing.books {
            if Task.isCancelled { break }
            do {
                let edition = try await enrich(candidate)
                try Task.checkCancellation(); consecutiveFailures = 0
                if edition.hasReadableDownload {
                    continuation.yield(CatalogUpdate(source: .gutenberg, books: [edition], next: cursor.gutenberg, route: listing.route, isPartial: true))
                }
            } catch {
                if Task.isCancelled { break }
                failures += 1; consecutiveFailures += 1
                if consecutiveFailures >= 2 { break }
            }
        }
        return CatalogUpdate(source: .gutenberg, next: failures > 0 ? cursor.gutenberg : listing.next,
            error: failures > 0 ? "Some Gutenberg editions could not be verified. Unconfirmed files stay hidden; retry to check again." : nil, route: listing.route)
    }
    static func openStaxURL(_ query: String, page: Int) -> URL {
        var c = URLComponents(string: "https://openstax.org/apps/cms/api/v2/pages/")!
        c.queryItems = [.init(name: "type", value: "books.Book"), .init(name: "fields", value: "book_state,description,cover_url,publish_date,authors,license_name,license_url,pdf_url,book_subjects"), .init(name: "limit", value: "24"), .init(name: "offset", value: String(max(0, page - 1) * 24))]
        if !query.isEmpty { c.queryItems?.append(.init(name: "search", value: query)) }
        return c.url!
    }
    private func openStaxSearch(_ query: String, field: String, page: Int?, genre: String) async -> CatalogUpdate {
        guard let page else { return CatalogUpdate(source: .openStax) }
        do {
            let response: OpenStaxPage = try await get(Self.openStaxURL(query.isEmpty ? genre : query, page: page))
            var books = response.items.compactMap(\.book)
            if field == "title" || field == "author" {
                let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
                books = books.filter { b in let text = field == "title" ? b.title : b.author; return words.allSatisfy { text.localizedCaseInsensitiveContains($0) } }
            }
            return CatalogUpdate(source: .openStax, books: books, next: page * 24 < response.meta.total_count && !response.items.isEmpty ? page + 1 : nil)
        } catch { return CatalogUpdate(source: .openStax, next: page, error: Task.isCancelled ? nil : "OpenStax: \(friendly(error))") }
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
        if !query.isEmpty, let index, let result = try? index.search(query, field: field, language: language, genre: filters.genre, page: page) {
            return CatalogUpdate(source: .gutenberg, books: result.books, next: result.hasNext ? page + 1 : nil, route: .official)
        }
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
        ["en":"eng", "fr":"fre", "de":"ger", "es":"spa", "it":"ita", "pt":"por", "pl":"pol", "uk":"ukr", "ru":"rus", "lt":"lit"][code] ?? code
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
        } else if book.origin == "Wolne Lektury", let url = WolneLekturyCatalog.detailURL(String(book.id.dropFirst("wolne:".count))), book.id.hasPrefix("wolne:") {
            let edition: WolneLekturyCatalog.Edition = try await get(url)
            guard let resolved = edition.book(slug: String(book.id.dropFirst("wolne:".count))) else { throw FolioError.message("This publisher edition could not be verified.") }
            book = resolved
        } else if book.origin == "Project Gutenberg", let id = Int(book.id.replacingOccurrences(of: "gutenberg:", with: "")) {
            let feed = try GutenbergOPDS.parse(await data(GutenbergOPDS.detailURL(id: id)))
            if let edition = feed.books.first(where: { $0.id == book.id }) {
                book.summary = edition.summary; book.subjects = edition.subjects; book.languages = edition.languages
                book.authors = edition.authors.isEmpty ? book.authors : edition.authors
                book.cover = edition.cover ?? book.cover; book.files = edition.files; book.availability = edition.availability
            } else { throw FolioError.message("Gutenberg did not return this edition. Please retry later.") }
        }
        return book
    }
    func archiveFiles(_ identifier: String) async throws -> [BookFile] {
        guard identifier.range(of: "^[A-Za-z0-9_.-]+$", options: .regularExpression) != nil else { return [] }
        let item: ArchiveItem = try await get(URL(string: "https://archive.org/metadata/\(identifier)")!)
        return item.downloads(identifier: identifier)
    }
}
extension CatalogService {
    /// Resolve alternatives without treating title-only matches as the same work.
    func freeEditions(for original: Book) async -> FreeEditionResult {
        async let gutenberg = matchingGutenberg(original)
        async let openStax = matchingOpenStax(original)
        async let archive = matchingArchive(original)
        async let wolne = matchingWolne(original)
        let (g, s, a, w) = await (gutenberg, openStax, archive, wolne)
        return FreeEditionResult(books: Book.deduplicate(g.books + w.books + s.books + a.books), messages: g.messages + w.messages + s.messages + a.messages)
    }
    private func matchingGutenberg(_ original: Book) async -> FreeEditionResult {
        let listing = await gutenbergSearch(original.title, field: "title", language: "", page: 1, route: .official, filters: .broadCatalog, sort: .popular)
        var result = FreeEditionResult(messages: listing.error.map { [$0] } ?? [])
        for candidate in listing.books.filter({ original.matchesWork($0) }).prefix(5) {
            if Task.isCancelled { break }
            do { let edition = try await enrich(candidate); if edition.hasReadableDownload { result.books.append(edition) } }
            catch { if !Task.isCancelled { result.messages.append("Gutenberg edition check: \(friendly(error))") } }
        }
        return result
    }
    private func matchingOpenStax(_ original: Book) async -> FreeEditionResult {
        let page = await openStaxSearch(original.title, field: "title", page: 1, genre: "")
        return FreeEditionResult(books: page.books.filter { original.matchesWork($0) && $0.hasReadableDownload }, messages: page.error.map { [$0] } ?? [])
    }
    static func archiveEditionSearchURL(for original: Book) -> URL? {
        guard let author = original.authors.first else { return nil }
        let names = author.components(separatedBy: CharacterSet.letters.inverted).filter { !$0.isEmpty }.prefix(8)
        guard !names.isEmpty else { return nil }
        func quoted(_ value: String) -> String { "\"" + value.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\"" }
        let creators = names.map(quoted).joined(separator: " AND ")
        let paths = ["publicdomain/zero/1.0", "publicdomain/mark/1.0", "licenses/by/4.0", "licenses/by-sa/4.0"]
        let licenses = ["https", "http"].flatMap { scheme in paths.map { "licenseurl:" + quoted("\(scheme)://creativecommons.org/\($0)/") } }.joined(separator: " OR ")
        var c = URLComponents(string: "https://archive.org/advancedsearch.php")!
        c.queryItems = [.init(name: "q", value: "title:\(quoted(original.title)) AND creator:(\(creators)) AND mediatype:texts AND (\(licenses))"), .init(name: "output", value: "json"), .init(name: "rows", value: "5")] + ["identifier", "title", "creator"].map { URLQueryItem(name: "fl[]", value: $0) }
        return c.url
    }
    private func matchingArchive(_ original: Book) async -> FreeEditionResult {
        guard let url = Self.archiveEditionSearchURL(for: original) else { return FreeEditionResult() }
        do {
            let page: ArchiveSearchPage = try await get(url)
            var result = FreeEditionResult()
            for var candidate in page.response.docs.compactMap(\.book).filter({ original.matchesWork($0) }) {
                try Task.checkCancellation()
                guard let identifier = candidate.archiveIDs.first else { continue }
                do {
                    candidate.files = try await archiveFiles(identifier)
                    if candidate.hasReadableDownload {
                        candidate.availability = "Free, openly licensed edition"
                        candidate.summary = "An Internet Archive edition with an explicit supported open license. Check the source record and edition details."
                        result.books.append(candidate)
                    }
                } catch { if !Task.isCancelled { result.messages.append("Archive edition check: \(friendly(error))") } }
            }
            return result
        } catch { return FreeEditionResult(messages: Task.isCancelled ? [] : ["Internet Archive: \(friendly(error))"]) }
    }
}
extension CatalogService {
    private func wolneCandidates(_ query: String, field: String, genre: String) async throws -> [Book] {
        let entries: [WolneLekturyCatalog.Entry] = try await get(WolneLekturyCatalog.listURL)
        return entries.compactMap(\.book).filter {
            WolneLekturyCatalog.matches($0, query: query, field: field) && (genre.isEmpty || CatalogQuery.genreMatches(genre, subjects: $0.subjects))
        }
    }
    private func wolneSearch(_ query: String, field: String, language: String, page: Int?, filters: CatalogFilters, continuation: AsyncStream<CatalogUpdate>.Continuation) async -> CatalogUpdate {
        guard let page else { return CatalogUpdate(source: .wolneLektury) }
        do {
            let candidates = try await wolneCandidates(query, field: field, genre: filters.genre)
            let batch = Array(candidates.dropFirst(max(0, page - 1) * 12).prefix(12))
            if filters.availability != .downloadable && language.isEmpty {
                return CatalogUpdate(source: .wolneLektury, books: batch, next: page * 12 < candidates.count ? page + 1 : nil)
            }
            var failures = 0, consecutiveFailures = 0
            for candidate in batch {
                try Task.checkCancellation()
                do {
                    let book = try await enrich(candidate)
                    consecutiveFailures = 0
                    let languageMatches = language.isEmpty || book.languages.map(Self.olLanguage).contains(Self.olLanguage(language))
                    if (filters.availability != .downloadable || book.hasReadableDownload) && languageMatches {
                        continuation.yield(CatalogUpdate(source: .wolneLektury, books: [book], next: page, isPartial: true))
                    }
                } catch {
                    if Task.isCancelled { throw CancellationError() }
                    failures += 1; consecutiveFailures += 1
                    if consecutiveFailures >= 2 { break }
                }
            }
            return CatalogUpdate(source: .wolneLektury, next: failures > 0 ? page : page * 12 < candidates.count ? page + 1 : nil,
                                 error: failures > 0 ? "Some Wolne Lektury editions could not be checked. Retry to check their files." : nil)
        } catch { return CatalogUpdate(source: .wolneLektury, next: page, error: Task.isCancelled ? nil : "Wolne Lektury: \(friendly(error))") }
    }
    private func matchingWolne(_ original: Book) async -> FreeEditionResult {
        do {
            let candidates = try await wolneCandidates(original.title, field: "title", genre: "").filter { original.matchesWork($0) }
            var result = FreeEditionResult()
            for candidate in candidates.prefix(5) {
                try Task.checkCancellation()
                do {
                    let edition = try await enrich(candidate)
                    if original.matchesWork(edition) && edition.hasReadableDownload { result.books.append(edition) }
                } catch { if Task.isCancelled { throw CancellationError() }; result.messages.append("Wolne Lektury edition check: \(friendly(error))") }
            }
            return result
        } catch { return FreeEditionResult(messages: Task.isCancelled ? [] : ["Wolne Lektury: \(friendly(error))"]) }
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
