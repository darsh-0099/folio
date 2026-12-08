import SwiftUI

struct CatalogRequest: Equatable {
    var query: String
    var field: String
    var language: String
    var genre: String
    var source: CatalogSource?
    var revision: Int
}
@MainActor final class CatalogViewModel: ObservableObject {
    @Published private(set) var books: [Book] = []
    @Published private(set) var loading = false
    @Published private(set) var messages: [CatalogSource: String] = [:]
    @Published private(set) var pending: Set<CatalogSource> = []
    @Published var query = ""
    @Published var filters = CatalogFilters()
    @Published var sort: CatalogSort = .popular
    @Published var revision = 0
    @Published private(set) var hasMore = true
    private var generation = UUID()
    private var cursor = CatalogCursor()
    private var sourceBooks: [CatalogSource: [Book]] = [:]
    private let service: CatalogService
    init(service: CatalogService = .shared) { self.service = service }
    var request: CatalogRequest { CatalogRequest(query: query.trimmingCharacters(in: .whitespacesAndNewlines), field: filters.field, language: filters.language, genre: filters.genre, source: filters.source, revision: revision) }
    var visibleBooks: [Book] { CatalogQuery.select(books, filters: filters, sort: sort) }
    func load(more: Bool = false) async {
        if more && (loading || !hasMore) { return }
        let token = UUID(); generation = token
        let request = request, snapshot = filters
        if !more { cursor = CatalogCursor(); sourceBooks = [:]; books = []; messages = [:] }
        loading = true
        pending = Set(CatalogSource.allCases.filter { snapshot.source == nil || snapshot.source == $0 })
        defer { if token == generation { loading = false; pending = [] } }
        for await update in await service.updates(request.query, field: request.field, language: request.language, cursor: cursor, filters: snapshot, sort: .popular) {
            guard token == generation, !Task.isCancelled else { return }
            pending.remove(update.source)
            messages[update.source] = update.error
            sourceBooks[update.source] = Book.deduplicate((sourceBooks[update.source] ?? []) + update.books)
            cursor.apply(update)
            if snapshot.source == .gutenberg { cursor.openLibrary = nil }
            if snapshot.source == .openLibrary { cursor.gutenberg = nil }
            books = Book.deduplicate((sourceBooks[.gutenberg] ?? []) + (sourceBooks[.openLibrary] ?? []))
            hasMore = cursor.hasMore
        }
    }
    func chooseGenre(_ genre: String) { filters.genre = filters.genre == genre ? "" : genre }
    func retry() { revision += 1 }
    func resetFilters() { filters = CatalogFilters() }
}
