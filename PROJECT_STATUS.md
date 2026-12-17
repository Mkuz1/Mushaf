# Mushaf (Mus'haf): project status

_Source of truth for this app's claude.ai chat. As of 2026-12-16._

صدقة جارية. Madinah Mus'haf reader (King Fahd, Hafs, 604 pages).

## Current state

| | |
|---|---|
| Version | **1.10.13** (build 32; `flutter_app/pubspec.yaml`) |
| Platforms | Android (Flutter), iPhone/iPad, Windows, macOS (`MushafMac/`), **Apple TV** (`MushafTV/`), **Apple Vision Pro** (`MushafVision/`), web reader |
| App Store | **Live on iPhone, iPad, Mac, Apple TV and Apple Vision Pro**: id6835142974 (iPhone/iPad approved 2026-12-02; native Mac 1.10.13 shown Ready for Sale in App Store Connect on 2026-12-03; visionOS 1.10.13 approved and Ready for Sale 2026-12-16). The DMG stays as a direct-download alternative |
| Google Play | **Live**: `com.mushaf.myapp` |
| Microsoft Store | **LIVE since 2026-12-16** (https://apps.microsoft.com/detail/9P88QHDM88C8, checked on the US store page): "Mushaf — Madinah Quran" ("Mushaf" was taken), Store ID 9P88QHDM88C8, identity `MKOUSSA.MushafMadinahQuran`, publisher MKOUSSA. 1.10.13 MSIX uploaded 2026-12-15. The direct Windows installer stays on the site |
| Downloads | Public repo **Mkuz1/Mushaf-releases** (`v1.10.13`, 2026-11-20) |
| Website | **https://www.mushafapp.com** (`website/`, auto-deploys via `website.yml` to Pages project `mushafapp`) |

## Recent changes

- 2026-12-17: **Planned: pinch to zoom, sync between devices, titles for the subject colours** (reviewers' requests). Previewed for Mohamad: zoom by pinch only (double-tap keeps playing the verse); sync with a private six-word code, no account, end-to-end encrypted, off by default; subject colours keep their colours and get a hand-written title per passage (Mohamad chose hand-written titles over the QSAC corpus tags, which are AI-made and English only). Titles: `data/subject-titles.json` (556 passages, EN/AR/FR; 70 drafted so far, to be reviewed before release) → `tools/subject_titles.py` → `flutter_app/lib/data/subject_titles.dart`; shown after the surah and verses in the label (`SubjectKey`), passages without a title keep today's label. Before-and-after screenshots on iPhone, Android, iPad and Windows (EN/AR/FR) from `test/subject_titles_shots_test.dart`, waiting for approval; open question: on phones the longer labels run off screen (keep scrolling row, wrap to two rows, or title in a bubble on tap). Nothing released.
- 2026-12-16: **Live on Apple Vision Pro** (Apple approved visionOS 1.10.13, build 4; App Store Connect shows VISION_OS 1.10.13 Ready for Sale). mushafapp.com: App Store tile says "iPhone, iPad, Mac, Apple TV and Apple Vision Pro" (EN/FR/AR), Apple Vision Pro added to the platform line, meta description and JSON-LD `operatingSystem` (visionOS). koussa.net gets an Apple Vision Pro row (MK-APPS). The public store page may take a few hours to list Vision Pro.
- 2026-12-16: **Live on the Microsoft Store** (Microsoft approved 1.10.13). mushafapp.com download section has a new "Microsoft Store" tile; the direct Windows installer stays as "Windows (installer), outside the Microsoft Store". koussa.net Windows row gets the Microsoft Store badge (MK-APPS).
- 2026-12-15: **Microsoft Store**: new workflow `windows-store.yml` builds the Windows app as an MSIX (`tools/winstore_msix.py`: AppxManifest + tiles from the app icon; built with `--dart-define=APPSTORE=true`, so no GitHub update check or other-platform downloads) and pushes it with the Store screenshots to branch `winstore-<version>` of Mushaf-releases for upload (delete that branch after). Captioned 2880x1800 EN/AR/FR Store screenshots from the real tablet screens: `tools/winstore_screens.py` → `store/winstore/screenshots/`; listing text `store/winstore/listing.json`. Partner Center submission 1 sent for certification 2026-12-15 (rated 3+ / Everyone); `tools/msstore_submit.py` + the `submit` input (or `[store-submit]` in the commit that changes BUILD) send later versions through the Store API. Listing: free, worldwide, Books + reference / Reference, Education, privacy URL, EN/AR/FR, runFullTrust note.
- 2026-12-13: New workflow `keep-latest-build.yml`: after each build it deletes older copies of the build files (GitHub Actions artifacts) and keeps only the newest of each, so the account's artifact storage quota doesn't fill up again (it was full on 2026-12-13 and blocked uploads; 803 old artifacts, about 22 GB, were deleted across all repos). Also runs weekly and by hand. GitHub releases are not affected.
- 2026-12-15: **Vision Pro rejected (2.1(a)), fixed**: App Review could not open the settings from the gear button (build 3). On visionOS the settings, recitation and help screens are now window sheets with a close button (full-screen covers stay on Apple TV, `modalScreen` in `MushafTV/Sources/Platform.swift`); checked in the simulator (`MushafVision/check/` on the `vision-screenshots` branch). Build 4 uploaded and submitted to App Review on 2026-12-15 (new submission), with a review note on reaching the settings.
- 2026-12-12: **Apple Vision Pro app** (`MushafVision/`): a visionOS window sharing the Apple TV app's interface (`MushafTV/Sources`, remote commands now tvOS only via `Platform.swift`) and the Mac app's data/audio/text code; look and pinch (pinch a verse for its options, pinch and swipe to turn pages). Built, uploaded and screenshotted by `appstore-vision.yml`; listing via `appstore-listing.yml` with platform VISION_OS (screenshots in `ios-assets/appstore-assets/vision/`). Same App Store record (universal purchase). The visionOS-only App motion property (`hasHighMotionLabel`) is not in the API: set it once by hand in App Store Connect (App Information, App motion: no high motion). Version 1.10.13 (build 3) submitted to App Review on 2026-12-12, released when approved.
- 2026-12-08: Mushaf was missing from the EU App Stores because the account's Digital Services Act trader status was In Review since 2026-11-17; now Active (DAC7 Active too) and the app is live in the EU. DSA/DAC7 (App Store Connect → Business → Compliance) aren't in the API: check them for every new app.
- 2026-12-07: App Store listing text (`ios-assets/appstore-metadata/listing.json`): removed stray hard line breaks ("ongoing charity", "offert en aumône", the reciter list in EN/FR/AR description + descriptionMac); French Mac text "ou par un glissement sur le trackpad". Reaches App Store Connect only when the App Store listing workflow is next run (manual).
- 2026-12-07: **Follow MK Apps** row on the website: icon buttons for the official MK Apps Instagram, Facebook, Threads and TikTok (the accounts connected in MK Publish), under the "More free apps by MK" box; the same links added as `sameAs` on the MK Apps organization in the JSON-LD.
- 2026-11-27: **Website security headers** (MK Apps security review): CSP, HSTS, X-Frame-Options DENY, nosniff, Referrer-Policy and Permissions-Policy for every page, in `website/_headers`. The CSP lists exactly the hosts the site uses (Google Fonts, GitHub API, Cloudflare Web Analytics); if you add a new script, font, embed or API host, add it to the CSP or it will be blocked.
- 2026-12-06: website.yml no longer asks for `deployments: write` (the Cloudflare deploy only needs `contents: read`). Checked: the Apple TV upload workflow is `appstore-tv.yml` (last successful upload run 2026-11-23) and the TV version is live on the App Store; the 2026-12-05 Release run made no new release because v1.10.13 already exists (expected).
- 2026-12-05: Public Mac App Store page checked in a live browser: Mushaf is live for Mac, iPad, iPhone and Apple TV (id6835142974). Workflow permissions tightened: release.yml is read-only except the publish job; team-invite.yml uses the `APPSTORE_ADMIN_*` secrets when set.
- 2026-12-03: Native Mac app live on the App Store (1.10.13, seen in App Store Connect by the daily store report). Website App Store card now says iPhone, iPad, Mac and Apple TV; the DMG card is labelled as the direct-download alternative. koussa.net Mac row now has the App Store badge (MK-APPS).
- 2026-12-02: iPhone/iPad approved on the App Store. Website download grid now says App Store = iPhone, iPad and Apple TV; the sideloading card was removed from the grid (iphone.html kept for old links); the reader's iPhone link points to the App Store. koussa.net row switched in MK-APPS. WhatsApp launch broadcasts (EN/AR/FR) drafted in the MK APPS project files.

- 2026-11-26: Website shows the live Apple TV App Store listing (PR #41); iPhone/iPad/Mac rows changed from App Store badges to direct downloads; koussa.net invite (PR #40); SEO/share previews, small icons instead of the 377 KB favicon (PR #42).
- 2026-11-26: Redesigned landing page (English default, emerald/gold dedication style); iPhone Duo simulator screenshot tooling.

## Open items

- Run the **App Store listing** workflow (IOS, then MAC_OS) after merging the 2026-12-07 listing text fix so App Store Connect gets the new text (it is applied with the next version's metadata).
- Keys (Mohamad, in App Store Connect): create an **App Manager** API key and put it in `APPSTORE_KEY` / `APPSTORE_KEY_ID`; move the current Admin key to `APPSTORE_ADMIN_KEY` / `APPSTORE_ADMIN_KEY_ID` (only team-invite.yml uses it).

## Rules for every MK app (decided in the MK APPS project)

- **This file is the hand-off to the app's own Claude chat.** That chat reads it from GitHub through Project knowledge. Every change to this app (code, release, store, website, decision) must also update this file in the same PR or commit.
- **Nothing local-only.** Every asset, store file and site file lives in the app's GitHub repo. Signing keys and passwords are the only exception and are never committed (they stay in `~/keys` on the Mac).
- **Websites deploy themselves** to Cloudflare Pages from GitHub Actions on push (secrets `CLOUDFLARE_API_TOKEN` / `CLOUDFLARE_ACCOUNT_ID` are set on the repo). No manual or terminal deploys.
- **Every app site invites visitors to https://www.koussa.net** (the MK Apps showcase, source in `Mkuz1/MK-APPS`, served by Cloudflare project `mkuzapps`). Keep that card when editing the site, and update the app's row in `MK-APPS/build.py` when platforms, versions or store links change.
- **SEO and share previews (done 2026-11-26):** keep the OG + Twitter tags with an absolute 1200x630 image under 300 KB, canonical, favicon.ico + 192/512 icons + 180 px touch icon, web manifest, robots.txt, sitemap.xml and SoftwareApplication JSON-LD. When replacing a share image, give it a new file name so WhatsApp refreshes its cache.
- **Store badges only for what is really live.** Re-check the App Store / Play page before adding a badge.
- **Mohamad merges pull requests himself** (Claude Code's auto mode on the Mac blocks `gh pr merge`).

---
_Last updated 2026-12-03. Update this file with every change to the app._
