# AirShift — Urban Air Quality Assistant

AirShift is a Material Design 3 Flutter application and keyless Google Cloud Run backend built from the Google Stitch **Atmospheric Intelligence** design system (project `5051635306881992135`).

## Security & Architecture
- **Keyless Cloud Run Auth ([backend/auth.js](backend/auth.js), [backend/server.js](backend/server.js))**:
  - Uses Cloud Run Workload Identity / Application Default Credentials (metadata server OAuth 2.0 Bearer tokens) — **zero private keys or AI Studio keys in code or environment files**.
  - `GET /health`: Service health & auth-mode telemetry (no secrets).
  - `GET /v1/air`: Calls Google Air Quality API via OAuth 2.0 Bearer + `X-Goog-User-Project` (or runtime `AIR_QUALITY_API_KEY` from Secret Manager only if `AQ_AUTH_MODE=api_key`). Caches transiently in memory (`<= 5 min`, well below Google's 1-hour limit).
  - `POST /v1/ask`: Calls **Vertex AI Gemini** (`aiplatform.googleapis.com`) via ADC Bearer token using curated summary context only (no raw provider dump), strict JSON validation, and deterministic fallback.
  - **Firebase App Check**: Verifies `X-Firebase-AppCheck` RS256 JWTs against `firebaseappcheck.googleapis.com/v1/jwks` when `APP_CHECK_ENFORCE=true`, while allowing authorized local dev testing when `APP_CHECK_ENFORCE=false`.
- **Deterministic Local Planner ([lib/core/planner_engine.dart](lib/core/planner_engine.dart))**: Runs locally in Dart to avoid unnecessary server requests and persist preferences via `SharedPreferences`.

## Cloud Run & Firebase Console Setup (Manual)
Do not embed private secrets in Flutter or `.env.example`. After creating your dedicated AirShift GCP/Firebase project:
1. Enable `run.googleapis.com`, `airquality.googleapis.com`, `aiplatform.googleapis.com`, `firebaseappcheck.googleapis.com`, and (only if using API-key fallback) `secretmanager.googleapis.com`.
2. Create dedicated runtime service account `airshift-api-sa@<PROJECT_ID>.iam.gserviceaccount.com` with `roles/aiplatform.user` and `roles/serviceusage.serviceUsageConsumer` (plus `roles/secretmanager.secretAccessor` only if `AIR_QUALITY_API_KEY` is created).
3. Configure App Check (Play Integrity for Android, reCAPTCHA Enterprise/v3 for Web) and pass `--dart-define` public flags at build time:
```bash
flutter analyze --no-fatal-infos
flutter test
flutter build web --dart-define=AIRSHIFT_API_URL=https://<cloud-run-url>
```
