# Folio 1.6 — more readable collections (build 7)

## Local Gutenberg search

Each device build generates a read-only SQLite FTS5 index from Project Gutenberg's
[official CSV export](https://www.gutenberg.org/ebooks/offline_catalogs.html).
The December 10 snapshot contains 78,518 text-edition records. Text, author and subject
searches use this index, including language and genre constraints. Tokenized, bound
queries support prefix searches and paged results. The database remains read-only and
uses SQLite's page cache instead of decoding the entire catalog into Swift objects.

These are searchable metadata records. They are not a count of unique downloadable
works. CSV issue dates are not used as original publication dates. Each candidate still
passes the official edition's rights and supported-format checks before appearing in
Free ebooks to read. Results stream progressively. Empty-query Discover retains the
provider's popularity order. If the index is absent or fails, search uses the existing
online catalog and Gutendex recovery path. Settings shows the snapshot count and date.
App rebuilds refresh the snapshot. Installed copies retain their bundled snapshot until
an app update. Newer catalog records can therefore arrive with the next app build.

Generate the resource before opening the repository's Xcode project directly:

```sh
python3 scripts/build-catalog-index.py
xcodegen generate
```

`scripts/build-ipa.sh` performs these steps automatically on GitHub's macOS runner.
The generator accepts `--csv PATH` to reproduce an index from a saved official export.
It checks schema, excludes non-text media and replaces the existing index only after
successful SQLite integrity checks. The generated database is ignored by Git.
The delivered source ZIP also includes the generated catalog resource for direct use.

## Wolne Lektury

The [official API](https://wolnelektury.pl/api/) supplies publisher metadata, EPUBs and
PDFs. The catalog list contained 7,693 records on December 10. This includes volumes,
poems and other shorter works, and is not a unique-novel or verified-file count.

Folio checks each edition's preview status, source and file paths before presenting a
supported download. Preview-only records and unknown preview status cannot supply free
files. Publisher credits and the edition's own licenses stay in the downloaded book.
The source link and [publisher reuse terms](https://wolnelektury.pl/info/zasady-wykorzystania/)
remain visible. Work, translation and editorial licenses can differ.

Search supports title, author and subject, with Polish diacritic handling and mappings
for selected Polish genre names. Polish, Ukrainian, Russian and Lithuanian are now
available in the language picker. Metadata supplies the actual edition language.
Available translators are identified in the description. Individual volumes stay as
separate editions. No release year, page count or community rating is invented.

The new collection uses the existing real download, validation, Readium/PDFKit,
offline persistence, bookmarks, annotations and deletion paths.

## Automatic alternatives

Opening a source record without a downloadable file automatically checks Gutenberg,
Wolne Lektury, OpenStax and explicitly licensed Archive items. Results remain explicit
edition choices with their source and format. Matching requires title, author and
compatible known language. Cross-source grouping now also preserves incompatible
languages and title word order. Failed source checks remain visible and retryable.

## Verification and limits

See [current verification](STATUS.md) for exact run IDs, results and package checksum.
The native suite includes the shipped SQLite index and two live EPUB workflows,
Gutenberg's compact Pride and Prejudice and Wolne Lektury's Lalka. Each workflow covers
search, details, real download, reading controls, appearance, bookmark, termination,
relaunch, saved annotation, deletion and another relaunch.

First-time edition checks and downloads require a network connection. Previously
downloaded books use local files. Snapshot records and source overlap are not counted
as additional unique readable works. Thoth, OAPEN, Standard Ebooks and Wikisource have
not been added in this release. Existing physical-device and source metadata limits
remain documented in STATUS.md.
