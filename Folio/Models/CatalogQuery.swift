import Foundation

enum CatalogSource: String, CaseIterable, Identifiable, Codable, Sendable {
    case gutenberg = "Project Gutenberg", openLibrary = "Open Library", openStax = "OpenStax", wolneLektury = "Wolne Lektury"
    var id: String { rawValue }
}
enum CatalogSort: String, CaseIterable, Identifiable, Codable, Sendable {
    case relevance = "Catalog order", popular = "Popularity", rating = "Highest rated"
    case shortest = "Shortest first", longest = "Longest first", oldest = "Oldest first", newest = "Newest first", title = "Title A–Z"
    var id: String { rawValue }
    var openLibraryValue: String? {
        switch self { case .popular: return "readinglog"; case .rating: return "rating"; case .oldest: return "old"; case .newest: return "new"; case .title: return "title"; default: return nil }
    }
}
enum CatalogAvailability: String, CaseIterable, Identifiable, Codable, Sendable {
    case all = "Broader catalog", downloadable = "Free ebooks to read", borrowable = "External borrowing"
    var id: String { rawValue }
}
struct CatalogFilters: Equatable, Codable, Sendable {
    var genre = ""
    var language = ""
    var field = "q"
    var source: CatalogSource?
    var availability: CatalogAvailability = .downloadable
    static var broadCatalog: Self { var value = Self(); value.availability = .all; return value }
    var minimumYear: Int?
    var maximumYear: Int?
    var minimumPages: Int?
    var maximumPages: Int?
    var minimumRating: Double?
    static let genres = ["Fiction", "Adventure", "Fantasy", "Mystery", "Romance", "Science fiction", "History", "Poetry", "Philosophy", "Science", "Mathematics", "Business", "Psychology"]
    var activeCount: Int {
        [!genre.isEmpty, !language.isEmpty, field != "q", source != nil, availability != .downloadable,
         minimumYear != nil || maximumYear != nil, minimumPages != nil || maximumPages != nil, minimumRating != nil].filter { $0 }.count
    }
    func validated() throws -> Self {
        if let min = minimumYear, !(-4000...2100).contains(min) { throw FolioError.message("Enter a year between −4000 and 2100.") }
        if let max = maximumYear, !(-4000...2100).contains(max) { throw FolioError.message("Enter a year between −4000 and 2100.") }
        if let min = minimumYear, let max = maximumYear, min > max { throw FolioError.message("The starting year must come before the ending year.") }
        if let min = minimumPages, min < 1 { throw FolioError.message("Page counts must be greater than zero.") }
        if let max = maximumPages, max < 1 { throw FolioError.message("Page counts must be greater than zero.") }
        if let min = minimumPages, let max = maximumPages, min > max { throw FolioError.message("The shortest length must not exceed the longest length.") }
        if let rating = minimumRating, !rating.isFinite || !(0...5).contains(rating) { throw FolioError.message("Choose a rating between zero and five.") }
        return self
    }
}
extension Book {
    /// Work-level metadata can come from a grouped Open Library edition. Never
    /// describe these estimates as the selected EPUB's rendered page count.
    var catalogYear: Int? { year ?? alternateEditions.compactMap(\.year).first }
    var catalogPages: Int? { pageCount ?? alternateEditions.compactMap(\.pageCount).first }
    var catalogRating: Double? { rating ?? alternateEditions.compactMap(\.rating).first }
    var catalogRatingCount: Int? { rating != nil ? ratingCount : alternateEditions.first { $0.rating != nil }?.ratingCount }
    var catalogSubjects: [String] { subjects + alternateEditions.flatMap(\.subjects) }
    var catalogLanguages: [String] { languages + alternateEditions.flatMap(\.languages) }
}
enum CatalogQuery {
    static func select(_ books: [Book], filters f: CatalogFilters, sort: CatalogSort) -> [Book] {
        let filtered = books.filter { b in
            if let source = f.source, b.origin != source.rawValue && !b.alternateEditions.contains(where: { $0.origin == source.rawValue }) { return false }
            if !f.genre.isEmpty && !genreMatches(f.genre, subjects: b.catalogSubjects) { return false }
            if !f.language.isEmpty {
                let codes = [f.language, CatalogService.olLanguage(f.language)]
                if !b.catalogLanguages.contains(where: { codes.contains($0) }) { return false }
            }
            if f.availability == .downloadable && !b.hasReadableDownload { return false }
            if f.availability == .borrowable && !([b] + b.alternateEditions).contains(where: { $0.availability.contains("Borrow") }) { return false }
            if let min = f.minimumYear, b.catalogYear.map({ $0 >= min }) != true { return false }
            if let max = f.maximumYear, b.catalogYear.map({ $0 <= max }) != true { return false }
            if let min = f.minimumPages, b.catalogPages.map({ $0 >= min }) != true { return false }
            if let max = f.maximumPages, b.catalogPages.map({ $0 <= max }) != true { return false }
            if let min = f.minimumRating, b.catalogRating.map({ $0 >= min }) != true { return false }
            return true
        }
        if sort == .relevance { return filtered }
        if sort == .popular { return popularityOrder(filtered) }
        return filtered.sorted { a, b in
            switch sort {
            case .oldest: return less(a.catalogYear.map(Double.init), b.catalogYear.map(Double.init), a: a, b: b)
            case .newest: return less(a.catalogYear.map(Double.init), b.catalogYear.map(Double.init), a: a, b: b, descending: true)
            case .shortest: return less(a.catalogPages.map(Double.init), b.catalogPages.map(Double.init), a: a, b: b)
            case .longest: return less(a.catalogPages.map(Double.init), b.catalogPages.map(Double.init), a: a, b: b, descending: true)
            case .rating: return less(a.catalogRating, b.catalogRating, a: a, b: b, descending: true)
            default: return titleLess(a, b)
            }
        }
    }
    static func genreMatches(_ genre: String, subjects: [String]) -> Bool {
        let aliases = genreTerms(genre)
        return subjects.contains { s in aliases.contains { s.localizedCaseInsensitiveContains($0) } }
    }
    static func genreTerms(_ genre: String) -> [String] {
        switch genre { case "Romance": return ["romance", "love stories"]; case "Mystery": return ["mystery", "detective"]; case "Mathematics": return ["math"]; default: return [genre] }
    }
    private static func less(_ aValue: Double?, _ bValue: Double?, a: Book, b: Book, descending: Bool = false) -> Bool {
        switch (aValue, bValue) {
        case (.some(let x), .some(let y)) where x != y: return descending ? x > y : x < y
        case (.some, .none): return true
        case (.none, .some): return false
        default: return titleLess(a, b)
        }
    }
    private static func titleLess(_ a: Book, _ b: Book) -> Bool {
        let order = a.title.localizedStandardCompare(b.title)
        return order == .orderedSame ? a.id < b.id : order == .orderedAscending
    }
    /// Interleave provider ranks; a Gutenberg download is not equated to an OL
    /// reading-log entry. Official OPDS popularity is supplied as feed order.
    private static func popularityOrder(_ books: [Book]) -> [Book] {
        let grouped = Dictionary(grouping: books.enumerated().map { ($0.offset, $0.element) }, by: { $0.1.origin })
        var ranks: [String: Int] = [:]
        for group in grouped.values {
            let ordered = group.sorted { a, b in
                let x = a.1.downloadCount ?? a.1.readingLogCount, y = b.1.downloadCount ?? b.1.readingLogCount
                if let x, let y, x != y { return x > y }
                return a.0 < b.0
            }
            for (rank, item) in ordered.enumerated() { ranks[item.1.id] = rank }
        }
        return books.sorted { a, b in
            let x = ranks[a.id] ?? Int.max, y = ranks[b.id] ?? Int.max
            return x == y ? titleLess(a, b) : x < y
        }
    }
}
