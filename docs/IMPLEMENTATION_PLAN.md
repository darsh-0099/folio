# Folio build 4 implementation and verification

- Reproduced the cause of the reported extreme zoom in code: Folio's stored percentage
  was passed as Readium's font multiplier. Verified the actual 3.5.0 source defaults
  and preference-editor range. Corrected the unit boundary with bounds and upgrade-safe
  persistence; no database/file migration is needed.
- Replaced the crowded reader navigation bar with a compact header, material toolbar,
  stable-locator chapter/progress footer, page controls and focus mode. Kept native
  Readium selection, highlights, notes, chapters, search, speech and offline resume.
- Rebuilt the reading-style UI and coordinated page/control themes. Refreshed catalog,
  library surfaces, small-screen cover grids and book-detail actions.
- Added preference regressions and actual Readium/WKWebView DOM rendering checks for
  narrow/wide layouts, font-size changes and focus mode. Export captures for inspection.
- Completed the clean physical-iOS build, 52 unit/rendering tests, 1 UI test and
  independent IPA verification. The live catalog UI test was explicitly skipped on
  timeout; final portrait/landscape captures were inspected. See STATUS.md.
- Keep physical-iPhone/SideStore and broad accessibility/manual checks explicitly
  pending hardware access. AI integration remains deferred.
