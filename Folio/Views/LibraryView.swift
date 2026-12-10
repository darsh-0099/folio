import SwiftUI
import SwiftData
import Charts
import UniformTypeIdentifiers

struct LibraryView: View {
    @ObservedObject private var appearance = LibraryAppearance.shared
    @Query(sort: \LibraryBook.added, order: .reverse) private var records: [LibraryBook]
    @Environment(\.modelContext) private var context
    @State private var query = ""
    @State private var filter: LibraryFilter = .all
    @AppStorage("librarySort") private var sort = LibrarySort.recent.rawValue
    @State private var reader: LibraryBook?
    @State private var removal: LibraryBook?
    @State private var error: String?
    @State private var importPicker = false
    @State private var importing = false
    @State private var imported: LibraryBook?
    var filtered: [LibraryBook] { LibraryQuery.select(records, query: query, filter: filter, sort: LibrarySort(rawValue: sort) ?? .recent) }
    var continuing: LibraryBook? { records.filter { $0.isDownloaded && $0.lastRead != nil && !$0.completed }.max { ($0.lastRead ?? .distantPast) < ($1.lastRead ?? .distantPast) } }
    var body: some View {
        NavigationStack {
            List {
                if importing { ProgressView("Importing and validating book…").accessibilityIdentifier("library.importing") }
                if query.isEmpty, filter == .all, let record = continuing, let book = record.book {
                    Section("Continue reading") {
                        Button { reader = record } label: {
                            HStack(spacing: 16) {
                                BookCover(book: book, height: 100).frame(width: 64)
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(book.title).font(.system(.title3, design: .serif, weight: .semibold))
                                    Text("\(Int(record.progress * 100))% complete").font(.subheadline).foregroundStyle(.secondary)
                                    Label("Continue Reading", systemImage: "play.circle.fill").font(.headline)
                                }
                            }.padding(.vertical, 6)
                        }.buttonStyle(.plain).accessibilityIdentifier("library.continue")
                    }
                }
                Section {
                    Picker("Show books", selection: $filter) {
                        ForEach(LibraryFilter.allCases) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.menu)
                    if filtered.isEmpty {
                        ContentUnavailableView(records.isEmpty ? "Your next chapter awaits" : "No matching books", systemImage: "books.vertical", description: Text(records.isEmpty ? "Save or download books from Discover and Search." : "Try another title, author or filter."))
                    }
                    ForEach(filtered) { record in
                        LibraryBookRow(record: record, open: { reader = record }, remove: { removal = record }, toggleCompletion: {
                            record.completed.toggle()
                            if !record.completed { record.lastRead = Date() }
                            do { try context.save() } catch { self.error = error.localizedDescription }
                        })
                    }
                } header: { Text("\(filtered.count) \(filtered.count == 1 ? "book" : "books")") }
            }.scrollContentBackground(.hidden).background { PaperBackdrop() }.navigationTitle("Library")
                .searchable(text: $query, prompt: "Search your library")
                .toolbar {
                    Button { importPicker = true } label: { Label("Import book", systemImage: "square.and.arrow.down") }
                        .disabled(importing).accessibilityIdentifier("library.import")
                    Menu {
                        Picker("Sort books", selection: $sort) { ForEach(LibrarySort.allCases) { Text($0.rawValue).tag($0.rawValue) } }
                    } label: { Label("Sort books", systemImage: "arrow.up.arrow.down") }
                }
                .fileImporter(isPresented: $importPicker, allowedContentTypes: [.epub, .pdf, .plainText], allowsMultipleSelection: false) { result in
                    switch result {
                    case .success(let urls):
                        guard let url = urls.first else { return }
                        importing = true
                        Task {
                            defer { importing = false }
                            do { imported = try await BookImporter.importBook(at: url, context: context) }
                            catch { self.error = error.localizedDescription }
                        }
                    case .failure(let error): self.error = error.localizedDescription
                    }
                }
                .sheet(item: $imported) { record in
                    NavigationStack {
                        if let book = record.book { BookDetailView(book: book).toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { imported = nil } } } }
                        else { ContentUnavailableView("Imported book unavailable", systemImage: "book.closed") }
                    }
                }
                .fullScreenCover(item: $reader) { ReaderDestination(record: $0) }
                .confirmationDialog("Remove this book from your library?", isPresented: Binding(get: { removal != nil }, set: { if !$0 { removal = nil } }), titleVisibility: .visible) {
                    Button("Remove book", role: .destructive) {
                        guard let record = removal else { return }
                        do { try LibraryRepository.remove(record, context: context) } catch { self.error = error.localizedDescription }
                        removal = nil
                    }
                } message: { Text("This removes the download, bookmarks and notes for this edition.") }
                .alert("Library error", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("OK") { error = nil } } message: { Text(error ?? "") }
        }
    }
}
private struct LibraryBookRow: View {
    var record: LibraryBook
    var open: () -> Void
    var remove: () -> Void
    var toggleCompletion: () -> Void
    var body: some View {
        if let book = record.book {
            NavigationLink { BookDetailView(book: book) } label: {
                HStack(spacing: 16) {
                    BookCover(book: book, height: 100).frame(width: 64)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(book.title).font(.headline)
                        Text(book.author).font(.subheadline).foregroundStyle(.secondary)
                        Label(record.completed ? "Finished" : (record.isDownloaded ? "Available offline" : record.downloadState.capitalized), systemImage: record.completed ? "checkmark.seal.fill" : (record.isDownloaded ? "checkmark.circle.fill" : "cloud")).font(.caption).foregroundStyle(.secondary)
                        ProgressView(value: record.progress).accessibilityLabel("Reading progress").accessibilityValue("\(Int(record.progress * 100)) percent")
                    }
                }.padding(.vertical, 4)
            }.accessibilityIdentifier("library.\(book.id)")
                .swipeActions(edge: .leading) { if record.isDownloaded { Button("Read", systemImage: "book", action: open).tint(FolioStyle.accent) } }
                .swipeActions { Button("Remove", role: .destructive, action: remove) }
                .contextMenu {
                    if record.isDownloaded { Button("Read", systemImage: "book", action: open) }
                    Button(record.completed ? "Mark as reading" : "Mark as finished", systemImage: "checkmark.seal", action: toggleCompletion)
                    Button("Remove from Library", role: .destructive, action: remove)
                }
        }
    }
}
struct ActivityView: View {
    @ObservedObject private var appearance = LibraryAppearance.shared
    @Query(sort: \ReadingDay.day) var days: [ReadingDay]
    @Query var books: [LibraryBook]
    @AppStorage("dailyGoal") var goal = 20
    var todaySeconds: Double { days.first { Calendar.current.isDateInToday($0.day) }?.seconds ?? 0 }
    var streak: (current: Int, longest: Int) { Streaks.calculate(days: days.filter { $0.seconds >= 60 }.map(\.day)) }
    private var week: [(day: Date, minutes: Double)] {
        let calendar = Calendar.current, today = Calendar.current.startOfDay(for: Date())
        return (-6...0).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { return nil }
            let seconds = days.filter { calendar.isDate($0.day, inSameDayAs: day) }.reduce(0) { $0 + $1.seconds }
            return (day, seconds / 60)
        }
    }
    var body: some View {
        NavigationStack {
            List {
                Section("Today") {
                    Text("Make room for a good book.").font(.system(.title2, design: .serif, weight: .medium))
                    LabeledContent("Reading time", value: "\(Int(todaySeconds / 60)) minutes")
                    ProgressView(value: min(todaySeconds / (Double(goal) * 60), 1)) { Text("Daily goal: \(goal) minutes") }
                    Stepper("Goal: \(goal) minutes", value: $goal, in: 5...180, step: 5)
                }
                Section("This week") {
                    Chart {
                        ForEach(week, id: \.day) { point in
                            BarMark(x: .value("Day", point.day, unit: .day), y: .value("Minutes", point.minutes))
                                .foregroundStyle(FolioStyle.accent)
                                .accessibilityLabel(point.day.formatted(.dateTime.weekday(.wide)))
                                .accessibilityValue("\(Int(point.minutes)) minutes")
                        }
                        RuleMark(y: .value("Daily goal", Double(goal))).foregroundStyle(.secondary)
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4]))
                    }.frame(height: 170)
                        .chartXAxis { AxisMarks(values: .stride(by: .day)) { _ in AxisValueLabel(format: .dateTime.weekday(.narrow)) } }
                    Text("Minutes read · dashed line shows your daily goal").font(.caption).foregroundStyle(.secondary)
                }
                Section("Your reading life") {
                    LabeledContent("Current streak", value: "\(streak.current) days")
                    LabeledContent("Longest streak", value: "\(streak.longest) days")
                    LabeledContent("Books completed", value: "\(books.filter(\.completed).count)")
                    LabeledContent("Currently reading", value: "\(books.filter { $0.lastRead != nil && !$0.completed }.count)")
                    LabeledContent("Total reading time", value: "\(Int(days.reduce(0) { $0 + $1.seconds } / 60)) minutes")
                }
                Section("Recent days") {
                    ForEach(days.suffix(14).reversed()) { day in LabeledContent(day.day.formatted(date: .abbreviated, time: .omitted), value: "\(Int(day.seconds / 60)) min") }
                    if days.isEmpty { Text("Start reading to see your activity here.").foregroundStyle(.secondary) }
                }
                Section { Text("A streak day requires at least one minute of reading. Time is counted while the reader is visible and the app is active; an unattended reader pauses after two minutes without navigation.").font(.caption).foregroundStyle(.secondary) }
            }.scrollContentBackground(.hidden).background { PaperBackdrop() }.navigationTitle("Activity")
        }
    }
}
struct SettingsView: View {
    @ObservedObject private var libraryAppearance = LibraryAppearance.shared
    @AppStorage("appAppearance") var appearance = "system"
    @Query var books: [LibraryBook]
    @Environment(\.modelContext) var context
    @State var usage: Int64 = 0
    @State var error: String?
    @State var confirmDelete = false
    var body: some View {
        NavigationStack {
            Form {
                Section("Your reading room") {
                    Picker("Library atmosphere", selection: $libraryAppearance.theme) {
                        ForEach(LibraryTheme.allCases) { theme in Text(theme.name).tag(theme) }
                    }.pickerStyle(.menu).accessibilityIdentifier("settings.libraryTheme")
                    Text(libraryAppearance.theme.subtitle).font(.caption).foregroundStyle(FolioStyle.muted)
                }
                Section("Appearance") {
                    Picker("App theme", selection: $appearance) { Text("System").tag("system"); Text("Light").tag("light"); Text("Dark").tag("dark") }
                    NavigationLink("Reader preferences") { ReaderAppearance().navigationTitle("Reader preferences") }
                }
                Section("Storage") {
                    LabeledContent("Books on device", value: ByteCountFormatter.string(fromByteCount: usage, countStyle: .file))
                    Button("Delete all downloads", role: .destructive) { confirmDelete = true }
                    Text("Saved library entries, bookmarks and reading positions are retained.").font(.caption)
                }
                Section("AI assistance") {
                    Text("No AI provider is configured.")
                    Text("Folio does not send your book text to an AI service. System Look Up and Translate are available in the EPUB selection menu. Reading never requires an API key.").font(.callout).foregroundStyle(.secondary)
                }
                Section("Sources and privacy") {
                    if let snapshot = GutenbergIndex.bundled?.snapshot {
                        LabeledContent("Gutenberg search index", value: "\(snapshot.count.formatted()) text editions")
                        Text("Catalog snapshot \(snapshot.generated.prefix(10)). Search metadata is stored on your phone. Free formats are checked online before download. App updates refresh this snapshot.").font(.caption).foregroundStyle(.secondary)
                    }
                    Link("Wolne Lektury and edition rights", destination: WolneLekturyCatalog.termsURL)
                    Link("Project Gutenberg", destination: URL(string: "https://www.gutenberg.org/policy/terms_of_use.html")!)
                    Link("Open Library", destination: URL(string: "https://openlibrary.org/developers/api")!)
                    Link("Internet Archive", destination: URL(string: "https://archive.org/about/terms.php")!)
                    Text("Gutenberg text searches use the local index when available. Online discovery and edition checks contact the selected sources, including Gutenberg, Gutendex, Open Library, OpenStax, Wolne Lektury and Archive. Covers and downloads contact their providers. Your library and reading activity stay on this device. No analytics or account required.").font(.caption)
                }
                if let error { Section { Text(error).foregroundStyle(.red) } }
                Section { LabeledContent("Folio", value: "\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.2") · iOS 17+") }
            }.scrollContentBackground(.hidden).background { PaperBackdrop() }.navigationTitle("Settings").onAppear { usage = LibraryFiles.usage() }
                .confirmationDialog("Delete every downloaded book?", isPresented: $confirmDelete, titleVisibility: .visible) {
                    Button("Delete downloads", role: .destructive) {
                        do { for book in books { DownloadManager.shared.cancel(book.id); try LibraryFiles.remove(book) }; try context.save(); usage = LibraryFiles.usage() }
                        catch { self.error = error.localizedDescription }
                    }
                }
        }
    }
}
