import SwiftUI

@MainActor final class CatalogViewModel: ObservableObject {
    @Published var books: [Book] = []
    @Published var loading = false
    @Published var messages: [String] = []
    @Published var query = ""
    @Published var field = "q"
    @Published var language = ""
    @Published private(set) var hasMore = true
    private var generation = UUID()
    private var cursor = CatalogCursor()
    func load(more: Bool = false) async {
        if more && (loading || !hasMore) { return }
        let token = UUID(); generation = token
        if !more { cursor = CatalogCursor(); books = []; messages = []; hasMore = true }
        loading = true
        defer { if token == generation { loading = false } }
        let response = await CatalogService.shared.search(query.trimmingCharacters(in: .whitespacesAndNewlines), field: field, language: language, cursor: cursor)
        guard token == generation, !Task.isCancelled else { return }
        messages = response.messages
        books = Book.deduplicate(books + response.books)
        cursor = response.next; hasMore = cursor.hasMore
    }
}
struct CatalogView: View {
    var discover = false
    @StateObject private var model = CatalogViewModel()
    @Environment(\.dynamicTypeSize) private var typeSize
    let categories = ["Fiction", "Adventure", "History", "Science", "Poetry", "Philosophy"]
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if discover {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("A LITTLE CURIOSITY. A GREAT BOOK.").font(.caption2.weight(.semibold)).tracking(1.8).foregroundStyle(.secondary)
                            Text("Find a world.\nTurn a page.").font(.system(.largeTitle, design: .serif, weight: .medium))
                            Text("Good stories, open to everyone.").foregroundStyle(.secondary)
                        }.padding(.vertical)
                        ScrollView(.horizontal, showsIndicators: false) { HStack {
                            ForEach(categories, id: \.self) { category in
                                Button(category) { model.query = category; model.field = "subject"; Task { await model.load() } }
                                    .font(.subheadline.weight(.medium)).padding(.horizontal, 18).padding(.vertical, 11)
                                    .background(model.query == category ? Color.accentColor : FolioStyle.surface, in: Capsule())
                                    .foregroundStyle(model.query == category ? Color.white : Color.primary).buttonStyle(.plain)
                            }
                        } }
                        Text(model.query.isEmpty ? "Popular public-domain books" : model.query).font(.title2.bold())
                    } else {
                        HStack {
                            Picker("Search by", selection: $model.field) { Text("All").tag("q"); Text("Title").tag("title"); Text("Author").tag("author"); Text("Subject").tag("subject") }
                            Picker("Language", selection: $model.language) { Text("All languages").tag(""); Text("English").tag("en"); Text("French").tag("fr"); Text("German").tag("de"); Text("Spanish").tag("es"); Text("Italian").tag("it"); Text("Portuguese").tag("pt") }
                        }.pickerStyle(.menu)
                    }
                    ForEach(model.messages, id: \.self) { Text($0).font(.callout).foregroundStyle(.secondary) }
                    if !model.messages.isEmpty && !model.loading && !model.books.isEmpty {
                        Button("Retry unavailable catalogs") { Task { await model.load() } }
                            .accessibilityIdentifier("catalog.retry")
                    }
                    if model.books.isEmpty && !model.loading {
                        ContentUnavailableView("No books found", systemImage: "books.vertical", description: Text("Try another search or check your connection."))
                        Button("Retry") { Task { await model.load() } }
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 240 : 128), spacing: 18)], spacing: 24) {
                        ForEach(model.books) { book in NavigationLink(value: book) { BookCard(book: book) }.buttonStyle(.plain).accessibilityIdentifier("book.\(book.id)") }
                    }
                    if model.loading { ProgressView().frame(maxWidth: .infinity) }
                    else if !model.books.isEmpty && model.hasMore { Button("Load more") { Task { await model.load(more: true) } }.frame(maxWidth: .infinity) }
                    if !model.books.isEmpty && !model.hasMore { Text("You’ve reached the end of these results.").font(.caption).foregroundStyle(.secondary) }
                    Text("Open Library · Internet Archive · Project Gutenberg\nPublic-domain status varies by country. Source records contain rights information.").font(.caption).foregroundStyle(.secondary)
                }.padding(20)
            }
            .background(FolioStyle.canvas)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(discover ? "Discover" : "Search")
            .toolbarBackground(FolioStyle.canvas, for: .navigationBar)
            .searchable(text: $model.query, prompt: "Title, author or subject")
            .onSubmit(of: .search) { Task { await model.load() } }
            .onChange(of: model.field) { if !discover { Task { await model.load() } } }
            .onChange(of: model.language) { Task { await model.load() } }
            .navigationDestination(for: Book.self) { BookDetailView(book: $0) }
            .task { if model.books.isEmpty { await model.load() } }
            .refreshable { await model.load() }
        }
    }
}
struct BookCover: View {
    var book: Book
    var height: CGFloat = 205
    var body: some View {
        AsyncImage(url: book.cover) { image in image.resizable().scaledToFit() } placeholder: {
            ZStack {
                LinearGradient(colors: [Color(red: 0.12, green: 0.27, blue: 0.24), Color(red: 0.19, green: 0.38, blue: 0.34)], startPoint: .topLeading, endPoint: .bottomTrailing)
                VStack(spacing: 12) { Image(systemName: "book.closed").font(.largeTitle); Text(book.title).font(.system(.headline, design: .serif)).multilineTextAlignment(.center).lineLimit(4) }.padding().foregroundStyle(.white)
            }
        }.frame(maxWidth: .infinity).frame(height: height).clipShape(RoundedRectangle(cornerRadius: 14)).shadow(color: .black.opacity(0.10), radius: 12, y: 6).accessibilityHidden(true)
    }
}
struct BookCard: View {
    var book: Book
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            BookCover(book: book)
            Text(book.title).font(.system(.headline, design: .serif, weight: .semibold)).lineLimit(2)
            Text(book.author.isEmpty ? "Unknown author" : book.author).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
            Label(book.files.isEmpty ? book.origin : "Ready to download", systemImage: book.files.isEmpty ? "books.vertical" : "arrow.down.circle")
                .font(.caption2.weight(.medium)).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }
}
