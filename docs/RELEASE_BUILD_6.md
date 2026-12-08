# Folio 1.5 — readable shelves (build 6)

The previous default mixed general catalog records with downloadable ebooks. A book
record is not a licensed file: some are external loans, some lack an authorized file,
and others have unsupported formats. This made the default shelves a poor reading flow.

## Readable by default

Discover and Search now default to Free ebooks to read. Official Gutenberg edition
metadata is checked before each result appears. Only supported HTTPS files with confirmed
rights pass the filter. Results stream individually while later editions are checked;
cancelled searches stop that work. Failed or unconfirmed edition checks stay hidden and
are retryable. Open Library may supplement metadata but metadata-only works do not
appear as free ebooks. Clear/reset restores this default.

Filters → Show → Broader catalog explicitly enables metadata and external borrowing
records. Cards identify access status and a visible notice explains that not every record
has a free file. Confirmed file metadata is not a promise that every server transfer will
succeed: HTTP/network failures still use the normal error/retry workflow.

## More legal sources

OpenStax's public publisher API supplies live, openly licensed textbooks in PDF, with
real authors, subjects, publication metadata, language and attribution. Official PDF and
source hosts and explicit Creative Commons licenses are checked. Coming-soon records,
untrusted links, missing/unknown licenses and unsupported formats are excluded. These
are textbook/nonfiction additions, not a promise of free contemporary commercial novels.
The selected fields, search and pagination endpoints were checked against live responses.

A real publisher PDF, Additive Manufacturing Essentials, was downloaded via HTTPS:
20,640,015 bytes; HTTP length matched; PDF signature valid; pdfinfo found 179 unencrypted
pages. It is CC BY-NC-SA 4.0. The full PDF is test evidence outside the source tree and
is not bundled with the app. PDFKit supplies the existing local reading/search/resume flow.

## Smaller downloads

Gutenberg EPUB3 illustrated editions stay first, with a text-only EPUB option where the
catalog offers one. Buttons name the variant and show approximate catalog file sizes.
In an earlier live run the illustrated Pride and Prejudice EPUB was still at 12% after
five minutes; the compact edition was independently downloaded and ZIP/container checked
at 609,131 bytes. The integration test uses this real compact EPUB to reduce dependence
on illustration bandwidth. Maintenance fallback remains restricted to known public files
and HTTP 502/503/504, never authentication errors, missing files or rate limits.

Free-shelf pagination now follows the readable providers; metadata-only Open Library
pages cannot keep offering empty free shelves after those providers are exhausted.
Reading positions and annotations remain stored. Exact locators may differ between
illustrated and text-only variants; retain the same variant for exact-position continuity.

## Find a free edition

A title without a direct file offers Find a free edition. It searches Gutenberg, OpenStax
and Internet Archive independently of Open Library's linked Archive identifiers. Matching
requires the same normalized title in order, a matching author, and compatible languages
when known. Alternate editions remain explicit; study guides, unrelated authors and
known language mismatches are not silently substituted. Source metadata and rights gates
still apply to every offered file. Partial network errors remain visible.

The search checks bounded candidate pages and may miss title/author metadata variants; No matching free edition confirmed does not
mean that no free edition exists anywhere. Internet Archive still requires its supported
explicit open licenses and excludes private/dark/restricted files. Modern copyrighted
books may have no authorized free download. External borrowing remains an explicit option.

Standard Ebooks' full OPDS feed returned HTTP 401 and its official feed documentation
states that full feeds require membership; it is not used as a no-account free catalog.
Wikisource exports and OAPEN were investigated but are not advertised as integrated.
No authentication, lending restrictions or DRM were bypassed.

Verification passed: clean arm64 device Release build; 60 native unit/rendering tests;
all 5 UI tests, including live compact EPUB download/read/bookmark/relaunch/deletion;
27 catalog-core tests; 4 local packaging tests. See [STATUS.md](STATUS.md) for exact
run links, checksum, source evidence and remaining physical-device limitations.
