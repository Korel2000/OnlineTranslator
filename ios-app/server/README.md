# Translation server (official Google Cloud Translation API)

The app can translate through the public web endpoint, but for the App Store it is safer to use the **official API**.
This tiny Cloudflare Worker keeps your Google API key on the server, so the key is never inside the app.

Cost: Google Cloud Translation (Basic) has a free monthly quota (500,000 characters at the time of writing); check the current price list.

## Set up (once, about 15 minutes)
1. Google Cloud Console: create a project, enable **Cloud Translation API**, create an API key, and restrict it to that API.
   Add a budget alert so a surprise bill is impossible.
2. Cloudflare: create a free account, then Workers & Pages > Create > Worker. Paste the content of `worker.js`.
3. In the Worker's Settings > Variables add the secret `GOOGLE_API_KEY` (your key) and, optionally, the secret `APP_TOKEN` (any long random text).
4. Deploy. You get an address like `https://onlinetranslator-api.<you>.workers.dev`.
5. In the GitHub repository (Settings > Secrets and variables > Actions > Variables) add `OTR_TRANSLATE_ENDPOINT` with that address.
   If you set `APP_TOKEN`, add the same value as the secret `OTR_TRANSLATE_TOKEN`.
   (Never paste keys or tokens into a chat; add them only in these settings pages.)
6. Build again. The app then translates through your server and uses the public endpoint only as a fallback when the server is down.

## Test
```
curl -X POST "$ENDPOINT" -H "Content-Type: application/json" -d '{"q":["Hello world"],"target":"he"}'
```
should answer `{"translations":[{"text":"שלום עולם","detected":"en"}]}`.

## DeepL instead of Google
Keep the same request and answer format and call `https://api-free.deepl.com/v2/translate` in `worker.js` (DeepL has fewer languages).
