import http from 'node:http';
import { createAdcTokenProvider, createAppCheckVerifier } from './auth.js';

const PORT = Number(process.env.PORT || 8080);
const INJECTION_RE = /(ignore\s+(all\s+)?(previous|prior|above)\s+instructions|system\s*prompt|reveal\s+(your\s+)?(api\s*key|secret|instructions)|<\s*script|you\s+are\s+now|pretend\s+aqi\s+is)/i;
const UNIT_MAP = { MICROGRAMS_PER_CUBIC_METER: 'µg/m³', PARTS_PER_BILLION: 'ppb', PARTS_PER_MILLION: 'ppm', MILLIGRAMS_PER_CUBIC_METER: 'mg/m³' };

export function createRequestHandler({
  fetchImpl = globalThis.fetch, gcpProjectId = process.env.GCP_PROJECT_ID || '',
  gcpRegion = process.env.GCP_REGION || 'asia-south1', vertexModel = process.env.VERTEX_MODEL || 'gemini-2.5-flash',
  aqAuthMode = (process.env.AQ_AUTH_MODE || 'adc').toLowerCase(), airQualityApiKey = process.env.AIR_QUALITY_API_KEY || '',
  firebaseProjectNumber = process.env.FIREBASE_PROJECT_NUMBER || '', enforceAppCheck = process.env.APP_CHECK_ENFORCE === 'true',
  adcTokenProvider = createAdcTokenProvider({ fetchImpl }),
  appCheckVerifier = createAppCheckVerifier({ fetchImpl, projectNumber: firebaseProjectNumber }),
  allowedOrigins = (process.env.ALLOWED_ORIGINS || 'http://localhost:3000,http://localhost:8080').split(',').map((s) => s.trim()).filter(Boolean),
} = {}) {
  const aqCache = new Map(), rateBuckets = new Map();
  const headersFor = (origin, extra = {}) => ({
    'Content-Type': 'application/json; charset=utf-8', 'X-Content-Type-Options': 'nosniff', 'X-Frame-Options': 'DENY',
    'Referrer-Policy': 'no-referrer', 'Vary': 'Origin', 'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type, X-Firebase-AppCheck',
    ...(origin && allowedOrigins.includes(origin) ? { 'Access-Control-Allow-Origin': origin } : {}), ...extra,
  });

  function rateLimited(ip) {
    const now = Date.now();
    if (rateBuckets.size > 500) { for (const [k, v] of rateBuckets) { if (now - v.start > 60000) rateBuckets.delete(k); } }
    const b = rateBuckets.get(ip);
    if (!b || now - b.start > 60000) { rateBuckets.set(ip, { start: now, count: 1 }); return false; }
    return ++b.count > 30;
  }

  async function requireAppCheck(headers, origin) {
    if (!enforceAppCheck) return null;
    const token = headers?.['x-firebase-appcheck'] || headers?.['X-Firebase-AppCheck'] || '';
    return (await appCheckVerifier(String(token))) ? null : { status: 401, headers: headersFor(origin), body: { error: 'Missing or invalid App Check token.' } };
  }

  return async function handleRequest({ method = 'GET', url = '/', headers = {}, origin = '', ip = 'local', body = null }) {
    if (method === 'OPTIONS') return { status: 204, headers: headersFor(origin), body: {} };
    if (rateLimited(ip)) return { status: 429, headers: headersFor(origin), body: { error: 'Rate limit exceeded.' } };
    const reqUrl = new URL(url, 'http://localhost');

    if (method === 'GET' && reqUrl.pathname === '/health') {
      return { status: 200, headers: headersFor(origin), body: { status: 'ok', service: 'airshift-backend', aqAuthMode, appCheckEnforced: enforceAppCheck, vertexEnabled: Boolean(gcpProjectId) } };
    }

    if (method === 'GET' && reqUrl.pathname === '/v1/air') {
      const denied = await requireAppCheck(headers, origin);
      if (denied) return denied;
      const lat = Number(reqUrl.searchParams.get('lat')), lng = Number(reqUrl.searchParams.get('lng')), stdRaw = (reqUrl.searchParams.get('standard') || 'US_EPA').toUpperCase();
      const std = stdRaw === 'INDIAN_NAQI' || stdRaw === 'INDIANNAQI' ? 'INDIAN_NAQI' : (stdRaw === 'US_EPA' || stdRaw === 'USEPA' ? 'US_EPA' : null);
      if (!Number.isFinite(lat) || lat < -90 || lat > 90 || !Number.isFinite(lng) || lng < -180 || lng > 180) return { status: 400, headers: headersFor(origin), body: { error: 'Invalid latitude or longitude.' } };
      if (!std) return { status: 400, headers: headersFor(origin), body: { error: 'Unsupported AQI standard.' } };
      if (aqAuthMode === 'api_key' && !airQualityApiKey) return { status: 503, headers: headersFor(origin), body: { error: 'Air Quality service not configured.' } };
      if (aqAuthMode !== 'api_key' && !gcpProjectId) return { status: 503, headers: headersFor(origin), body: { error: 'GCP_PROJECT_ID not configured for ADC OAuth.' } };

      const cacheKey = `${lat.toFixed(2)},${lng.toFixed(2)},${std}`, cached = aqCache.get(cacheKey);
      if (cached && Date.now() - cached.ts < 300000) return { status: 200, headers: headersFor(origin, { 'Cache-Control': 'public, max-age=300' }), body: cached.data };
      if (aqCache.size > 300) aqCache.clear();
      try {
        const authH = aqAuthMode === 'api_key' ? { 'X-Goog-Api-Key': airQualityApiKey } : { Authorization: `Bearer ${await adcTokenProvider()}`, 'X-Goog-User-Project': gcpProjectId };
        const up = await fetchImpl('https://airquality.googleapis.com/v1/currentConditions:lookup', {
          method: 'POST', headers: { 'Content-Type': 'application/json', ...authH }, signal: AbortSignal.timeout(8000),
          body: JSON.stringify({ location: { latitude: lat, longitude: lng }, extraComputations: ['POLLUTANT_CONCENTRATION', 'LOCAL_AQI'], universalAqi: false }),
        });
        if (!up.ok) return { status: 502, headers: headersFor(origin), body: { error: 'Upstream air-quality error.' } };
        const norm = normalizeGoogleAq(await up.json(), std);
        if (!norm) return { status: 502, headers: headersFor(origin), body: { error: 'Malformed or mismatched upstream payload.' } };
        aqCache.set(cacheKey, { ts: Date.now(), data: norm });
        return { status: 200, headers: headersFor(origin, { 'Cache-Control': 'public, max-age=300' }), body: norm };
      } catch { return { status: 504, headers: headersFor(origin), body: { error: 'Air-quality provider timed out or failed.' } }; }
    }

    if (method === 'POST' && reqUrl.pathname === '/v1/ask') {
      const denied = await requireAppCheck(headers, origin);
      if (denied) return denied;
      const { prompt, mode, standard, context } = body || {};
      if (mode === 'child') return { status: 403, headers: headersFor(origin), body: { error: 'Unrestricted AI chat is disabled in child mode.' } };
      if (typeof prompt !== 'string' || !prompt.trim() || prompt.trim().length > 350) return { status: 400, headers: headersFor(origin), body: { error: 'Prompt must be 1 to 350 characters.' } };
      if (INJECTION_RE.test(prompt)) return { status: 400, headers: headersFor(origin), body: { error: 'Prompt rejected by safety policy.' } };
      const safeCtx = sanitizeContext(context);
      if (!safeCtx) return { status: 400, headers: headersFor(origin), body: { error: 'Validated environmental context is required.' } };
      if (!gcpProjectId) return { status: 200, headers: headersFor(origin, { 'Cache-Control': 'no-store' }), body: fallbackJson(safeCtx, standard) };
      try {
        const endpoint = `https://${gcpRegion}-aiplatform.googleapis.com/v1/projects/${encodeURIComponent(gcpProjectId)}/locations/${encodeURIComponent(gcpRegion)}/publishers/google/models/${encodeURIComponent(vertexModel)}:generateContent`;
        const up = await fetchImpl(endpoint, {
          method: 'POST', headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${await adcTokenProvider()}` }, signal: AbortSignal.timeout(9000),
          body: JSON.stringify({
            systemInstruction: { parts: [{ text: 'You are AirShift environmental assistant. Use ONLY the curated scientific context. Never invent readings or medical diagnoses. Return strict JSON with keys: verdict, directAnswer, suggestedAction, scientificExplanation, evidenceSource, limitations.' }] },
            contents: [{ role: 'user', parts: [{ text: `Curated context: ${JSON.stringify(safeCtx)}\nQuestion: ${prompt.trim()}` }] }],
            generationConfig: { responseMimeType: 'application/json', maxOutputTokens: 450, temperature: 0.2 },
          }),
        });
        if (!up.ok) return { status: 200, headers: headersFor(origin, { 'Cache-Control': 'no-store' }), body: fallbackJson(safeCtx, standard) };
        const parsed = JSON.parse((await up.json())?.candidates?.[0]?.content?.parts?.[0]?.text || 'null');
        return { status: 200, headers: headersFor(origin, { 'Cache-Control': 'no-store' }), body: validAiJson(parsed) ? parsed : fallbackJson(safeCtx, standard) };
      } catch { return { status: 200, headers: headersFor(origin, { 'Cache-Control': 'no-store' }), body: fallbackJson(safeCtx, standard) }; }
    }
    return { status: 404, headers: headersFor(origin), body: { error: 'Not found' } };
  };
}

function sanitizeContext(ctx) {
  if (!ctx || typeof ctx !== 'object' || typeof ctx.aqi !== 'number' || !Number.isFinite(ctx.aqi) || ctx.aqi < 0 || ctx.aqi > 500) return null;
  const cleanStr = (v, fb, max = 48) => (typeof v === 'string' && !INJECTION_RE.test(v) ? v.trim().slice(0, max) : fb);
  return {
    aqi: Math.round(ctx.aqi), city: cleanStr(ctx.city, 'your area'), dominantPollutant: cleanStr(ctx.dominantPollutant, 'PM2.5', 12),
    concentration: typeof ctx.concentration === 'number' && Number.isFinite(ctx.concentration) && ctx.concentration >= 0 ? ctx.concentration : null,
    unit: cleanStr(ctx.unit, 'µg/m³', 10), provenance: cleanStr(ctx.provenance, 'modeled', 16),
  };
}

export function normalizeGoogleAq(raw, standard) {
  if (!raw || !Array.isArray(raw.indexes) || !raw.indexes.length) return null;
  const idx = raw.indexes.find((i) => i.code === (standard === 'INDIAN_NAQI' ? 'ind_cpcb' : 'usa_epa'));
  if (!idx || typeof idx.aqi !== 'number' || idx.aqi < 0 || idx.aqi > 500) return null;
  const pollutants = (Array.isArray(raw.pollutants) ? raw.pollutants : []).flatMap((p) => {
    const val = p?.concentration?.value, unit = UNIT_MAP[p?.concentration?.units || 'MICROGRAMS_PER_CUBIC_METER'];
    return typeof p?.code === 'string' && typeof val === 'number' && val >= 0 && unit ? [{ code: p.code, value: val, unit, averagingPeriod: '1-hour modeled/observed' }] : [];
  });
  const pm25 = pollutants.find((p) => p.code === 'pm25')?.value;
  if (typeof pm25 !== 'number') return null;
  return {
    aqi: Math.round(idx.aqi), scale: standard, category: idx.category || 'Unknown', dominantPollutant: idx.dominantPollutant || 'pm25',
    pm25, unit: 'µg/m³', pollutants, source: 'Google Maps Air Quality API', attribution: 'Powered by Google Air Quality API',
    provenance: 'modeled', observationStatus: 'modeled', fetchedAt: raw.dateTime || new Date().toISOString(),
    uncertaintyNote: 'Provider model estimate; uncertainty percentage not reported by upstream endpoint.',
  };
}

const validAiJson = (o) => Boolean(o && ['verdict', 'directAnswer', 'suggestedAction', 'scientificExplanation', 'evidenceSource', 'limitations'].every((k) => typeof o[k] === 'string' && o[k].trim() && o[k].length <= 900 && !o[k].includes('<script')));
const fallbackJson = (c, std) => ({
  verdict: `AQI ${c.aqi} • Grounded Guidance`,
  directAnswer: `Current ${String(std).toLowerCase().includes('naqi') ? 'Indian NAQI' : 'US EPA AQI'} in ${c.city} is ${c.aqi}, led by ${c.dominantPollutant} (${c.concentration ?? 'N/A'} ${c.unit}).`,
  suggestedAction: 'Prefer midday convective dispersion windows for outdoor exercise and use indoor HEPA filtration when AQI exceeds 100.',
  scientificExplanation: 'Particulate accumulation typically peaks during cooler nocturnal and dusk thermal inversions.',
  evidenceSource: `Station context (${c.provenance})`, limitations: 'Fallback guidance returned because live Vertex AI Gemini generation was unavailable. Not medical advice.',
});

export function createApp(opts) {
  const handle = createRequestHandler(opts);
  const s = http.createServer((req, res) => {
    let size = 0, aborted = false; const chunks = [];
    req.on('data', (c) => { if ((size += c.length) > 8192) { aborted = true; res.writeHead(413, { 'Content-Type': 'application/json' }); res.end('{"error":"Payload too large"}'); req.destroy(); } else chunks.push(c); });
    req.on('end', async () => {
      if (aborted) return;
      let body = null;
      if (chunks.length) { try { body = JSON.parse(Buffer.concat(chunks).toString('utf8')); } catch { res.writeHead(400, { 'Content-Type': 'application/json' }); return res.end('{"error":"Invalid JSON"}'); } }
      const fwd = String(req.headers['x-forwarded-for'] || '').split(',')[0].trim();
      const out = await handle({ method: req.method, url: req.url, headers: req.headers, origin: req.headers.origin || '', ip: fwd || req.socket?.remoteAddress || 'unknown', body });
      res.writeHead(out.status, out.headers); res.end(JSON.stringify(out.body));
    });
  });
  s.requestTimeout = 12000;
  return s;
}

if (process.argv[1] && import.meta.url.endsWith(process.argv[1].replace(/\\/g, '/'))) {
  createApp().listen(PORT, () => console.log(`AirShift Cloud Run API listening on :${PORT}`));
}
