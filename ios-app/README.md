# OnlineTranslator (App Store app)

Translates text inside pictures and screenshots (the text is recognised on the device with Apple Vision and replaced by its
translation), translates typed text, and adds a Share extension that works from any app.

* iOS 15.0 and later (iPhone and iPad), tested design for iOS 15 to the newest release. Built with SwiftUI + Vision.
* 31 target languages, Hebrew and English interface (follows the device language).
* The Xcode project is generated from `project.yml` with XcodeGen (`brew install xcodegen && xcodegen generate`).

## Build
`.github/workflows/ios-app.yml` (in the repository root) builds an unsigned `.ipa` on every push (file `ios-app/built/OnlineTranslator-unsigned.ipa`).

## Publish on the App Store
You need your own Apple Developer account (99 USD/year). Never share its password with anyone.
1. developer.apple.com: create the App IDs `com.omri.translator` and `com.omri.translator.share`, and the App Group `group.com.omri.translator` (add it to both IDs).
2. appstoreconnect.apple.com: create the app (name, bundle id `com.omri.translator`), fill in the privacy answers (see below) and the privacy policy URL.
3. Either open the project on a Mac in Xcode (Product > Archive > Distribute), or add the secrets listed at the top of
   `.github/workflows/ios-app-release.yml` to this repository and run that workflow (uploads to TestFlight). The workflow was not tested.
4. Add screenshots (6.7" iPhone and 12.9" iPad) and submit for review.

### App Privacy answers (App Store Connect)
* Data collected: "Other user content" (text sent for translation), not linked to the user, not used for tracking, purpose: app functionality.
* No tracking, no accounts, no ads, no analytics.

### Review risk
The translation engine calls Google's public web translation endpoint (`translate.googleapis.com`), which is not an official, contracted API.
Apple does not check this, but Google may throttle or block it. For a long-lived release switch `TranslationEngine.swift` to the official
Google Cloud Translation or DeepL API with your own key (kept on a server, never in the app).
