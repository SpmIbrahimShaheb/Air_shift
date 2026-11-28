import crypto from 'node:crypto';

const METADATA_TOKEN_URL = 'http://metadata.google.internal/computeMetadata/v1/instance/service-accounts/default/token';
const APP_CHECK_JWKS_URL = 'https://firebaseappcheck.googleapis.com/v1/jwks';

export function createAdcTokenProvider({ fetchImpl = globalThis.fetch } = {}) {
  let cachedToken = null;
  let expiresAt = 0;

  return async function getAccessToken() {
    if (cachedToken && Date.now() < expiresAt) return cachedToken;
    const res = await fetchImpl(METADATA_TOKEN_URL, {
      headers: { 'Metadata-Flavor': 'Google' },
      signal: AbortSignal.timeout(3000),
    });
    if (!res.ok) throw new Error('ADC metadata token unavailable');
    const data = await res.json();
    if (typeof data?.access_token !== 'string' || !data.access_token) throw new Error('Malformed ADC token');
    cachedToken = data.access_token;
    expiresAt = Date.now() + Math.max(60, Number(data.expires_in || 300) - 60) * 1000;
    return cachedToken;
  };
}

export function createAppCheckVerifier({ fetchImpl = globalThis.fetch, projectNumber = '' } = {}) {
  let jwksCache = null;
  let jwksExpiresAt = 0;
  let lastForceRefreshAt = 0;

  async function getKeys(force = false) {
    if (!force && jwksCache && Date.now() < jwksExpiresAt) return jwksCache;
    const res = await fetchImpl(APP_CHECK_JWKS_URL, { signal: AbortSignal.timeout(4000) });
    if (!res.ok) throw new Error('App Check JWKS fetch failed');
    const body = await res.json();
    jwksCache = Array.isArray(body?.keys) ? body.keys : [];
    jwksExpiresAt = Date.now() + 3600 * 1000;
    if (force) lastForceRefreshAt = Date.now();
    return jwksCache;
  }

  return async function verifyToken(token) {
    if (!token || typeof token !== 'string') return false;
    const parts = token.split('.');
    if (parts.length !== 3) return false;
    try {
      const header = JSON.parse(Buffer.from(parts[0], 'base64url').toString('utf8'));
      const payload = JSON.parse(Buffer.from(parts[1], 'base64url').toString('utf8'));
      const nowSec = Math.floor(Date.now() / 1000);
      if (header.alg !== 'RS256' || typeof header.kid !== 'string' || !header.kid) return false;
      if (typeof payload.exp !== 'number' || payload.exp <= nowSec) return false;
      if (typeof payload.nbf === 'number' && payload.nbf > nowSec + 60) return false;
      if (projectNumber) {
        if (payload.iss !== `https://firebaseappcheck.googleapis.com/${projectNumber}`) return false;
        const aud = Array.isArray(payload.aud) ? payload.aud : [payload.aud];
        if (!aud.includes(`projects/${projectNumber}`)) return false;
      }
      let keys = await getKeys();
      let jwk = keys.find((k) => k.kid === header.kid);
      if (!jwk && Date.now() - lastForceRefreshAt > 60 * 1000) {
        keys = await getKeys(true);
        jwk = keys.find((k) => k.kid === header.kid);
      }
      if (!jwk) return false;
      const keyObj = crypto.createPublicKey({ key: jwk, format: 'jwk' });
      return crypto.verify('RSA-SHA256', Buffer.from(`${parts[0]}.${parts[1]}`), keyObj, Buffer.from(parts[2], 'base64url'));
    } catch {
      return false;
    }
  };
}
