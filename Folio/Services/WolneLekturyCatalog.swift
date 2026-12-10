import Foundation

enum WolneLekturyCatalog {
    static let listURL = URL(string: "https://wolnelektury.pl/api/books/")!
    static let termsURL = URL(string: "https://wolnelektury.pl/info/zasady-wykorzystania/")!
    static func detailURL(_ slug: String) -> URL? {
        guard !slug.isEmpty, slug.range(of: "^[a-z0-9-]+$", options: .regularExpression) != nil else { return nil }
        return listURL.appendingPathComponent(slug, isDirectory: true)
    }
    static func trusted(_ text: String?, prefix: String) -> URL? {
        guard let text, let url = URL(string: text), url.scheme == "https", url.host == "wolnelektury.pl",
              url.user == nil, url.password == nil, url.port == nil, url.query == nil, url.fragment == nil, (url.path + "/").hasPrefix(prefix),
              !url.path.contains("..") else { return nil }
        return url
    }
    static func subjects(_ values: [String]) -> [String] {
        var result = values
        let text = values.joined(separator: " ").lowercased()
        let translations = ["powieść": "Fiction", "opowiadanie": "Fiction", "przygodow": "Adventure", "fantasty": "Fantasy", "kryminal": "Mystery", "miłosn": "Romance", "liryka": "Poetry", "wiersz": "Poetry", "poemat": "Poetry", "historycz": "History", "filozof": "Philosophy"]
        result += translations.filter { text.contains($0.key) }.map(\.value).sorted()
        return Array(Set(result)).sorted()
    }
    struct Entry: Decodable {
        var slug: String
        var title: String
        var author: String
        var genre: String?
        var kind: String?
        var epoch: String?
        var simple_thumb: String?
        var book: Book? {
            guard detailURL(slug) != nil else { return nil }
            return Book(id: "wolne:\(slug)", title: title, authors: author.isEmpty ? [] : [author],
                        subjects: subjects([genre, kind, epoch].compactMap { $0 }), cover: trusted(simple_thumb, prefix: "/media/"),
                        source: URL(string: "https://wolnelektury.pl/katalog/lektura/\(slug)/")!, origin: "Wolne Lektury", availability: "Check free edition")
        }
    }
    struct Edition: Decodable {
        struct Named: Decodable { var name: String }
        struct Fragment: Decodable { var html: String? }
        var title: String
        var url: String
        var language: String?
        var authors: [Named]
        var translators: [Named]?
        var genres: [Named]?
        var kinds: [Named]?
        var epochs: [Named]?
        var fragment_data: Fragment?
        var preview: Bool?
        var epub: String?
        var pdf: String?
        var simple_thumb: String?
        var cover: String?
        func book(slug: String) -> Book? {
            guard detailURL(slug) != nil, !title.isEmpty, let source = trusted(url, prefix: "/katalog/lektura/\(slug)/") else { return nil }
            let rights = "Wolne Lektury provides this edition for free reading. Work, translation and editorial material may have separate rights. Preserve the credits and license inside the book. \(termsURL.absoluteString)"
            var files: [BookFile] = []
            if preview == false {
                for (format, text) in [("epub", epub), ("pdf", pdf)] {
                    if let file = trusted(text, prefix: "/media/book/\(format)/"), file.lastPathComponent == "\(slug).\(format)" {
                        files.append(BookFile(url: file, format: format, rights: rights))
                    }
                }
            }
            let translation = (translators ?? []).map(\.name).joined(separator: ", ")
            var summary = "An edition from Wolne Lektury. Preserve the work, translation and editorial credits supplied inside this book."
            if !translation.isEmpty { summary += " Translation by \(translation)." }
            if let fragment = fragment_data?.html, !fragment.isEmpty { summary += "\n\nExcerpt\n" + OpenStaxBook.plainText(fragment) }
            return Book(id: "wolne:\(slug)", title: title, authors: authors.map(\.name), summary: summary,
                        languages: language.map { [$0] } ?? [], subjects: subjects(((genres ?? []) + (kinds ?? []) + (epochs ?? [])).map(\.name)),
                        cover: trusted(simple_thumb, prefix: "/media/") ?? trusted(cover, prefix: "/media/"), source: source, origin: "Wolne Lektury", files: files,
                        availability: preview == true ? "Preview only" : files.isEmpty ? "No supported free file confirmed" : "Free publisher edition")
        }
    }
    static func matches(_ book: Book, query: String, field: String) -> Bool {
        let text: String
        switch field { case "title": text = book.title; case "author": text = book.author; case "subject": text = book.subjects.joined(separator: " "); default: text = book.title + " " + book.author + " " + book.subjects.joined(separator: " ") }
        func normalized(_ value: String) -> String {
            value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "pl_PL"))
                .replacingOccurrences(of: "ł", with: "l")
        }
        let searchable = normalized(text)
        return query.split(whereSeparator: \.isWhitespace).allSatisfy { searchable.contains(normalized(String($0))) }
    }
}
