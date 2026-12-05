# AGENTS.md — context for coding agents

Read this first, then `docs/02-architecture.md`, `docs/03-api-contract.md`, `docs/04-redaction-rules.md`, `reference/redaction-rules.json` and `reference/gemini-system-prompt.md`.

## Project
PrivacyLens: a Flutter app + Express API that produces a minimised, watermarked copy of an ID/financial document for a specific recipient. Gemini decides keep/mask/remove from **field types and purpose only**.

## Non-negotiables
1. **No document values or images ever go over the network.** `DetectedField.toJson()` must emit only `id` and `type`. Add a unit test for this.
2. The server's PII gate rejects payloads with digit runs ≥ 4, PAN-like strings, emails, or unknown keys. Never echo rejected input; never log request bodies.
3. `GEMINI_API_KEY` lives only on the server (Secret Manager / env). Never in Flutter code or the repo.
4. Gemini model id comes from `GEMINI_MODEL`; do not hardcode.
5. Hard limits in `reference/redaction-rules.json` always win over Gemini.
6. Redaction overwrites pixels and re-encodes PNG. No overlays.
7. Synthetic sample documents only.
8. If Gemini fails or exceeds 8 s, return preset defaults with `source: "rules"`.

## Layout
```
privacylens/
├── app/        Flutter (Android primary, web for the public URL)
├── server/     Express + TypeScript (src/server.ts, src/routes, src/lib), Dockerfile, serves Flutter web from public/
├── docs/       specs (read-only for agents unless asked)
└── reference/  rules JSON, Gemini prompt, sample-document guide
```

## Conventions
- TypeScript strict; Zod schemas in `server/src/lib/schema.ts` are the single source of truth for the contract.
- Server deps stay minimal: `express`, `zod`, `@google/genai` (dev: `typescript`, `tsx`, `@types/express`, `@types/node`, `vitest`). Run with `tsx` in dev, `tsc` build + `node dist/server.js` in prod.
- Logging: tiny middleware, method + path + status + latencyMs only. Never log request bodies. `app.disable("x-powered-by")`.
- Errors: final error middleware returns `{ "error": "internal_error" }` (500), never echoes input. Malformed JSON returns 400 `{ "error": "invalid_request" }`.
- CORS: none in production (same origin). Optional dev-only allowance via `ALLOW_DEV_CORS=true` (default off).
- Dart: null-safe, `flutter analyze` clean, small widgets, no state-management library beyond `ChangeNotifier`/`setState`.
- Keep it demo-ready at every step: build → run → commit.
- Region `asia-south1`; service name `privacylens`.

## Definition of done
- `GET /api/health` and `POST /api/decide` work on the public Cloud Run URL (Express `server/` built with `tsc`, running from the Dockerfile).
- Android: sample ID → coloured boxes → decisions with Marathi reasons → safe copy saved.
- Web at the same URL: sample ID → (Tesseract OCR or manual boxes) → decisions → safe copy download.
- README has run, deploy and privacy sections; repo is public; no secrets committed.
