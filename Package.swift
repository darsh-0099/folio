// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "FolioCatalogCore", products: [.library(name: "FolioCatalogCore", targets: ["FolioCatalogCore"])], targets: [
    .systemLibrary(name: "CSQLite", path: "CSQLite", pkgConfig: "sqlite3", providers: [.apt(["libsqlite3-dev"])]),
    .target(name: "FolioCatalogCore", dependencies: ["CSQLite"], path: "Folio", exclude: ["Assets.xcassets", "FolioApp.swift", "Persistence", "Readers", "Views", "Models/LibraryQuery.swift", "Services/DownloadManager.swift", "Services/BookImporter.swift", "Services/ReaderEngine.swift", "Services/ReadingClock.swift"], sources: ["Models/Book.swift", "Models/CatalogQuery.swift", "Services/CatalogService.swift", "Services/GutenbergOPDS.swift", "Services/TransferIntegrity.swift", "Services/OpenStaxCatalog.swift", "Services/GutenbergIndex.swift", "Services/WolneLekturyCatalog.swift"]),
    .testTarget(name: "FolioCatalogCoreTests", dependencies: ["FolioCatalogCore"], path: "CatalogCoreTests", resources: [.copy("Fixtures")])
])
