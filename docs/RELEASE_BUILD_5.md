# Folio 1.4 — the cozy library (build 5)

## Search repair

The observed timeout was a catalog response deadline, not proof of the server-side
cause. Gutendex timed out while Project Gutenberg's official OPDS catalog and Open
Library responded to the same public book lookup. The old UI also awaited both
sources and left Discover's field set to subject after genre selection.

- Results now stream independently; a slow provider cannot hide a fast provider.
- Always-visible search, 450ms debounce, explicit Search action, cancellation of
  superseded requests, and genre selection separated from search-field selection.
- Official Gutenberg OPDS is primary; Gutendex remains a recoverable-error fallback.
  This is a supported structured catalog, not scraped HTML. Every selected edition's
  official rights/format metadata is checked before offering a direct EPUB download.
- Only an explicit public-domain declaration permits direct Gutenberg downloads.
  EPUB3 with images is preferred. Feed issue dates are never called publication years.
- Source-specific errors distinguish unavailable shelves from an empty query result.

## Finding a book

Genre, language, source, first-publication-year range, estimated page-count range,
community rating threshold; local sorting by popularity, rating, length, year and title.
Detailed sorting and filters apply to the editions loaded so far, as stated in the UI.
Unknown values sort last and are excluded by a corresponding active bound. Load more
extends the candidate set; these are not claims of global catalog-wide rankings.

Page counts are Open Library edition estimates, including explicitly grouped alternate
editions. They are not EPUB screen counts or invented reading times. Ratings identify
Open Library readers and vote counts. Popularity blends source ranks, not raw Gutenberg
download counts with unrelated Open Library reading-log counts.

## Atmosphere

Three generated concept directions were presented: Candlelit Reading Room, Vintage
Library Card, Rainy Bookshop. The default native implementation uses ivory parchment,
walnut ink, oxblood/brass details, quiet grain, bookplates, serif headings and clothbound
cover fallbacks. All three palettes are selectable under Settings → Your reading room.
Existing cover artwork is preserved when available. Concept illustrations are design
studies; actual test captures are separate artifacts.

## Transfer and search recovery

Cancelled type-ahead requests no longer reserve future rate-limit slots. Only requests
actually dispatched consume the respectful per-host interval. Submitting search or
opening filters dismisses the keyboard.

Gutenberg OPDS file lengths are catalog hints and can differ from the currently served
mirror revision. Only those descriptors mark the catalog size as advisory. The actual
HTTP transfer length remains checked for unencoded responses; URLSession transport,
nonempty files, any supplied checksums and real Readium/PDFKit format validation still
apply. Internet Archive file lengths remain strict.

Verification passed: clean device Release build, 59 unit/rendering tests, all 4 UI
tests (including live download/bookmark/relaunch/deletion), 17 catalog-core tests and
4 local packaging tests. See [STATUS.md](STATUS.md) for run links, package checks,
checksum and physical-device limitations.
