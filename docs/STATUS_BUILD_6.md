# Folio 1.5 — build 6 verification

Native device build and tests: https://github.com/darsh-0099/folio/actions/runs/47975519430
Catalog-core tests: https://github.com/darsh-0099/folio/actions/runs/47975519271
Tested source: `f0d906313124d0b9af17d46a57b911f8ea1ea7d4`.
The later documentation commit contains the generated project and verification report;
the application sources are the tested sources above.

- Clean Release build for physical iOS passed with Xcode 16.4, Swift 6.1.2 and
  iPhoneOS 18.5 SDK. Minimum deployment remains iOS 17.0.
- 60 native unit/persistence/rendering tests passed, zero failures.
- 5 UI tests passed, zero failures, zero skips: the prior five-tab/settings,
  themes, search/filter and live Gutenberg download/read/bookmark/relaunch/delete flow,
  plus explicit free-ebooks versus broader-catalog selection.
- 27 Foundation-only catalog tests passed, including real publisher response decoding,
  license/host gates, metadata-only exclusion, strict work/language matching, partial
  verification/pagination, author-order-independent Archive queries and multi-source
  resolution that excludes restricted Archive files.
- 4 local Python packaging/configuration tests passed.
- Independent IPA checks passed: archive CRCs, physical iOS Mach-O platform 2, arm64,
  com.folio.reader, iPhone family [1], iOS 17.0, version 1.5/build 6, icons/compiled assets,
  Readium bundles/JavaScript and linked dependencies. Readium is statically linked.
  No signing profile, code signature, test EPUB or publisher response fixture is included.

Device artifact: https://github.com/darsh-0099/folio/actions/runs/47975519430/artifacts/16130044430
Test artifact: https://github.com/darsh-0099/folio/actions/runs/47975519430/artifacts/16131250880

IPA: 5,648,633 bytes, unsigned for SideStore signing. SHA-256:
`e578f76f9fb8006a237c2ca8f34481a2684f10d9da2b7bc9c9e5a19d5a031b6d`

The live Gutenberg integration uses the compact text-only EPUB (EPUB 2.0), also
independently downloaded and ZIP/container checked at 609,131 bytes. The illustrated
EPUB3 remains first in the UI. Both variants display approximate sizes. An earlier
illustrated transfer reached only 12% within the five-minute test limit; that failure
is retained in its run history and is not represented as a successful transfer.

## Additional live source evidence

The app's selected OpenStax fields, 24-item pagination and search requests returned
HTTP 200. Publisher author/subject schema was checked across 130 catalog records with
no anomalies; this total is not a claim that all records are live downloadable editions.
The publisher API supplies actual en/es locale values.

Additive Manufacturing Essentials was downloaded from the official publisher's HTTPS
PDF URL: 20,640,015 bytes, matching HTTP Content-Length, valid PDF signature, 179
unencrypted pages (pdfinfo), no PDF JavaScript. License: CC BY-NC-SA 4.0. SHA-256:
`650b8bda1f26e7b53166eaae6ffc5ac3840cd922c0829d162f850d7e4b02d543`.
This full PDF is not bundled or included in the source archive. The new provider uses
the existing PDFKit/offline download pipeline. A live OpenStax PDF UI flow was not
separately automated; the actual publisher file and shared PDF validation/resume tests
provide separate evidence.

Internet Archive advanced-search queries were verified against the live service.
The Pride and Prejudice probe returned 11 explicitly licensed candidates; candidates
still require item-level rights/access/file checks and strict work matching. Bounded
candidate pages and metadata variants may omit a real free edition. Failed requests
are shown as source errors rather than proof that no free edition exists.

## Behavior and limits

Discover/Search default to confirmed supported free files. Gutenberg edition rights
and formats are checked before listing; verified books stream progressively. OpenStax
supplies explicitly licensed PDF textbooks. Metadata-only Open Library records remain
available only through an explicit broader-catalog choice, with access labels and a
Find a free edition action. Copyrighted commercial books may have no authorized free
copy. The app never bypasses authentication, lending restrictions or DRM.

Metadata confirmation cannot guarantee every transfer: server outages, corrupt files
and changed access still use error/retry/validation states. Detailed sorting/filters use
loaded source metadata; unknown values are excluded by active bounds. Year may refer
to a work's first publication (Open Library) or an edition (OpenStax). Page counts are
edition estimates, not EPUB screen counts.

No physical iPhone or SideStore signing session was available. Device-compatible builds
and simulator tests do not verify installation, airplane mode, background-transfer
lifecycle, broad EPUB compatibility or a full accessibility audit on a real device.
The simulator uses foreground transfers; real devices use background URLSession.
Offline files/positions/annotations are independently covered by persistence tests.

Other existing limits remain: AI integration is deferred; speech reads selected EPUB
passages; PDF has no EPUB annotations; plain text lacks position/statistics tracking;
interrupted transfers may restart. See README.md, ACCEPTANCE.md and RELEASE_BUILD_6.md.
Historical build reports are retained separately in STATUS_BUILD_5.md and earlier files.
