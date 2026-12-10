import SwiftUI
import SwiftData

struct CatalogView: View {
    var discover = false
    @StateObject private var model = CatalogViewModel()
    @ObservedObject private var appearance = LibraryAppearance.shared
    @Environment(\.dynamicTypeSize) private var typeSize
    @Query private var library: [LibraryBook]
    @State private var filtersPresented = false
    @State private var reader: LibraryBook?
    @FocusState private var queryFocused: Bool
    private var continuing: LibraryBook? { library.filter { $0.isDownloaded && $0.lastRead != nil && !$0.completed }.max { ($0.lastRead ?? .distantPast) < ($1.lastRead ?? .distantPast) } }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    if discover { bookplate }
                    searchBar
                    genreShelf
                    sortingBar
                    if discover && model.query.isEmpty && model.filters.activeCount == 0 {
                        invitation
                        if let continuing { continueCard(continuing) }
                    }
                    if model.filters.availability != .downloadable {
                        Label("Broader catalog · some books require external borrowing or have no free file. Open a title to find a free edition.", systemImage: "info.circle").font(.caption).foregroundStyle(FolioStyle.muted)
                    }
                    sourceStatus
                    results
                    Text("Project Gutenberg · Wolne Lektury · OpenStax\nMetadata and alternatives: Open Library · Internet Archive\nA shared love of books. Check the source record for local rights.")
                        .font(.caption2).foregroundStyle(FolioStyle.muted).lineSpacing(4).frame(maxWidth: .infinity).multilineTextAlignment(.center).padding(.top, 12)
                }.padding(20)
            }.background { PaperBackdrop() }.scrollDismissesKeyboard(.interactively)
                .navigationTitle(discover ? "" : "Search").navigationBarTitleDisplayMode(.inline)
                .toolbar(discover ? .hidden : .visible, for: .navigationBar)
                .toolbarBackground(FolioStyle.canvas, for: .navigationBar)
                .navigationDestination(for: Book.self) { BookDetailView(book: $0) }
                .task(id: model.request) {
                    if !model.query.isEmpty { do { try await Task.sleep(for: .milliseconds(450)) } catch { return } }
                    guard !Task.isCancelled else { return }; await model.load()
                }
                .refreshable { model.retry() }
                .sheet(isPresented: $filtersPresented) { CatalogFiltersView(filters: model.filters) { model.filters = $0 } }
                .fullScreenCover(item: $reader) { ReaderDestination(record: $0) }
        }.tint(FolioStyle.accent)
    }
    private var bookplate: some View {
        VStack(spacing: 8) {
            HStack(spacing: 16) { Image(systemName: "laurel.leading").accessibilityHidden(true); Text("F O L I O").font(.system(.title2, design: .serif, weight: .medium)); Image(systemName: "laurel.trailing").accessibilityHidden(true) }
                .foregroundStyle(FolioStyle.accent)
            Text("A LIBRARY TO CALL YOUR OWN").font(.system(.caption2, design: .serif)).tracking(2).foregroundStyle(FolioStyle.muted)
        }.frame(maxWidth: .infinity).padding(.vertical, 8)
    }
    private var searchBar: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass").foregroundStyle(FolioStyle.muted).accessibilityHidden(true)
            TextField("Books, authors, a little curiosity…", text: $model.query)
                .textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.search)
                .focused($queryFocused).onSubmit { queryFocused = false; model.retry() }.accessibilityLabel("Search books, authors or subjects").accessibilityIdentifier("catalog.query")
            if !model.query.isEmpty { Button { model.query = "" } label: { Image(systemName: "xmark.circle.fill") }.accessibilityLabel("Clear search") }
            Button { queryFocused = false; model.retry() } label: { Image(systemName: "arrow.right.circle.fill").font(.title3).frame(width: 32, height: 44) }.accessibilityLabel("Search now")
        }.padding(.leading, 16).padding(.trailing, 8).background(FolioStyle.surface, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(FolioStyle.rule, lineWidth: 0.7))
    }
    private var genreShelf: some View {
        ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 8) {
            ForEach(CatalogFilters.genres, id: \.self) { genre in
                Button { model.chooseGenre(genre) } label: {
                    Text(genre).font(.subheadline.weight(.medium)).padding(.horizontal, 15).padding(.vertical, 10)
                        .background(model.filters.genre == genre ? FolioStyle.accent : FolioStyle.surface, in: Capsule())
                        .foregroundStyle(model.filters.genre == genre ? FolioStyle.onAccent : FolioStyle.ink)
                        .overlay(Capsule().stroke(FolioStyle.rule.opacity(0.65), lineWidth: 0.5))
                }.buttonStyle(.plain).accessibilityIdentifier("genre.\(genre)").accessibilityAddTraits(model.filters.genre == genre ? .isSelected : [])
            }
        } }
    }
    private var sortingBar: some View {
        HStack {
            Menu { Picker("Sort loaded editions", selection: $model.sort) { ForEach(CatalogSort.allCases) { Text($0.rawValue).tag($0) } } } label: {
                Label(model.sort.rawValue, systemImage: "arrow.up.arrow.down").font(.subheadline)
            }.accessibilityIdentifier("catalog.sort")
            Spacer()
            Button { queryFocused = false; filtersPresented = true } label: {
                Label(model.filters.activeCount == 0 ? "Filters" : "Filters (\(model.filters.activeCount))", systemImage: "slider.horizontal.3")
                    .font(.subheadline.weight(.medium)).padding(.horizontal, 12).padding(.vertical, 10).background(FolioStyle.surface, in: Capsule())
            }.accessibilityIdentifier("catalog.filters")
        }
    }
    private var invitation: some View {
        VStack(alignment: .leading, spacing: 14) {
            LibraryRule()
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(appearance.theme.invitation).font(.system(.largeTitle, design: .serif, weight: .medium)).foregroundStyle(FolioStyle.ink)
                    Text("Timeless stories. Unhurried moments.\nCome in and stay a while.").font(.subheadline).foregroundStyle(FolioStyle.muted).lineSpacing(4)
                }
                Spacer(minLength: 0)
                Image(systemName: appearance.theme.symbol).font(.title2.weight(.ultraLight)).foregroundStyle(FolioStyle.accent).padding(14).overlay(Circle().stroke(FolioStyle.rule, lineWidth: 0.8)).accessibilityHidden(true)
            }.padding(.vertical, 6)
            LibraryRule()
        }
    }
    private func continueCard(_ record: LibraryBook) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Right where you left off").font(.system(.title3, design: .serif, weight: .semibold)).foregroundStyle(FolioStyle.ink)
            Button { reader = record } label: {
                HStack(spacing: 16) {
                    if let book = record.book { BookCover(book: book, height: 88).frame(width: 58) }
                    VStack(alignment: .leading, spacing: 7) {
                        Text(record.book?.title ?? "Your book").font(.system(.headline, design: .serif)).foregroundStyle(FolioStyle.ink).lineLimit(2)
                        Text("\(Int(record.progress * 100))% read · Continue reading").font(.caption).foregroundStyle(FolioStyle.muted)
                        ProgressView(value: record.progress).tint(FolioStyle.accent)
                    }
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(FolioStyle.muted)
                }.padding(16).background(FolioStyle.surface, in: RoundedRectangle(cornerRadius: 16)).overlay(RoundedRectangle(cornerRadius: 16).stroke(FolioStyle.rule, lineWidth: 0.5))
            }.buttonStyle(.plain).accessibilityIdentifier("discover.continue")
        }
    }
    private var sourceStatus: some View {
        VStack(alignment: .leading, spacing: 8) {
            if model.loading { HStack(spacing: 8) { ProgressView().controlSize(.small); Text(model.filters.availability == .downloadable ? "Checking free editions…" : model.books.isEmpty ? "Opening the shelves…" : "More shelves are opening…").font(.caption).foregroundStyle(FolioStyle.muted) } }
            ForEach(CatalogSource.allCases) { source in
                if let message = model.messages[source] {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(message).font(.caption).foregroundStyle(FolioStyle.muted)
                        Button("Retry this search") { model.retry() }.font(.caption.weight(.semibold)).accessibilityIdentifier("catalog.retry")
                    }.padding(12).frame(maxWidth: .infinity, alignment: .leading).background(FolioStyle.surface, in: RoundedRectangle(cornerRadius: 12))
                }
            }
        }
    }
    @ViewBuilder private var results: some View {
        let visible = model.visibleBooks
        VStack(alignment: .leading, spacing: 16) {
            HStack { Text(model.query.isEmpty ? "On the shelves" : "Found between the pages").font(.system(.title2, design: .serif, weight: .semibold)).foregroundStyle(FolioStyle.ink); Spacer() }
            if !model.books.isEmpty { Text(model.filters.availability == .downloadable ? "\(visible.count) confirmed free editions loaded · sorting uses available metadata" : "\(visible.count) of \(model.books.count) loaded editions · detailed sorting uses available metadata").font(.caption2).foregroundStyle(FolioStyle.muted) }
            if visible.isEmpty && !model.loading {
                ContentUnavailableView(model.messages.isEmpty ? "A different shelf, perhaps?" : "Some shelves are resting", systemImage: "books.vertical", description: Text(model.filters.activeCount > 0 ? "Try fewer filters. Books with unknown length, year or rating may be excluded." : model.messages.isEmpty ? "No matching free edition was confirmed. Try a title or author, or select Broader catalog in Filters to check external borrowing and find alternatives." : "Retry shortly. Downloaded books in your library are still available."))
                if model.filters.activeCount > 0 { Button("Clear filters") { model.resetFilters() } }
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 240 : 128), spacing: 20)], spacing: 26) {
                ForEach(visible) { book in NavigationLink(value: book) { BookCard(book: book) }.buttonStyle(.plain).accessibilityIdentifier("book.\(book.id)") }
            }
            if model.hasMore && !model.loading { Button("Explore another shelf", systemImage: "arrow.down") { Task { await model.load(more: true) } }.font(.subheadline.weight(.medium)).frame(maxWidth: .infinity).padding(.vertical, 14).background(FolioStyle.surface, in: Capsule()).accessibilityIdentifier("catalog.more") }
        }
    }
}
struct BookCover: View {
    var book: Book
    var height: CGFloat = 205
    @ObservedObject private var appearance = LibraryAppearance.shared
    private var cloth: Color {
        let colors = [0x713B35, 0x3C5140, 0x405967, 0x66503A, 0x584353]
        let index = book.id.utf8.reduce(0) { ($0 &* 31 &+ Int($1)) % colors.count }
        return Color(uiColor: LibraryTheme.uiColor(colors[index]))
    }
    var body: some View {
        AsyncImage(url: book.cover) { image in image.resizable().scaledToFit() } placeholder: {
            ZStack {
                cloth
                HStack(spacing: 0) { Color.black.opacity(0.14).frame(width: 7); Color.white.opacity(0.07).frame(width: 1); Spacer() }
                RoundedRectangle(cornerRadius: 2).stroke(Color(red: 0.85, green: 0.72, blue: 0.48).opacity(0.65), lineWidth: 0.7).padding(10)
                VStack(spacing: 12) {
                    Image(systemName: "leaf").font(.title3.weight(.ultraLight)).foregroundStyle(Color(red: 0.88, green: 0.78, blue: 0.57))
                    Text(book.title).font(.system(.title3, design: .serif, weight: .medium)).multilineTextAlignment(.center).lineLimit(5)
                    Rectangle().frame(width: 24, height: 0.5).opacity(0.5)
                    Text(book.author).font(.system(.caption2, design: .serif)).multilineTextAlignment(.center).lineLimit(2)
                }.padding(19).foregroundStyle(Color(red: 0.98, green: 0.92, blue: 0.79))
            }
        }.frame(maxWidth: .infinity).frame(height: height).clipShape(RoundedRectangle(cornerRadius: 5)).shadow(color: .black.opacity(0.16), radius: 9, x: 2, y: 5).accessibilityHidden(true)
    }
}
struct BookCard: View {
    var book: Book
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            BookCover(book: book)
            Text(book.title).font(.system(.headline, design: .serif, weight: .semibold)).foregroundStyle(FolioStyle.ink).lineLimit(2)
            Text(book.author.isEmpty ? "Unknown author" : book.author).font(.caption).foregroundStyle(FolioStyle.muted).lineLimit(2)
            HStack(spacing: 8) {
                if let year = book.catalogYear { Text(String(year)) }
                if let pages = book.catalogPages { Text("≈\(pages) pp") }
                if let rating = book.catalogRating { Label(rating.formatted(.number.precision(.fractionLength(1))), systemImage: "star.fill") }
            }.font(.caption2).foregroundStyle(FolioStyle.muted)
            Label(book.hasReadableDownload ? "Free \(book.files.first?.format.uppercased() ?? "ebook")" : book.availability.contains("Borrow") ? "External borrowing" : "Access not confirmed", systemImage: book.hasReadableDownload ? "arrow.down.circle" : "arrow.up.right.square")
                .font(.caption2).foregroundStyle(FolioStyle.accent)
        }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }
}
