import SwiftUI

struct CatalogRequest: Equatable {
    var query: String
    var field: String
    var language: String
    var genre: String
    var source: CatalogSource?
    var availability: CatalogAvailability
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
    private var cursor = CatalogCursor(openStax: 1, wolneLektury: 1)
    private var sourceBooks: [CatalogSource: [Book]] = [:]
    private let service: CatalogService
    init(service: CatalogService = .shared) { self.service = service }
    var request: CatalogRequest { CatalogRequest(query: query.trimmingCharacters(in: .whitespacesAndNewlines), field: filters.field, language: filters.language, genre: filters.genre, source: filters.source, availability: filters.availability, revision: revision) }
    var visibleBooks: [Book] { CatalogQuery.select(books, filters: filters, sort: sort) }
    func load(more: Bool = false) async {
        if more && (loading || !hasMore) { return }
        let token = UUID(); generation = token
        let request = request, snapshot = filters
        if !more { cursor = CatalogCursor(openStax: 1, wolneLektury: 1); sourceBooks = [:]; books = []; messages = [:] }
        loading = true
        pending = Set(CatalogSource.allCases.filter { snapshot.source == nil || snapshot.source == $0 })
        defer { if token == generation { loading = false; pending = [] } }
        for await update in await service.updates(request.query, field: request.field, language: request.language, cursor: cursor, filters: snapshot, sort: .popular) {
            guard token == generation, !Task.isCancelled else { return }
            if !update.isPartial { pending.remove(update.source) }
            messages[update.source] = update.error
            sourceBooks[update.source] = Book.deduplicate((sourceBooks[update.source] ?? []) + update.books)
            cursor.apply(update)
            if snapshot.source != nil && snapshot.source != .gutenberg { cursor.gutenberg = nil }
            if snapshot.source != nil && snapshot.source != .openLibrary { cursor.openLibrary = nil }
            if snapshot.source != nil && snapshot.source != .openStax { cursor.openStax = nil }
            if snapshot.source != nil && snapshot.source != .wolneLektury { cursor.wolneLektury = nil }
            let orderedSources: [CatalogSource] = [.gutenberg, .wolneLektury, .openStax, .openLibrary]
            let loadedBooks = orderedSources.flatMap { sourceBooks[$0] ?? [] }
            books = Book.deduplicate(loadedBooks)
            hasMore = cursor.hasMore(for: snapshot.availability)
        }
    }
    func chooseGenre(_ genre: String) { filters.genre = filters.genre == genre ? "" : genre }
    func retry() { revision += 1 }
    func resetFilters() { filters = CatalogFilters() }
}
