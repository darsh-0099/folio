import Foundation

struct OpenStaxPage: Decodable {
    struct Metadata: Decodable { var total_count: Int }
    var meta: Metadata
    var items: [OpenStaxBook]
}
struct OpenStaxBook: Decodable {
    struct Metadata: Decodable { var slug: String; var html_url: String?; var locale: String? }
    struct Author: Decodable { struct Value: Decodable { var name: String }; var value: Value }
    struct Subject: Decodable { var subject_name: String }
    var id: Int
    var meta: Metadata
    var title: String
    var book_state: String
    var description: String?
    var cover_url: String?
    var publish_date: String?
    var authors: [Author]?
    var license_name: String?
    var license_url: String?
    var pdf_url: String?
    var book_subjects: [Subject]?
    var book: Book? {
        guard book_state == "live", !title.isEmpty,
              let pdf = trusted(pdf_url, hosts: ["assets.openstax.org"]), pdf.path.lowercased().hasSuffix(".pdf"),
              let license = trusted(license_url, hosts: ["creativecommons.org"]),
              ["/licenses/by/4.0/", "/licenses/by-sa/4.0/", "/licenses/by-nc/4.0/", "/licenses/by-nc-sa/4.0/", "/licenses/by-nd/4.0/", "/licenses/by-nc-nd/4.0/", "/licenses/by/3.0/", "/publicdomain/zero/1.0/"].contains(license.path.hasSuffix("/") ? license.path : license.path + "/"),
              let source = trusted(meta.html_url, hosts: ["openstax.org"]) else { return nil }
        let cover = trusted(cover_url, hosts: ["assets.openstax.org"])
        // AsyncImage does not render SVG; retain the native cloth cover fallback.
        let artwork = cover?.pathExtension.lowercased() == "svg" ? nil : cover
        return Book(id: "openstax:\(id)", title: title, authors: (authors ?? []).map(\.value.name),
                    summary: Self.plainText(description ?? ""), languages: meta.locale.map { [$0] } ?? [],
                    subjects: (book_subjects ?? []).map(\.subject_name), year: publish_date.flatMap { Int($0.prefix(4)) },
                    cover: artwork, source: source, origin: "OpenStax",
                    files: [BookFile(url: pdf, format: "pdf", rights: "\(license_name ?? "Creative Commons"): \(license.absoluteString). Attribution and license terms apply.")],
                    availability: "Free, openly licensed PDF")
    }
    private func trusted(_ text: String?, hosts: [String]) -> URL? {
        guard let text, var c = URLComponents(string: text), ["https", "http"].contains(c.scheme ?? ""),
              hosts.contains(c.host?.lowercased() ?? ""), c.user == nil, c.password == nil, c.port == nil else { return nil }
        c.scheme = "https"; return c.url
    }
    static func plainText(_ html: String) -> String {
        html.replacingOccurrences(of: "<[^>]*>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "&amp;", with: "&").replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&quot;", with: "\"").replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
extension Book {
    /// A confirmed supported file for THIS edition, not merely a metadata match.
    var hasReadableDownload: Bool {
        files.contains { ["epub", "pdf", "txt"].contains($0.format) && $0.url.scheme == "https" && !$0.rights.isEmpty && ($0.format != "txt" || ($0.expectedBytes ?? 0) <= 10_000_000) }
    }
    func matchesWork(_ other: Book) -> Bool {
        func words(_ text: String, names: Bool = false) -> String {
            let tokens = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
                .components(separatedBy: (names ? CharacterSet.letters : CharacterSet.alphanumerics).inverted)
                .filter { !$0.isEmpty }
            return (names ? tokens.sorted() : tokens).joined(separator: " ")
        }
        guard words(title) == words(other.title), !authors.isEmpty, !other.authors.isEmpty,
              authors.contains(where: { a in other.authors.contains { !words(a, names: true).isEmpty && words(a, names: true) == words($0, names: true) } }) else { return false }
        if !languages.isEmpty, !other.languages.isEmpty {
            let codes = Set(languages.map(CatalogService.olLanguage))
            guard other.languages.map(CatalogService.olLanguage).contains(where: codes.contains) else { return false }
        }
        return true
    }
}
struct FreeEditionResult: Sendable { var books: [Book] = []; var messages: [String] = [] }
struct ArchiveSearchPage: Decodable {
    struct Response: Decodable { var docs: [Entry] }
    struct Entry: Decodable {
        var identifier: String; var title: String; var creator: [String]
        enum CodingKeys: String, CodingKey { case identifier, title, creator }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            identifier = try c.decode(String.self, forKey: .identifier); title = try c.decode(String.self, forKey: .title)
            creator = (try? c.decode([String].self, forKey: .creator)) ?? (try? c.decode(String.self, forKey: .creator)).map { [$0] } ?? []
        }
        var book: Book? {
            guard identifier.range(of: "^[A-Za-z0-9_.-]+$", options: .regularExpression) != nil else { return nil }
            return Book(id: "archive:\(identifier)", title: title, authors: creator, source: URL(string: "https://archive.org/details/\(identifier)")!, origin: "Internet Archive", archiveIDs: [identifier])
        }
    }
    var response: Response
}
