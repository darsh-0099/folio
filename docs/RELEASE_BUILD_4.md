# Folio 1.3 — reader repair and redesign (build 4)

## Readable text, including existing installations

The previous build passed Folio's percentage (110) directly to Readium's fontSize.
Readium 3.5.0 expects a multiplier (1.1). This caused the extreme zoom reported on a
real iPhone. Stored percentages now convert at the engine boundary and are bounded
against invalid values. Existing settings, downloaded books, locators and annotations
are retained; no reinstall or manual preference reset is required.

Source verification: Readium's EPUBPreferencesEditor.swift declares fontSize's default
as 1.0 and its supported range as 0.1...5.0; EPUBSettings.swift also defaults to 1.0.
The previous open/navigate/bookmark UI tests did not inspect rendered font metrics and
therefore missed the bug. New tests evaluate real EPUB DOM text/viewport metrics in
Readium and save render captures; unit tests separately cover preference conversion.

## Reader UI

- Compact header and a smaller rounded material toolbar replace the crowded navigation
  bar. Readium's extra application-bar padding is disabled; physical device insets
  remain managed by the toolkit.
- Chapter label and locator-based percentage, direct page buttons, search, bookmarks
  and reading style controls. No invented page counts or scroll-offset progress.
- Focus mode hides the controls and expands the actual book viewport. Landscape opens
  in focus mode so the controls do not consume the short page; a visible button
  restores them. Reduced Motion is respected.
- A redesigned reading-style sheet with font stepper/slider, serif/sans controls,
  paper/sepia/night swatches, spacing, margins and continuous scrolling.
- Coordinated page/control colors, one text column and Iowan serif by default.
- A reading tools sheet replaces the multi-action alert. Chapters, annotations, search
  and selected-text speech still use the existing native Readium functions.
- Warmer adaptive catalog/library surfaces, revised discovery typography, smaller-device
  cover grids, and centered book details with full-width reading/download actions.

- Default Gutendex browsing uses its base API URL. If a multiword search times out,
  one broader live API request is filtered against every original search term. HTTP
  access denials are not retried this way; public-domain checks remain unchanged.

## Verification

Verified: clean arm64 iPhoneOS build, 52 unit/persistence/rendering tests, 1 UI test
and 4 local packaging checks passed. The live catalog UI test was skipped on a
confirmed timeout. Actual portrait/landscape reader captures were inspected; STATUS.md
records the metrics, artifacts, checksum and remaining device/manual limits.
A timed-out live catalog test is explicitly skipped with attached diagnostics; it is
never counted as a successful download/read flow. Offline rendering and actual bookmark
button-action tests still run independently of catalog availability.
Physical-iPhone installation and a broad accessibility/manual reader pass still require
hardware. Readium rendering checks use a real original test EPUB, not production mocks.
