# Folio 1.6 — build 7 verification

Native device build and tests passed in [Actions run 48457957579](https://github.com/darsh-0099/folio/actions/runs/48457957579).
Catalog checks passed in [Actions run 48457957603](https://github.com/darsh-0099/folio/actions/runs/48457957603).
Tested application source is `78accb38474cd1e2e4f517c0b05d8bcaf307ab02`.
The subsequent documentation commit includes the generated Xcode project and this
report. Application sources match the tested commit.

- A clean Release build for physical iOS passed using Xcode 16.4, Swift 6.1.2 and
  iPhoneOS 18.5 SDK. Minimum deployment is iOS 17.0.
- All 64 native unit/persistence/rendering tests passed. The four new tests exercise
  the shipped SQLite catalog, title/author/genre/language queries, pagination,
  punctuation and missing/corrupt index handling. The real iOS SQLite FTS5 engine
  successfully searched the bundled snapshot. Metadata alone supplies no file rights.
- All six UI tests passed with zero failures and zero skips. The real Gutenberg
  compact EPUB workflow passed in 71.858 seconds. The new Wolne Lektury Lalka EPUB
  workflow passed in 74.050 seconds. Each covered search, details, real download,
  Readium opening, appearance, bookmark, termination, relaunch, retained annotation,
  deletion and another relaunch. Existing tabs/settings, palette and filter checks
  passed as well.
- All 34 catalog-core tests passed on Swift 6.4.3/Linux, including publisher response
  decoding, previews, rights/host/path checks, Polish name matching, language filters,
  independent pagination and progressive file verification. Existing licensed Archive,
  Gutenberg, OpenStax and cancellation checks remain green.
- All seven Python packaging/index tests passed locally and in the catalog job.
- Independent IPA checks passed for ZIP CRC, arm64 Mach-O, physical iOS platform 2,
  deployment target, iPhone family [1], com.folio.reader, version 1.6/build 7,
  app icons/Assets.car, Readium bundles/JavaScript and dependency load paths.
  Readium is statically linked. The app is unsigned for SideStore signing.
- The bundled Gutenberg SQLite database passed integrity and FTS search checks.
  It contains 78,518 text-edition metadata records. The source CSV SHA-256 is
  `8c06ec1c46751dc184b640b8a8ed5842c873ae3b621d575f8e76837f12f33eb6`.

[Device artifact](https://github.com/darsh-0099/folio/actions/runs/48457957579/artifacts/16360745971)
and [test results/captures](https://github.com/darsh-0099/folio/actions/runs/48457957579/artifacts/16360207950)
are available on GitHub. The complete source archive includes the generated project,
resolved dependency lockfile and the verified bundled catalog resource.

IPA is 17,410,481 bytes. SHA-256 is
`0fe250266fe2f4760dbe0193d946592c327c1d1fbe517f4f7bf9129994e62f22`.

## Live publisher evidence

Wolne Lektury's official list returned 7,693 records. Required/optional field types
were checked across the full response without schema anomalies. Counts include poems,
volumes and other shorter works, and do not represent unique verified novels.
The actual Lalka EPUB was independently downloaded from the publisher at
https://wolnelektury.pl/media/book/epub/lalka.epub . It is EPUB 3.0, 1,141,535 bytes,
with 62 spine items, valid container/mimetype and passing ZIP CRC. Its SHA-256 is
`68a2e311a98a9f3dd6d2e07bf75b69f4958fec41441810319c832f79cc4b8045`.
The full book is excluded from the application and source archive. Publisher credits,
edition licenses and source/reuse links are preserved in the reading/download flow.

## Behavior and limitations

Title/author/subject searches use a bundled Gutenberg metadata snapshot when available.
Empty-query discovery uses online provider ordering. Edition checks and new downloads
require a network connection. Existing downloads use local persistent files. The
installed snapshot refreshes through app updates. The count describes text editions
in the snapshot, with multiple editions possible for the same work. Downloadable
formats and rights are confirmed separately before default readable-shelf results.

Wolne Lektury adds official publisher EPUB/PDF files after preview and path checks.
Actual edition language and available translator names are retained. Genre-name
translation covers selected categories. OpenStax, licensed Archive files, optional
Open Library broader-catalog records and EPUB/PDF import remain available. Source
records without a file automatically check matching alternatives. Strict work/language
matching and bounded searches can omit valid editions with different metadata.

Detailed sorting and filters use loaded metadata. Unknown years, lengths or ratings
are excluded by active bounds. Local Gutenberg index order reflects search relevance;
provider download counts/popularity ranks are used where supplied. No missing ratings,
original publication years or page counts are invented. Server changes can still make
an advertised file fail. Errors, cancellation, retries and validation remain active.

No physical iPhone or SideStore signing session was available. Simulator reader tests
and a verified physical-device binary provide separate evidence. Installation,
airplane-mode use, background-transfer lifecycle and broad accessibility/device
coverage remain unverified on hardware. System speech reads selected passages. AI
provider configuration remains deferred. PDF uses page navigation/search/resume and
does not advertise EPUB annotation tools. Interrupted transfers restart through retry.
Thoth, OAPEN, Wikisource and Standard Ebooks have not been integrated in build 7.

## Resolved build/test issues

Initial tests caught publisher trailing-slash handling, a Polish name-search edge case,
and an inaccurate test-only response for a second Gutenberg edition. These are fixed.
The stable Apple compiler required splitting a four-source array expression. The final
source above passes both the Apple and Linux toolchains. Earlier failed/cancelled runs
remain in GitHub's history. The packaged IPA comes from the final successful run.
