// Cloudflare Worker: a small server between the app and Google Cloud Translation (official API).
// The Google API key lives here as a secret and never ships inside the app.
//
// Secrets / variables (Cloudflare dashboard > Workers > Settings > Variables):
//   GOOGLE_API_KEY  (secret, required)  key with only "Cloud Translation API" enabled
//   APP_TOKEN       (secret, optional)  if set, the app must send the same value in the X-App-Token header
//
// Request:  POST  { "q": ["text", ...], "target": "he", "source": "en" (optional) }
// Answer:   { "translations": [ { "text": "...", "detected": "en" } ] }

const CODE = /^[A-Za-z]{2,3}(-[A-Za-z0-9]{2,8})?$/;

function reply(body, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });
}

export default {
  async fetch(request, env) {
    if (request.method !== "POST") return reply({ ok: true });
    if (!env.GOOGLE_API_KEY) return reply({ error: "server is not configured" }, 500);
    if (env.APP_TOKEN && request.headers.get("X-App-Token") !== env.APP_TOKEN) return reply({ error: "unauthorized" }, 401);

    let body;
    try { body = await request.json(); } catch (e) { return reply({ error: "bad json" }, 400); }

    const q = Array.isArray(body.q) ? body.q.map(String) : [];
    const target = String(body.target || "");
    if (q.length === 0 || q.length > 50 || !CODE.test(target)) return reply({ error: "bad request" }, 400);
    if (q.reduce((n, s) => n + s.length, 0) > 20000) return reply({ error: "too long" }, 413);

    const params = { q, target, format: "text" };
    if (body.source && CODE.test(String(body.source))) params.source = String(body.source);

    const upstream = await fetch("https://translation.googleapis.com/language/translate/v2?key=" + encodeURIComponent(env.GOOGLE_API_KEY), {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(params),
    });
    if (!upstream.ok) return reply({ error: "upstream " + upstream.status }, 502);

    const data = await upstream.json();
    const items = ((data.data && data.data.translations) || []).map((t) => ({
      text: t.translatedText,
      detected: t.detectedSourceLanguage || null,
    }));
    return reply({ translations: items });
  },
};
