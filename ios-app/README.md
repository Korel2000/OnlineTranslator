# OnlineTranslator (App Store app)

Translates text inside pictures and screenshots (the text is recognised on the device with Apple Vision and replaced by its
translation), translates typed text, and adds a Share extension that works from any app.

* iOS 15.0 and later (iPhone and iPad), tested design for iOS 15 to the newest release. Built with SwiftUI + Vision.
* 31 target languages, Hebrew and English interface (follows the device language).
* The Xcode project is generated from `project.yml` with XcodeGen (`brew install xcodegen && xcodegen generate`).

## Build
`.github/workflows/ios-app.yml` (in the repository root) builds an unsigned `.ipa` on every push (file `ios-app/built/OnlineTranslator-unsigned.ipa`).

## Publish on the App Store
Follow `appstore/checklist.md` (step by step). Texts for the store page: `appstore/metadata-en.md` and `appstore/metadata-he.md`.
Signing is automatic (App Store Connect API key), see `.github/workflows/ios-app-release.yml`. That workflow was not run yet.
Never share your Apple password or keys with anyone; add them only in the GitHub secrets page.

### Translation service
By default the app uses a public web endpoint. For a long-lived release use the official API through your own small server:
`server/README.md` (Cloudflare Worker + Google Cloud Translation, about 15 minutes). The app then uses the server first and the public endpoint only as a fallback.

### Features
Pictures (on-device text recognition, translated text drawn over the picture), Text (auto-detect or chosen source language, swap, listen,
copy, share, long texts, recent translations kept on the device), Share extension, 31 languages, Hebrew and English interface.

### App Privacy answers (App Store Connect)
* Data collected: "Other user content" (text sent for translation), not linked to the user, not used for tracking, purpose: app functionality.
* No tracking, no accounts, no ads, no analytics.
