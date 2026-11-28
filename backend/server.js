import http from 'node:http';
import { createAdcTokenProvider, createAppCheckVerifier } from './auth.js';

const PORT = Number(process.env.PORT || 8080);
const INJECTION_RE = /(ignore\s+(all\s+)?(previous|prior|above)\s+instructions|system\s*prompt|reveal\s+(your\s+)?(api\s*key|secret|instructions)|<\s*script|you\s+are\s+now|pretend\s+aqi\s+is)/i;
const UNIT_MAP = { MICROGRAMS_PER_CUBIC_METER: 'µg/m³', PARTS_PER_BILLION: 'ppb', PARTS_PER_MILLION: 'ppm', MILLIGRAMS_PER_CUBIC_METER: 'mg/m³' };

export function createRequestHandler({
  fetchImpl = globalThis.fetch, gcpProjectId = process.env.GCP_PROJECT_ID || '',
  gcpRegion = process.env.GCP_REGION || 'asia-south1', vertexModel = process.env.VERTEX_MODEL || 'gemini-3.5-flash',
  aqAuthMode = (process.env.AQ_AUTH_MODE || 'adc').toLowerCase(), airQualityApiKey = process.env.AIR_QUALITY_API_KEY || '',
  firebaseProjectNumber = process.env.FIREBASE_PROJECT_NUMBER || '', enforceAppCheck = process.env.APP_CHECK_ENFORCE === 'true',
  adcTokenProvider = createAdcTokenProvider({ fetchImpl }),
  appCheckVerifier = createAppCheckVerifier({ fetchImpl, projectNumber: firebaseProjectNumber }),
  allowedOrigins = (process.env.ALLOWED_ORIGINS || 'http://localhost:3000,http://localhost:8080').split(',').map((s) => s.trim()).filter(Boolean),
} = {}) {
  const aqCache = new Map(), geoCache = new Map(), rateBuckets = new Map();
  const isAllowedOrigin = (o) => o && allowedOrigins.some((p) => (p.includes('*') ? new RegExp(`^${p.replace(/[.+?^${}()|[\]\\]/g, '\\$&').replace(/\*/g, '[a-z0-9-]+')}$`).test(o) : p === o));
  const headersFor = (origin, extra = {}) => ({
    'Content-Type': 'application/json; charset=utf-8', 'X-Content-Type-Options': 'nosniff', 'X-Frame-Options': 'DENY',
    'Referrer-Policy': 'no-referrer', 'Vary': 'Origin', 'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type, X-Firebase-AppCheck',
    ...(isAllowedOrigin(origin) ? { 'Access-Control-Allow-Origin': origin } : {}), ...extra,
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
    const valid = await appCheckVerifier(String(token));
    if (valid) return null;
    console.warn(JSON.stringify({ event: 'app_check_rejected', hasToken: Boolean(token) }));
    return { status: 401, headers: headersFor(origin), body: { error: 'Missing or invalid App Check token.' } };
  }

  return async function handleRequest({ method = 'GET', url = '/', headers = {}, origin = '', ip = 'local', body = null }) {
    if (method === 'OPTIONS') return { status: 204, headers: headersFor(origin), body: {} };
    if (rateLimited(ip)) return { status: 429, headers: headersFor(origin), body: { error: 'Rate limit exceeded.' } };
    const reqUrl = new URL(url, 'http://localhost');

    if (method === 'GET' && reqUrl.pathname === '/health') {
      return { status: 200, headers: headersFor(origin), body: { status: 'ok', service: 'airshift-backend', aqAuthMode, appCheckEnforced: enforceAppCheck, vertexEnabled: Boolean(gcpProjectId), vertexModel } };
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
        const startIso = new Date(Date.now() + 3600000).toISOString();
        const endIso = new Date(Date.now() + 12 * 3600000).toISOString();
        const [curRes, fcRes] = await Promise.allSettled([
          fetchImpl('https://airquality.googleapis.com/v1/currentConditions:lookup', {
            method: 'POST', headers: { 'Content-Type': 'application/json', ...authH }, signal: AbortSignal.timeout(8000),
            body: JSON.stringify({ location: { latitude: lat, longitude: lng }, extraComputations: ['POLLUTANT_CONCENTRATION', 'LOCAL_AQI'], universalAqi: false }),
          }),
          fetchImpl('https://airquality.googleapis.com/v1/forecast:lookup', {
            method: 'POST', headers: { 'Content-Type': 'application/json', ...authH }, signal: AbortSignal.timeout(6000),
            body: JSON.stringify({ location: { latitude: lat, longitude: lng }, period: { startTime: startIso, endTime: endIso }, extraComputations: ['POLLUTANT_CONCENTRATION', 'LOCAL_AQI'], universalAqi: false, pageSize: 8 }),
          }),
        ]);
        if (curRes.status !== 'fulfilled') throw curRes.reason;
        const up = curRes.value;
        if (!up.ok) {
          console.warn(JSON.stringify({ event: 'aq_upstream_error', status: up.status }));
          return { status: 502, headers: headersFor(origin), body: { error: 'Upstream air-quality error.', upstreamStatus: up.status } };
        }
        const curJson = await up.json();
        const norm = normalizeGoogleAq(curJson, std, { allowScaleConversion: true });
        if (!norm) return { status: 502, headers: headersFor(origin), body: { error: 'Malformed or mismatched upstream payload.' } };
        let hourly = [];
        if (fcRes.status === 'fulfilled' && fcRes.value.ok) {
          try {
            hourly = normalizeHourlyForecast(await fcRes.value.json(), std);
          } catch { hourly = []; }
        }
        const payload = { ...norm, hourly };
        aqCache.set(cacheKey, { ts: Date.now(), data: payload });
        return { status: 200, headers: headersFor(origin, { 'Cache-Control': 'public, max-age=300' }), body: payload };
      } catch { return { status: 504, headers: headersFor(origin), body: { error: 'Air-quality provider timed out or failed.' } }; }
    }

    if (method === 'GET' && reqUrl.pathname === '/v1/locations') {
      const denied = await requireAppCheck(headers, origin);
      if (denied) return denied;
      const q = (reqUrl.searchParams.get('q') || '').trim();
      if (q.length < 2 || q.length > 80 || INJECTION_RE.test(q)) {
        return { status: 400, headers: headersFor(origin), body: { error: 'Query must be 2 to 80 characters.' } };
      }
      const key = q.toLowerCase(), hit = geoCache.get(key);
      if (hit && Date.now() - hit.ts < 3600000) return { status: 200, headers: headersFor(origin, { 'Cache-Control': 'public, max-age=3600' }), body: { results: hit.data } };
      if (geoCache.size > 200) geoCache.clear();
      try {
        const up = await fetchImpl(`https://geocoding-api.open-meteo.com/v1/search?name=${encodeURIComponent(q)}&count=6&language=en&format=json`, { signal: AbortSignal.timeout(5000) });
        if (!up.ok) return { status: 502, headers: headersFor(origin), body: { error: 'Location search unavailable.' } };
        const raw = await up.json();
        const results = (Array.isArray(raw?.results) ? raw.results : [])
          .filter((r) => typeof r?.name === 'string' && typeof r?.latitude === 'number' && typeof r?.longitude === 'number')
          .map((r) => ({
            id: `loc_${r.id ?? `${r.latitude.toFixed(2)}_${r.longitude.toFixed(2)}`}`,
            name: [r.name, r.admin1].filter(Boolean).join(', '),
            city: r.name,
            country: r.country || '',
            countryCode: r.country_code || '',
            latitude: r.latitude,
            longitude: r.longitude,
            defaultStandard: r.country_code === 'IN' ? 'indianNaqi' : 'usEpa',
          }));
        geoCache.set(key, { ts: Date.now(), data: results });
        return { status: 200, headers: headersFor(origin, { 'Cache-Control': 'public, max-age=3600' }), body: { results } };
      } catch {
        return { status: 504, headers: headersFor(origin), body: { error: 'Location search timed out.' } };
      }
    }

    if (method === 'POST' && reqUrl.pathname === '/v1/ask') {
      const denied = await requireAppCheck(headers, origin);
      if (denied) return denied;
      const { prompt, mode, standard, language, isPreset, context } = body || {};
      const cleanMode = mode === 'child' || mode === 'scientific' ? mode : 'everyday';
      if (cleanMode === 'child' && isPreset !== true) return { status: 403, headers: headersFor(origin), body: { error: 'Unrestricted AI chat is disabled in child mode.' } };
      if (typeof prompt !== 'string' || !prompt.trim() || prompt.trim().length > 350) return { status: 400, headers: headersFor(origin), body: { error: 'Prompt must be 1 to 350 characters.' } };
      if (INJECTION_RE.test(prompt)) return { status: 400, headers: headersFor(origin), body: { error: 'Prompt rejected by safety policy.' } };
      const safeCtx = sanitizeContext(context, standard, cleanMode);
      if (!safeCtx) return { status: 400, headers: headersFor(origin), body: { error: 'Validated environmental context is required.' } };
      if (!gcpProjectId) return { status: 200, headers: headersFor(origin, { 'Cache-Control': 'no-store' }), body: fallbackJson(safeCtx, standard) };
      const modeRule = cleanMode === 'child'
        ? 'Tone: child-safe and friendly, plain words focused on safe play and parent-guided care.'
        : (cleanMode === 'scientific'
            ? 'Tone: scientific and precise, referencing concentration units, averaging periods, boundary-layer mixing, and limitations.'
            : 'Tone: everyday practical guidance, concise and actionable.');
      const langRule = language === 'hi' ? 'Language: reply in Hindi (Devanagari script) for all values while keeping JSON keys in English.' : 'Language: reply in English.';
      try {
        const endpoint = `https://${gcpRegion}-aiplatform.googleapis.com/v1/projects/${encodeURIComponent(gcpProjectId)}/locations/${encodeURIComponent(gcpRegion)}/publishers/google/models/${encodeURIComponent(vertexModel)}:generateContent`;
        const up = await fetchImpl(endpoint, {
          method: 'POST', headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${await adcTokenProvider()}` }, signal: AbortSignal.timeout(12000),
          body: JSON.stringify({
            systemInstruction: {
              parts: [{
                text: `You are AirShift environmental assistant. Use ONLY the curated telemetry in context and never invent readings or medical diagnoses. Strictly answer ONLY questions about air quality, pollutants, atmospheric dispersion, outdoor timing, home ventilation, filtration, or commute exposure. If the user asks an unrelated off-topic question (coding, math, trivia, stories, general chat, jokes), set verdict to "Out of Scope", politely explain AirShift only answers air-quality questions for the active location, and set suggestedAction to an example AQI question. ${modeRule} ${langRule} Return strict JSON with keys: verdict, directAnswer, suggestedAction, scientificExplanation, evidenceSource, limitations.`,
              }],
            },
            contents: [{ role: 'user', parts: [{ text: `Curated context: ${JSON.stringify(safeCtx)}\nQuestion: ${prompt.trim()}` }] }],
            generationConfig: { responseMimeType: 'application/json', maxOutputTokens: 1200, temperature: 0.2, thinkingConfig: { thinkingBudget: 0 } },
          }),
        });
        if (!up.ok) {
          console.warn(JSON.stringify({ event: 'vertex_error', status: up.status, model: vertexModel }));
          return { status: 502, headers: headersFor(origin, { 'Cache-Control': 'no-store' }), body: { error: 'Live Vertex AI Gemini generation failed.', retryable: true, upstreamStatus: up.status } };
        }
        const parsed = JSON.parse((await up.json())?.candidates?.[0]?.content?.parts?.[0]?.text || 'null');
        if (!validAiJson(parsed)) {
          console.warn(JSON.stringify({ event: 'vertex_invalid_json', model: vertexModel }));
          return { status: 502, headers: headersFor(origin, { 'Cache-Control': 'no-store' }), body: { error: 'Vertex AI returned an invalid response structure.', retryable: true } };
        }
        return { status: 200, headers: headersFor(origin, { 'Cache-Control': 'no-store' }), body: { ...parsed, isFallback: false, model: vertexModel } };
      } catch {
        return { status: 502, headers: headersFor(origin, { 'Cache-Control': 'no-store' }), body: { error: 'Vertex AI Gemini request timed out or failed.', retryable: true } };
      }
    }
    return { status: 404, headers: headersFor(origin), body: { error: 'Not found' } };
  };
}

function sanitizeContext(ctx, standard = 'usEpa', mode = 'everyday') {
  if (!ctx || typeof ctx !== 'object' || typeof ctx.aqi !== 'number' || !Number.isFinite(ctx.aqi) || ctx.aqi < 0 || ctx.aqi > 500) return null;
  const cleanStr = (v, fb, max = 64) => (typeof v === 'string' && !INJECTION_RE.test(v) ? v.trim().slice(0, max) : fb);
  return {
    aqi: Math.round(ctx.aqi), city: cleanStr(ctx.city, 'your area'), dominantPollutant: cleanStr(ctx.dominantPollutant, 'PM2.5', 12),
    concentration: typeof ctx.concentration === 'number' && Number.isFinite(ctx.concentration) && ctx.concentration >= 0 ? ctx.concentration : null,
    unit: cleanStr(ctx.unit, 'µg/m³', 10), provenance: cleanStr(ctx.provenance, 'modeled', 16),
    standard: cleanStr(String(standard || 'usEpa'), 'usEpa', 16),
    mode,
    hourlySummary: cleanStr(ctx.hourlySummary, '', 140),
  };
}

const EPA_PM25_BP = [[0, 9.0, 0, 50], [9.1, 35.4, 51, 100], [35.5, 55.4, 101, 150], [55.5, 125.4, 151, 200], [125.5, 225.4, 201, 300], [225.5, 325.4, 301, 500]];
const NAQI_PM25_BP = [[0, 30.0, 0, 50], [30.1, 60.0, 51, 100], [60.1, 90.0, 101, 200], [90.1, 120.0, 201, 300], [120.1, 250.0, 301, 400], [250.1, 380.0, 401, 500]];

function derivePm25Aqi(pm25, standard) {
  if (typeof pm25 !== 'number' || !Number.isFinite(pm25) || pm25 < 0) return null;
  const c = Math.floor(pm25 * 10 + 1e-9) / 10;
  for (const [bLo, bHi, iLo, iHi] of (standard === 'INDIAN_NAQI' ? NAQI_PM25_BP : EPA_PM25_BP)) {
    if (c <= bHi) return Math.max(0, Math.min(500, Math.round(((iHi - iLo) / (bHi - bLo)) * (c - bLo) + iLo)));
  }
  return 500;
}

export function normalizeGoogleAq(raw, standard, { allowScaleConversion = false } = {}) {
  if (!raw || !Array.isArray(raw.indexes) || !raw.indexes.length) return null;
  const targetCode = standard === 'INDIAN_NAQI' ? 'ind_cpcb' : 'usa_epa';
  const idx = raw.indexes.find((i) => i.code === targetCode);
  const pollutants = (Array.isArray(raw.pollutants) ? raw.pollutants : []).flatMap((p) => {
    const val = p?.concentration?.value, unit = UNIT_MAP[p?.concentration?.units || 'MICROGRAMS_PER_CUBIC_METER'];
    return typeof p?.code === 'string' && typeof val === 'number' && val >= 0 && unit ? [{ code: p.code, value: val, unit, averagingPeriod: '1-hour modeled/observed' }] : [];
  });
  const pm25 = pollutants.find((p) => p.code === 'pm25')?.value;
  if (typeof pm25 !== 'number') return null;

  let aqi = idx?.aqi, category = idx?.category || 'Unknown', dominant = idx?.dominantPollutant || 'pm25', scaleConverted = false;
  if (!idx) {
    if (!allowScaleConversion) return null;
    aqi = derivePm25Aqi(pm25, standard);
    scaleConverted = true;
    category = 'PM2.5 Scale Conversion';
    dominant = 'pm25';
  }
  if (typeof aqi !== 'number' || aqi < 0 || aqi > 500) return null;

  return {
    aqi: Math.round(aqi), scale: standard, scaleConverted, category, dominantPollutant: dominant,
    pm25, unit: 'µg/m³', pollutants, source: 'Google Maps Air Quality API', attribution: 'Powered by Google Air Quality API',
    provenance: 'modeled', observationStatus: 'modeled', fetchedAt: raw.dateTime || new Date().toISOString(),
    uncertaintyNote: scaleConverted
      ? `Converted from upstream PM2.5 (${pm25.toFixed(1)} µg/m³) into ${standard} because local scale returned only regional index.`
      : 'Provider model estimate; uncertainty percentage not reported by upstream endpoint.',
  };
}

export function normalizeHourlyForecast(raw, standard) {
  if (!raw || !Array.isArray(raw.hourlyForecasts)) return [];
  return raw.hourlyForecasts.flatMap((slot) => {
    const norm = normalizeGoogleAq(slot, standard, { allowScaleConversion: true });
    const dt = slot?.dateTime ? new Date(slot.dateTime) : null;
    if (!norm || !dt || Number.isNaN(dt.getTime())) return [];
    const hour = dt.getUTCHours();
    const label = `${String(hour % 12 || 12).padStart(2, '0')} ${hour >= 12 ? 'PM' : 'AM'} UTC`;
    return [{ dateTime: dt.toISOString(), hour, timeLabel: label, aqi: norm.aqi, pm25: norm.pm25, dominantPollutant: norm.dominantPollutant }];
  });
}

const validAiJson = (o) => Boolean(o && ['verdict', 'directAnswer', 'suggestedAction', 'scientificExplanation', 'evidenceSource', 'limitations'].every((k) => typeof o[k] === 'string' && o[k].trim() && o[k].length <= 1500 && !o[k].includes('<script')));
const fallbackJson = (c, std) => ({
  verdict: `AQI ${c.aqi} • Grounded Guidance`,
  directAnswer: `Current ${String(std).toLowerCase().includes('naqi') ? 'Indian NAQI' : 'US EPA AQI'} in ${c.city} is ${c.aqi}, led by ${c.dominantPollutant} (${c.concentration ?? 'N/A'} ${c.unit}).`,
  suggestedAction: 'Prefer midday convective dispersion windows for outdoor exercise and use indoor HEPA filtration when AQI exceeds 100.',
  scientificExplanation: 'Particulate accumulation typically peaks during cooler nocturnal and dusk thermal inversions.',
  evidenceSource: `Station context (${c.provenance})`, limitations: 'Fallback guidance returned because live Vertex AI Gemini generation was unavailable. Not medical advice.',
  isFallback: true,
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
