# Mushaf for Samsung TV (Tizen)

The LG TV app (`../webos/src`, the Apple TV app's design) for Samsung TVs from 2018 on (Tizen 4.0+), 1920x1080, one
package for every Samsung TV: the opening page, the side menu, the spread or one page in Coloured, Classic and Night,
full screen, subject colours, verse mode, recitation verse by verse (26 reciters), translation and tafsir, settings,
the remote's guide. The 604 pages are in the package, so reading works offline. Not on the TV yet: sync.

- `node ../webos/build.js --tizen` makes `dist/`: the LG app with `tizen.js` (registers the media and channel keys,
  `TV_EXIT` closes the app with `tizen.application`) in place of `webOSTV.js`, and `config.xml` (from `config.xml.in`,
  version from `flutter_app/pubspec.yaml`) in place of `appinfo.json`.
- Remote: as on LG, plus Back = 10009 and Channel Up/Down = 427/428 (turn the pages). Leaving the app pauses the
  recitation. Back on the pages: the app's popup (Leave closes the app).
- Tests: `node ../webos/test.js ../tizen/dist` (the full remote walk-through) and `node test.js` (Samsung keys and exit).
- `node shots.js`: the 4 Seller Office screenshots in `store/samsung/screenshots/`; `python3 make_assets.py`: the icon
  and Seller Office images in `store/samsung/`.
- `./package.sh`: signs `dist/` into `out/MushafMK01.Mushaf_<version>.wgt` (Tizen Studio CLI, MK Apps Samsung TV author
  certificate, profile `mkapps`, kept with the other signing keys). Same certificate and a higher version for updates.
- Tizen app ID `MushafMK01.Mushaf`. Store listing: `store/samsung/listing.json`.
