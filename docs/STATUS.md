# Folio 1.4 — build 5 verification

Native build and test run: https://github.com/darsh-0099/folio/actions/runs/47958961070
Catalog-core run: https://github.com/darsh-0099/folio/actions/runs/47956980704
Tested source commit: `5346a4555f879aeb3374db8c2116da0a9300f5f1`.
Documentation and the generated project are committed after this tested source.

- Clean Release build for physical iOS: passed, Xcode 16.4 / Swift 6.1.2 / iPhoneOS 18.5 SDK.
- 59 unit/persistence/rendering tests passed, zero failures.
- 4 UI tests passed, zero failures and zero skips: all five tabs/settings; Discover
  genre/search/filter behavior; three atmosphere palettes; live public-domain Gutenberg
  search, download, EPUB open, appearance change, bookmark, relaunch, saved annotation,
  deletion and a second relaunch confirming the file remains deleted.
- 17 Foundation-only catalog/filter/OPDS/transfer tests passed on the GitHub Ubuntu
  runner's installed Swift 6.4.3. Includes independent source streaming and cancellation.
- 4 Python packaging/configuration tests passed in the Linux workspace.
- Actual EPUB paragraph metrics, font-size changes and narrow/wide reader focus tests
  passed. The 110% setting remains a 1.1 Readium multiplier, not 110x.
- Independent downloaded-IPA inspection passed: archive CRCs; arm64 Mach-O; physical
  iOS platform 2; minimum iOS 17.0; iPhone family [1]; bundle com.folio.reader;
  version 1.4/build 5; compiled icons/assets; Readium resources and renderer JavaScript;
  linked dependencies. Readium is linked statically, so no embedded Readium framework
  directory is required. No test EPUB, signing profile or code signature is packaged.
- Native simulator screenshots and the earlier live-flow recording were inspected. The earlier
  immediate deletion assertion raced the UI refresh; the recording showed deletion
  succeeded. The test now waits for that state and verifies it again after relaunch.

Device artifact: https://github.com/darsh-0099/folio/actions/runs/47958961070/artifacts/16122711847
Test results and captures: https://github.com/darsh-0099/folio/actions/runs/47958961070/artifacts/16123802054

IPA: 5,580,958 bytes, unsigned for SideStore signing. SHA-256:
`5bd2ac5d1ba990fae9b6ba0526466e59d37efa020d85b94eaf4e17efd29a026a`

## What changed

Gutendex repeatedly missed its response deadline while the official Gutenberg OPDS
catalog and Open Library answered. The exact upstream server cause was not established.
Official structured OPDS is now primary with a conservative Gutendex fallback. Catalog
results stream independently and cancelled typing no longer reserves future throttle
slots. Discover's genre selection is separate from its title/author/subject field.

Gutenberg OPDS size hints are advisory because catalog and mirror revisions can differ.
The current HTTP transfer size is checked where applicable, and nonempty content,
supplied checksums and actual EPUB/PDF validation remain mandatory. Archive sizes are
still strict; access errors/rate limits never trigger mirror bypasses.

Year, page estimate, rating, genre, language and source filters and sorting are based on
available metadata in loaded editions. They are not catalog-wide rankings. Unknown
values are excluded by corresponding active bounds. OPDS search summaries omit several
fields until an edition's details are opened; strict metadata filters can therefore omit
those entries unless grouped Open Library metadata is available. Page estimates may
come from a grouped alternate edition and are labeled accordingly. No invented ratings,
publication years or reading times are supplied.

Three selectable native palettes provide parchment, serif hierarchy, subtle grain,
bookplates and clothbound cover fallbacks. The generated concept board is a design study;
the native screenshots are separate evidence. See RELEASE_BUILD_5.md and design/FEATURE_IDEAS.md.

## Remaining limits

There was no physical iPhone or SideStore signing session. Device-compatible compilation
and simulator tests do not establish physical-device installation, airplane-mode behavior,
background-transfer lifecycle, broad EPUB compatibility or a full VoiceOver/Dynamic Type
audit. The simulator download session is foreground; real devices use background
URLSession. Offline files/locator/annotation persistence and rendering are independently
covered by local-store tests. A physical-device acceptance pass remains necessary.

AI integration, author biographies and rich edition comparison remain deferred. Speech
reads selected EPUB passages; PDF has no EPUB annotations. Plain text has no position or
statistics tracking. Interrupted transfers may restart rather than resume a byte range.
Public-domain status varies by country; source rights must be checked locally. Folio
never bypasses borrowing, authentication or DRM. See ACCEPTANCE.md and README.md.

The previous report is retained in STATUS_BUILD_4.md; older reports describe their own
builds and must not be treated as the current app's validation.
