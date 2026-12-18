# LG Content Store (LG Seller Lounge)

Everything the submission asks for, for app ID `com.koussa.mushaf`:

- **Packages:** two `.ipk` files of the same version from the "webOS" GitHub Actions run (artifact "webos"), or
  `cd webos && npm install && npm run package && npm run package:fhd`: `out/` is 1920×1080 (4K TVs), `out-fhd/`
  is 1280×720 (Full HD TVs). Upload both in File Upload, one row per resolution.
- **Title and description** (English, Arabic, French, and Russian for the LG store only, so Russia can be offered;
  the app itself is ar/en/fr): `listing.json`.
- **Store icon** 400×400: `icon_400x400.png` (square, opaque, square corners). The packages carry their own 80×80
  and 130×130 icons and splash screens.
- **Screenshots** 1920×1080, six screens per language: `screenshots/`.
- **UX scenario document:** `ux_scenario.pdf` (every screen, its buttons and the remote keys).
- **Self-checklist:** `self_evaluation_checklist.xlsx` (LG's Ver. 5.0), every item Pass or N/A. The items that need
  a TV say in their comment that they were checked in Chromium, not yet on an LG TV.
- Category Life > Religion, free, all ages. Privacy policy: https://www.mushafapp.com/privacy.html ·
  Website/support: https://www.mushafapp.com
