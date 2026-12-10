import SwiftUI

struct CatalogFiltersView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: CatalogFilters
    @State private var minYear: String
    @State private var maxYear: String
    @State private var minPages: String
    @State private var maxPages: String
    let apply: (CatalogFilters) -> Void
    init(filters: CatalogFilters, apply: @escaping (CatalogFilters) -> Void) {
        _draft = State(initialValue: filters); self.apply = apply
        _minYear = State(initialValue: filters.minimumYear.map(String.init) ?? "")
        _maxYear = State(initialValue: filters.maximumYear.map(String.init) ?? "")
        _minPages = State(initialValue: filters.minimumPages.map(String.init) ?? "")
        _maxPages = State(initialValue: filters.maximumPages.map(String.init) ?? "")
    }
    private var parsed: Result<CatalogFilters, Error> {
        Result {
            func number(_ text: String, name: String) throws -> Int? {
                let text = text.trimmingCharacters(in: .whitespaces)
                if text.isEmpty { return nil }
                guard let n = Int(text) else { throw FolioError.message("Enter a whole number for \(name).") }; return n
            }
            var result = draft
            if result.availability == .downloadable && result.source == .openLibrary { result.source = nil }
            result.minimumYear = try number(minYear, name: "starting year"); result.maximumYear = try number(maxYear, name: "ending year")
            result.minimumPages = try number(minPages, name: "minimum pages"); result.maximumPages = try number(maxPages, name: "maximum pages")
            return try result.validated()
        }
    }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Show", selection: $draft.availability) { ForEach(CatalogAvailability.allCases) { Text($0.rawValue).tag($0) } }.accessibilityIdentifier("filters.availability")
                } header: { Text("Books you can read") } footer: { Text("Free ebooks checks supported downloads before showing an edition. The broader catalog also includes external loans and records without a confirmed free file.") }
                    .listRowBackground(FolioStyle.surface)
                Section("Find a story") {
                    Picker("Search by", selection: $draft.field) { Text("All").tag("q"); Text("Title").tag("title"); Text("Author").tag("author"); Text("Subject").tag("subject") }.accessibilityIdentifier("filters.field")
                    Picker("Genre", selection: $draft.genre) { Text("All genres").tag(""); ForEach(CatalogFilters.genres, id: \.self) { Text($0).tag($0) } }
                    Picker("Language", selection: $draft.language) { Text("All languages").tag(""); Text("English").tag("en"); Text("French").tag("fr"); Text("German").tag("de"); Text("Spanish").tag("es"); Text("Italian").tag("it"); Text("Portuguese").tag("pt"); Text("Polish").tag("pl"); Text("Ukrainian").tag("uk"); Text("Russian").tag("ru"); Text("Lithuanian").tag("lt") }.accessibilityIdentifier("filters.language")
                    Picker("Source", selection: $draft.source) { Text("All sources").tag(nil as CatalogSource?); ForEach(CatalogSource.allCases.filter { draft.availability != .downloadable || $0 != .openLibrary }) { Text($0.rawValue).tag(Optional($0)) } }.accessibilityIdentifier("filters.source")
                }.listRowBackground(FolioStyle.surface)
                Section {
                    HStack { numberField("From year", text: $minYear); Text("to").foregroundStyle(FolioStyle.muted); numberField("To year", text: $maxYear) }
                } header: { Text("Publication year") } footer: { Text("Open Library reports the work’s first publication year; OpenStax reports the edition’s publication year. Gutenberg’s upload date is not used.") }
                    .listRowBackground(FolioStyle.surface)
                Section {
                    HStack { numberField("Min pages", text: $minPages); Text("to").foregroundStyle(FolioStyle.muted); numberField("Max pages", text: $maxPages) }
                    HStack {
                        Button("Under 200") { minPages = ""; maxPages = "199" }
                        Spacer(); Button("200–400") { minPages = "200"; maxPages = "400" }
                        Spacer(); Button("400+") { minPages = "400"; maxPages = "" }
                    }.font(.caption).buttonStyle(.borderless)
                } header: { Text("Length estimate") } footer: { Text("Open Library edition estimates. EPUB screen counts vary with text size. Books with unknown length are excluded when a limit is set.") }
                    .listRowBackground(FolioStyle.surface)
                Section {
                    Picker("Minimum rating", selection: $draft.minimumRating) {
                        Text("Any rating").tag(nil as Double?)
                        Text("3+ stars").tag(Optional(3.0)); Text("4+ stars").tag(Optional(4.0)); Text("4.5+ stars").tag(Optional(4.5))
                    }
                } header: { Text("Readers’ ratings") } footer: { Text("Open Library community ratings. Missing ratings remain unknown; they are never shown as zero stars.") }
                    .listRowBackground(FolioStyle.surface)
                Section {
                    Text("Detailed filters and sorting apply to loaded editions. Load more to widen your shelf. Metadata may come from another grouped Open Library edition.").font(.caption).foregroundStyle(FolioStyle.muted)
                    if case .failure(let error) = parsed { Text(error.localizedDescription).foregroundStyle(.red).accessibilityIdentifier("filters.error") }
                    Button("Reset all filters") { draft = .init(); minYear = ""; maxYear = ""; minPages = ""; maxPages = "" }
                }.listRowBackground(FolioStyle.surface)
            }.onChange(of: draft.availability) { _, value in if value == .downloadable && draft.source == .openLibrary { draft.source = nil } }
                .scrollContentBackground(.hidden).background { PaperBackdrop() }.tint(FolioStyle.accent)
                .navigationTitle("Find your next chapter").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Apply") { if case .success(let filters) = parsed { apply(filters); dismiss() } }
                            .disabled({ if case .failure = parsed { return true }; return false }()).accessibilityIdentifier("filters.apply")
                    }
                }
        }
    }
    private func numberField(_ title: String, text: Binding<String>) -> some View { TextField(title, text: text).keyboardType(.numbersAndPunctuation).accessibilityLabel(title).frame(maxWidth: .infinity) }
}
