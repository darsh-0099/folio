import SwiftUI
import SwiftData

struct BookDetailView: View {
    @ObservedObject private var appearance = LibraryAppearance.shared
    @State var book: Book
    @State private var loading = false
    @State private var error: String?
    @State private var reader: LibraryBook?
    @State private var confirmDelete = false
    @State private var confirmRemove = false
    @State private var findingFree = false
    @State private var freeSearch: FreeEditionResult?
    @State private var freeSearchRevision = 0
    @Environment(\.modelContext) var context
    @Query private var records: [LibraryBook]
    @ObservedObject private var downloads = DownloadManager.shared
    var record: LibraryBook? { records.first { $0.id == book.id } }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                BookCover(book: book, height: 250).frame(width: 170).frame(maxWidth: .infinity).padding(.top, 12).padding(.bottom, 6)
                Text(book.title).font(.system(.title, design: .serif, weight: .semibold)).multilineTextAlignment(.center).frame(maxWidth: .infinity)
                Text(book.author.isEmpty ? "Unknown author" : book.author).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: .infinity)
                Text(book.availability).font(.caption.weight(.semibold)).foregroundStyle(FolioStyle.accent).frame(maxWidth: .infinity)
                if let record, record.isDownloaded {
                    Button { reader = record } label: { Label(record.locator != nil || record.pdfPage > 0 ? "Continue Reading" : "Start reading", systemImage: "book.pages").frame(maxWidth: .infinity).padding(.vertical, 5) }.buttonStyle(.borderedProminent).foregroundStyle(FolioStyle.onAccent).controlSize(.large).accessibilityIdentifier("reader.open")
                    ProgressView(value: record.progress) { Text("\(Int(record.progress * 100))% read") }
                }
                if record?.isDownloading == true {
                    if record?.downloadState == "retrying" { ProgressView("Trying Gutenberg distribution mirror…") }
                    else if record?.downloadState == "validating" { ProgressView("Checking book…") }
                    else if let progress = downloads.progress[book.id], progress >= 0 {
                        ProgressView(value: min(1, progress)) { Text("Downloading \(Int(min(1, progress) * 100))%") }
                    } else { ProgressView("Downloading…") }
                    Button("Cancel download", role: .destructive) { downloads.cancel(book.id) }
                } else if record?.isDownloaded != true {
                    ForEach(book.files) { file in
                        VStack(alignment: .leading) {
                            Button { perform { try downloads.start(file, book: book) } } label: { Label("Download \(file.downloadLabel)", systemImage: "arrow.down.circle").frame(maxWidth: .infinity).padding(.vertical, 7) }.buttonStyle(.borderedProminent).foregroundStyle(FolioStyle.onAccent).accessibilityIdentifier("download.\(file.format)\(file.isCompactEPUB ? ".compact" : "")")
                            Text(file.rights).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                if let message = record?.downloadError { Text(message).foregroundStyle(.red).font(.callout).accessibilityIdentifier("download.error") }
                if let record {
                    if record.isDownloaded { Button("Delete download", role: .destructive) { confirmDelete = true } }
                    Button("Remove from Library", role: .destructive) { confirmRemove = true }
                        .disabled(record.isDownloading)
                } else { Button("Add to Library", systemImage: "plus") { perform { _ = try LibraryRepository.save(book, context: context) } }.buttonStyle(.bordered) }
                freeEditionSection
                if loading { ProgressView("Checking edition metadata…") }
                if let error { Text(error).foregroundStyle(.red); Button("Retry metadata") { Task { await enrich() } } }
                if !book.alternateEditions.isEmpty {
                    Text("Other editions and sources").font(.headline)
                    ForEach(book.alternateEditions) { edition in
                        NavigationLink { BookDetailView(book: edition) } label: {
                            Label("\(edition.origin): \(edition.title)", systemImage: "books.vertical")
                        }
                    }
                }
                LibraryRule()
                Text("About this edition").font(.title2.bold())
                Text(book.summary.isEmpty ? "No description supplied." : book.summary).textSelection(.enabled)
                LabeledContent("Source", value: book.origin)
                if let year = book.catalogYear { LabeledContent(book.origin == "OpenStax" ? "Edition published" : "First published", value: String(year)) }
                if let pages = book.catalogPages { LabeledContent("Length estimate", value: "About \(pages) pages") }
                if let rating = book.catalogRating {
                    LabeledContent("Open Library readers", value: "\(rating.formatted(.number.precision(.fractionLength(1)))) / 5")
                    if let votes = book.catalogRatingCount { Text("\(votes) community ratings").font(.caption).foregroundStyle(FolioStyle.muted) }
                }
                if book.catalogPages != nil { Text("Length is an Open Library edition estimate. EPUB screen counts change with your reading settings.").font(.caption).foregroundStyle(FolioStyle.muted) }
                if !book.languages.isEmpty { LabeledContent("Languages", value: book.languages.joined(separator: ", ")) }
                if !book.subjects.isEmpty { Text(book.subjects.prefix(12).joined(separator: " · ")).font(.callout).foregroundStyle(.secondary) }
                if !book.editions.isEmpty { Text("Open Library editions: \(book.editions.joined(separator: ", "))").font(.caption).foregroundStyle(.secondary) }
                if book.origin == "Imported file" {
                    Text("Imported from Files. If you delete the downloaded file, import the same file again to restore it and retain your reading position.").font(.callout).foregroundStyle(.secondary)
                } else {
                    Link(book.availability.contains("Borrow") ? "Borrow through Open Library" : "View source and rights", destination: book.source)
                }
                if book.origin != "Imported file" && book.files.isEmpty && !loading { Text("No directly downloadable edition with confirmed rights was found. Use the source link for authorized access.").font(.callout).foregroundStyle(.secondary) }
            }.padding(24)
        }.background { PaperBackdrop() }.navigationTitle("Book details").navigationBarTitleDisplayMode(.inline).toolbar(.visible, for: .navigationBar)
            .confirmationDialog("Delete downloaded file?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete file", role: .destructive) { if let record { perform { try LibraryFiles.remove(record); try context.save() } } }
            } message: { Text("Your saved position, bookmarks and notes will remain in your library.") }
            .confirmationDialog("Remove book from Library?", isPresented: $confirmRemove, titleVisibility: .visible) {
                Button("Remove book", role: .destructive) { if let record { perform { try LibraryRepository.remove(record, context: context) } } }
            } message: { Text("The download, bookmarks and notes for this edition will be removed.") }
            .task {
                await enrich()
                if !Task.isCancelled && book.origin != "Imported file" && book.files.isEmpty && record?.isDownloaded != true && freeSearch == nil {
                    freeSearchRevision += 1
                }
            }
            .task(id: freeSearchRevision) {
                guard freeSearchRevision > 0 else { return }
                findingFree = true; freeSearch = nil
                defer { findingFree = false }
                let result = await CatalogService.shared.freeEditions(for: book)
                guard !Task.isCancelled else { return }; freeSearch = result
            }
            .fullScreenCover(item: $reader) { ReaderDestination(record: $0) }
    }
    @ViewBuilder private var freeEditionSection: some View {
    if book.origin != "Imported file" && book.files.isEmpty && record?.isDownloaded != true {
        VStack(alignment: .leading, spacing: 10) {
            Label(book.availability.contains("Borrow") ? "External borrowing only" : "No free download confirmed for this edition", systemImage: "info.circle").font(.headline)
            Text("A catalog record does not always include a downloadable book. Check other legal sources for a matching free edition.").font(.callout).foregroundStyle(FolioStyle.muted)
            Button(freeSearch == nil ? "Find a free edition" : "Check for free editions again", systemImage: "magnifyingglass") { freeSearchRevision += 1 }.buttonStyle(.borderedProminent).foregroundStyle(FolioStyle.onAccent).disabled(findingFree).accessibilityIdentifier("edition.findFree")
            if findingFree { ProgressView("Checking other book sources…") }
            if let result = freeSearch {
                ForEach(result.books) { edition in
                    NavigationLink { BookDetailView(book: edition) } label: { Label("\(edition.origin) · Free \(edition.files.first?.format.uppercased() ?? "ebook")", systemImage: "book") }.accessibilityIdentifier("edition.free.\(edition.id)")
                }
                if result.books.isEmpty && !findingFree { Text("No matching free edition confirmed. You can still use the source link for authorized borrowing or access.").font(.callout).foregroundStyle(FolioStyle.muted) }
                ForEach(Array(result.messages.enumerated()), id: \.offset) { _, message in Text(message).font(.caption).foregroundStyle(FolioStyle.muted) }
            }
        }.padding(16).background(FolioStyle.surface, in: RoundedRectangle(cornerRadius: 14))
    }
    }
    func perform(_ work: () throws -> Void) { do { try work() } catch { self.error = error.localizedDescription } }
    func enrich() async {
        loading = true; error = nil
        defer { loading = false }
        if book.origin == "Imported file" || record?.isDownloaded == true {
            if let saved = record?.book { book = saved }
            return
        }
        do {
            if let saved = record?.book, !saved.summary.isEmpty { book = saved }
            book = try await CatalogService.shared.enrich(book)
            if let record { record.metadata = try JSONEncoder().encode(book); try context.save() }
        } catch { self.error = error.localizedDescription }
    }
}
