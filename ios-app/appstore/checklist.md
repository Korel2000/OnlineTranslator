# Submission checklist (do in this order)

1. **Apple Developer Program** (99 USD/year): developer.apple.com/programs. Sign in yourself; never share the password.
2. **App Store Connect > Users and Access > Integrations > App Store Connect API > Keys**: create a key with role *App Manager*.
   Note the Key ID and Issuer ID, download the `.p8` once.
3. **GitHub repo Settings > Secrets and variables > Actions**: add secrets `APPLE_TEAM_ID`, `ASC_KEY_ID`, `ASC_ISSUER_ID`,
   `ASC_KEY_P8_BASE64` (see the top of `.github/workflows/ios-app-release.yml`).
4. **App Store Connect > Apps > + > New App**: platform iOS, name OnlineTranslator, primary language English (U.S.),
   bundle ID `com.omri.translator` (it appears after the first signed build registers it; if it does not, create the App IDs
   `com.omri.translator` and `com.omri.translator.share` and the App Group `group.com.omri.translator` in developer.apple.com > Identifiers),
   SKU any text.
5. (Recommended) set up the official translation server: `ios-app/server/README.md`.
6. GitHub > Actions > "iOS app - release to App Store Connect (signed)" > Run workflow. Wait for the upload; the build appears in TestFlight after processing (10-30 min).
7. Test the build with TestFlight on your phone: Pictures (Photos and Camera), Text, the Share extension, both interface languages.
8. In App Store Connect fill in the page with `metadata-en.md` / `metadata-he.md`, App Privacy answers, age rating, pricing (Free), upload screenshots
   (6.9" or 6.7" iPhone is required; iPad 13" only if the app is offered on iPad), choose the build, and press *Add for Review* then *Submit*.
9. Review takes about 1-2 days. If it is rejected, send me the message from Apple and I will fix it.
