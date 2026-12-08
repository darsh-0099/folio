import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

struct GutenbergOPDSPage: Sendable {
    var books: [Book]
    var hasNext: Bool
}
/// Official structured OPDS only. No HTML scraping, external XML entities or
/// unverified download URLs. A catalog listing alone never grants download rights.
enum GutenbergOPDS {
    static func searchURL(_ query: String, page: Int, sort: CatalogSort = .popular) -> URL {
        var c = URLComponents(string: "https://www.gutenberg.org/ebooks/search.opds/")!
        var items: [URLQueryItem] = []
        if !query.isEmpty { items.append(.init(name: "query", value: query)) }
        if sort == .title { items.append(.init(name: "sort_order", value: "title")) }
        else if query.isEmpty || sort == .popular { items.append(.init(name: "sort_order", value: "downloads")) }
        if page > 1 { items.append(.init(name: "start_index", value: String((page - 1) * 25 + 1))) }
        c.queryItems = items.isEmpty ? nil : items
        return c.url!
    }
    static func detailURL(id: Int) -> URL { URL(string: "https://www.gutenberg.org/ebooks/\(id).opds")! }
    static func parse(_ data: Data) throws -> GutenbergOPDSPage {
        guard data.count <= 4_000_000, let text = String(data: data, encoding: .utf8), !text.localizedCaseInsensitiveContains("<!DOCTYPE") else { throw FolioError.message("The catalog returned an unsupported XML document.") }
        let delegate = Parser(); let parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = true; parser.shouldResolveExternalEntities = false; parser.delegate = delegate
        guard parser.parse(), parser.parserError == nil, delegate.complete, delegate.hasFeed, delegate.names.isEmpty else { throw FolioError.message("The catalog response could not be read. Please retry.") }
        return GutenbergOPDSPage(books: delegate.books(), hasNext: delegate.hasNext)
    }
    private final class Parser: NSObject, XMLParserDelegate {
        struct Link { var type: String; var rel: String; var url: URL; var bytes: Int64? }
        struct Entry {
            var id = "", title = "", content = "", rights = "", languages: [String] = [], authors: [String] = [], subjects: [String] = [], links: [Link] = []
        }
        var entries: [Entry] = [], current: Entry?
        var names: [String] = [], buffers: [String] = []
        var hasNext = false, hasFeed = false, complete = false
        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
            if names.isEmpty && name == "feed" && namespaceURI == "http://www.w3.org/2005/Atom" { hasFeed = true }
            names.append(name); buffers.append("")
            if names.count > 80 { parser.abortParsing(); return }
            if name == "entry", namespaceURI == "http://www.w3.org/2005/Atom" { current = Entry() }
            if name == "category", current != nil, let term = attributes["term"], attributes["scheme"]?.contains("LCSH") == true { current?.subjects.append(term) }
            if name == "link", let href = attributes["href"], let url = safeURL(href) {
                if current == nil, attributes["rel"] == "next" { hasNext = true }
                if current != nil { current?.links.append(Link(type: attributes["type"] ?? "", rel: attributes["rel"] ?? "", url: url, bytes: attributes["length"].flatMap(Int64.init))) }
            }
        }
        func parser(_ parser: XMLParser, foundCharacters string: String) { if !buffers.isEmpty { buffers[buffers.count - 1] += string } }
        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            let text = (buffers.popLast() ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            _ = names.popLast()
            if !buffers.isEmpty { buffers[buffers.count - 1] += text + " " }
            guard current != nil else { return }
            if name == "entry" { entries.append(current!); current = nil; return }
            if names.last == "entry" {
                switch name {
                case "id": current?.id = text
                case "title": current?.title = text
                case "content", "summary": if current?.content.isEmpty == true { current?.content = text }
                case "rights": current?.rights = text
                case "language": current?.languages.append(text)
                default: break
                }
            }
            if name == "name", names.last == "author" { current?.authors.append(text) }
        }
        func parserDidEndDocument(_ parser: XMLParser) { complete = true }
        private func safeURL(_ href: String) -> URL? {
            guard let url = URL(string: href, relativeTo: URL(string: "https://www.gutenberg.org")!)?.absoluteURL.https,
                  url.scheme == "https", ["www.gutenberg.org", "gutenberg.org"].contains(url.host?.lowercased() ?? ""), url.user == nil, url.password == nil, url.port == nil else { return nil }
            return url
        }
        private func identifier(_ entry: Entry) -> Int? {
            let urn = entry.id.components(separatedBy: ":")
            if urn.count == 4, urn[0] == "urn", urn[1] == "gutenberg", Int(urn[3]) != nil, let id = Int(urn[2]), id > 0 { return id }
            guard let url = safeURL(entry.id), url.path.hasPrefix("/ebooks/"), let id = Int(url.lastPathComponent.components(separatedBy: ".")[0]), id > 0 else { return nil }
            return id
        }
        func books() -> [Book] {
            var order: [Int] = [], groups: [Int: [Entry]] = [:]
            for entry in entries { guard let id = identifier(entry) else { continue }; if groups[id] == nil { order.append(id) }; groups[id, default: []].append(entry) }
            return order.compactMap { id in
                guard let group = groups[id], let first = group.first, !first.title.isEmpty else { return nil }
                let permitted = group.filter { $0.rights.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".")) == "public domain in the usa" }
                let candidates = permitted.flatMap(\.links).filter { $0.type == "application/epub+zip" && ($0.url.path.hasPrefix("/ebooks/\(id).") || $0.url.path.hasPrefix("/cache/epub/\(id)/")) && ["http://opds-spec.org/acquisition", "http://opds-spec.org/acquisition/open-access"].contains($0.rel) }
                func rank(_ link: Link) -> Int { link.url.path.contains("epub3.images") ? 3 : link.url.path.contains("epub.images") ? 2 : 1 }
                let preferred = candidates.sorted { rank($0) > rank($1) }.first
                var selected = preferred.map { [$0] } ?? []
                if let compact = candidates.first(where: { $0.url.path.hasSuffix(".epub.noimages") }), !selected.contains(where: { $0.url == compact.url }) { selected.append(compact) }
                let files = selected.map { BookFile(url: $0.url, format: "epub", rights: "Project Gutenberg: public domain in the USA; check local law.", expectedBytes: $0.bytes.flatMap { $0 > 0 ? $0 : nil }, catalogSizeIsAdvisory: true) }
                let authors = group.flatMap(\.authors)
                var seenAuthors = Set<String>()
                let names = authors.isEmpty && first.rights.isEmpty && !first.content.isEmpty ? [first.content] : authors.filter { seenAuthors.insert($0).inserted }
                return Book(id: "gutenberg:\(id)", title: first.title, authors: names,
                            summary: files.isEmpty ? "Open this edition to check its formats and rights." : "An edition from Project Gutenberg’s official catalog. Public-domain status varies by country; see the source record.",
                            languages: Array(Set(group.flatMap(\.languages))).sorted(), subjects: Array(Set(group.flatMap(\.subjects))).sorted(),
                            cover: group.flatMap(\.links).first { $0.rel == "http://opds-spec.org/image" }?.url,
                            source: URL(string: "https://www.gutenberg.org/ebooks/\(id)")!, origin: "Project Gutenberg",
                            files: files, availability: files.isEmpty ? "Check free edition" : "Public domain in the USA")
            }
        }
    }
}
