# Folio 1.3 — build 4 verification

Run: https://github.com/darsh-0099/folio/actions/runs/47917013245
Application commit: `79c8f5f6a5935394244cb9ae66ae5d88dd0454be`.

- Clean physical-iOS Release build: passed, Xcode 16.4 / Swift 6.1.2 / iPhoneOS 18.5 SDK.
- Independent IPA check: arm64 Mach-O, physical iOS platform 2, minimum iOS 17.0,
  bundle identifier com.folio.reader, iPhone family [1], version 1.3 / build 4.
- Readium bundles/renderer JavaScript, compiled assets, app icons and archive CRCs
  verified. No test EPUB or signing profile is included. The IPA is unsigned.
- 4 local packaging/configuration tests passed. All 22 Swift files passed syntax
  parsing; the Apple SDK build separately establishes application type checking.
- **52 unit/persistence/rendering tests passed**, zero failures.
- **1 UI test passed** (five tabs and reader settings); **1 live UI test skipped**
  after a confirmed Gutendex timeout. The current search/download/relaunch UI flow
  is NOT claimed as verified. Timeout diagnostics remain in the result artifact.
- Full Actions workflow: success. Final portrait and landscape captures inspected;
  actual paragraph text is visible in both. No layout-constraint conflicts appeared
  in the job log.

Device artifact: https://github.com/darsh-0099/folio/actions/runs/47917013245/artifacts/16101624966
Test results and PNG captures: https://github.com/darsh-0099/folio/actions/runs/47917013245/artifacts/16103643511

IPA: 5,395,879 bytes, unsigned for SideStore signing. SHA-256:
`213b791160d66cdaab42ee48b4719a2fe3ab7dc2b4536645b6ec0aed93d0ba56`

Measured paragraph metrics at 110%: 17.6px font and viewport scale 1.0 in both tests.
The 320x640 container has a 320x492 reading viewport with 10 visible paragraph lines.
The 640x320 container opens in focus mode with a 640x296 viewport and 5 visible lines.
Changing to 220% doubles the actual rendered font within test tolerance. The actual
bookmark UIButton action stores a valid Readium locator. Disk-reopen persistence tests
also pass. These are simulator checks using an original test EPUB, not physical-iPhone
measurements or a claim that the unavailable live catalog flow succeeded.

## Defect and change

The reported extreme zoom was caused by passing the percentage 110 as Readium's font
multiplier. Readium 3.5.0 uses 1.0 as its default. Folio now converts percentages to
multipliers (110% = 1.1), bounds invalid values and retains stored preferences and
library data. Existing installations receive the correction without a database or
file migration. See RELEASE_BUILD_4.md for the UI changes.

The earlier UI tests verified opening/navigation/bookmark persistence, but never
measured rendered text. That coverage was insufficient to catch this defect. New tests
read actual EPUB DOM metrics through Readium, checking bounded paragraph font sizes,
viewport width/scale, visible paragraph lines, font changes, and viewport growth in
focus mode. The test windows use explicit safe bounds to avoid applying a portrait
simulator notch to the wide test container. They use an
original MIT-licensed test EPUB; production catalogs remain live. The UI test also
checks hide/reveal controls alongside the actual Gutenberg download/relaunch flow.

The rendering runs passed the narrow default/max-font check at 17.6px/110%. Inspection exposed
excess reserved padding in the wide container; the toolbar was reduced and the toolkit's
extra application-bar padding disabled. Landscape now opens in focus mode to retain
a usable text height; returning to portrait restores automatically hidden controls. The line-fit assertion now measures individual
text fragments, since a paragraph can legitimately span several paginated columns.

Gutendex's multiword endpoint timed out during the live test while its base, first-term
and ID endpoints returned real data. The client now retries a timed-out multiword query
once using its first term, then filters every original term against the returned
metadata. This can yield partial matches from a broader page. Source rights checks
remain in place; HTTP access errors are not retried. Separate regression tests cover
this behavior. A confirmed Gutendex timeout is explicitly marked as a skipped live
integration test with attached diagnostics, never a successful download/read flow.
Offline rendering and actual bookmark-button persistence assertions run independently. Discovery uses the base endpoint without redundant empty parameters.

## Limits

Simulator rendering captures and DOM measurements do not establish physical-device
installation, all display configurations, broad EPUB compatibility, VoiceOver/Dynamic
Type behavior or background transfers. Those checks remain manual; no connected
physical iPhone or SideStore signing session was available.

PDF and plain-text viewers retain their existing feature scope. AI integration,
author biographies and rich edition comparison remain deferred. Plain text has no
position/statistics tracking; speech reads selected EPUB text. Interrupted background
transfers may restart rather than continue at a byte boundary. See ACCEPTANCE.md.

The previous report is retained as STATUS_BUILD_3.md with the readability defect
explicitly noted; its navigation-test success must not be treated as evidence that
build 3 was readable.
