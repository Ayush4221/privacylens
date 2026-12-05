# 02 · Architecture

## Is "Flutter + simple Express backend" enough?
Yes, with one adjustment: **the Express app also hosts the Flutter web build**, so a single Cloud Run service gives judges one public URL (app + API, same origin, no CORS). The backend stays tiny: one route that validates, calls Gemini, applies rules and returns JSON.

Why Express: tiny backend (three runtime deps), static serving is one line (`express.static("public")`), and the Dockerfile is simpler (`tsc` build, `node dist/server.js`).

Trade-offs to know:
- Two codebases in two hours is tight. Keep the backend to one route and do the Flutter UI as three screens.
- ML Kit does **not** run on Flutter web. Web uses Tesseract.js (text only); photo and QR boxes on web are drawn by the user with the "add box" tool. Android is the primary demo; web is the public URL.
- First Gradle build on the train can take many minutes and needs the network. Pre-warm caches the day before.

## Data flow

```
┌──────────────────────── Phone / browser (Flutter) ────────────────────────┐
│ 1. Pick image (synthetic)                                                 │
│ 2. On-device detection                                                    │
│      Android: ML Kit text recognition + face detection + barcode scanning │
│      Web:     Tesseract.js (JS interop) + manual boxes                    │
│ 3. Local classifier → fields[] = {id, type, box, confidence}              │
│      (values stay in memory, never serialised to the network)             │
│ 4. POST /api/decide  { documentType, fields:[{id,type}], purpose, lang }  │──┐
│                                                                           │  │
│ 7. Review screen (toggle keep / mask / remove)                            │  │
│ 8. Redact pixels + mask last 4 + watermark → re-encode PNG (no EXIF)      │  │
│ 9. Save / share safe copy                                                 │  │
└───────────────────────────────────────────────────────────────────────────┘  │
                                                                               │
┌──────────── Cloud Run: Express ────────────┐                                 │
│ POST /api/decide                           │◀────────────────────────────────┘
│  a. Zod schema validation                  │
│  b. No-PII gate (reject digits, PAN-like,  │
│     emails, long strings)                  │──▶ Gemini API (structured JSON)
│  c. Gemini call with response schema       │◀── decisions[]
│  d. Rules check (reference/redaction-      │
│     rules.json) → final decisions + notes  │
│  e. Respond; log only method/path/status/  │
│     latencyMs, never bodies                │
│ GET /api/health                            │
│ express.static("public") → Flutter web     │
│  build; SPA fallback to index.html         │
└────────────────────────────────────────────┘
```

## Components

### Flutter app (`app/`)
| Module | Responsibility |
|---|---|
| `screens/home_screen.dart` | Pick image, pick recipient preset or type custom purpose, pick language |
| `screens/review_screen.dart` | Image with coloured boxes (green keep, amber mask, red remove), list of decisions with reasons, toggles, "add box" |
| `screens/result_screen.dart` | Safe copy preview, save/share, "compare with another recipient" (stretch) |
| `services/field_detector.dart` | Interface; `MlKitFieldDetector` (Android/iOS) and `WebFieldDetector` (Tesseract.js) via conditional import |
| `services/field_classifier.dart` | Regex + keyword rules mapping OCR lines to field types (see below) |
| `services/decision_api.dart` | Calls `/api/decide`; builds payload with **ids and types only** |
| `services/redactor.dart` | Uses `image` package: fill rects, draw masked text, watermark, encode PNG |
| `models/` | `DetectedField` (id, type, box, value — value is local-only, excluded from `toJson`), `Decision` |

### Field classifier (on device)
| Type | Detection |
|---|---|
| `id_number_aadhaar` | `\b\d{4}\s?\d{4}\s?\d{4}\b` |
| `id_number_pan` | `\b[A-Z]{5}\d{4}[A-Z]\b` |
| `date_of_birth` | Date pattern near "DOB", "Date of Birth", "जन्म" |
| `gender` | "Male", "Female", "पुरुष", "महिला" |
| `name` | Line after "Name" label, or first capitalised line under header (best effort; user can fix) |
| `address` | Lines after "Address" / "पत्ता"; 6-digit PIN code |
| `phone` | `\b[6-9]\d{9}\b` |
| `email` | email regex |
| `account_number` | 9–18 digits near "A/c", "Account" |
| `ifsc` | `\b[A-Z]{4}0[A-Z0-9]{6}\b` |
| `balance_amount` | ₹ / Rs amounts near "Balance" |
| `salary_amount` | ₹ / Rs amounts near "Net Pay", "Gross" |
| `photo` | ML Kit face detection box (expand 30%) |
| `qr_code` | ML Kit barcode box |
| `other_text` | Anything else (default: keep, low priority) |

`documentType` is guessed locally: `id_card` if an Aadhaar/PAN pattern is found, `bank_statement` if IFSC/balance, `payslip` if salary keywords, else `unknown`.

### Express backend (`server/`)
Express 4/5 + TypeScript. Dev: `tsx watch`. Production: `tsc` → `node dist/server.js`. Runtime deps: `express`, `zod`, `@google/genai`. Dev deps: `typescript`, `tsx`, `@types/express`, `@types/node`, `vitest`.

```
server/
├── package.json         scripts: dev=tsx watch src/server.ts, build=tsc, start=node dist/server.js, test
├── tsconfig.json        strict, outDir dist, resolveJsonModule true
├── Dockerfile           node:22-alpine, multi-stage (install, tsc build, prod deps only), node dist/server.js, PORT default 8080
├── src/server.ts        app setup (see below), listens on process.env.PORT
├── src/routes/decide.ts POST /api/decide
├── src/routes/health.ts GET /api/health
├── src/lib/schema.ts, pii-gate.ts, gemini.ts, rules.ts, fallback.ts, redaction-rules.json
└── public/              Flutter web build copied here
```

| File | Responsibility |
|---|---|
| `src/server.ts` | Create app, `app.disable("x-powered-by")`, `express.json({ limit: "10kb" })`, logging middleware (method, path, status, latencyMs only), mount routes, `express.static("public")`, SPA fallback to `index.html` for non-`/api` GET routes, final error middleware, optional dev CORS when `ALLOW_DEV_CORS=true` (default off) |
| `src/routes/decide.ts` | Zod parse → 400; PII gate → 422; Gemini, else rules fallback; `fillMissing` → `applyHardLimits` → watermark → respond |
| `src/routes/health.ts` | `{ ok: true }` for Cloud Run checks |
| `src/lib/schema.ts` | Zod request/response schemas (see `03-api-contract.md`) |
| `src/lib/pii-gate.ts` | Rejects payloads with any digit run ≥ 4, PAN/email patterns, purpose > 200 chars |
| `src/lib/gemini.ts` | `@google/genai` client, model from `GEMINI_MODEL` env, response schema, 8 s timeout |
| `src/lib/rules.ts` | Applies `redaction-rules.json`; returns adjustments as notes |
| `src/lib/fallback.ts` | If Gemini fails or times out, return rules-only decisions with `source: "rules"` so the demo never dies |
| `Dockerfile` | Multi-stage Node build for Cloud Run |

Error handling: malformed JSON → 400 `{ "error": "invalid_request" }`; any other unhandled error → 500 `{ "error": "internal_error" }`. Neither echoes input.

## Privacy guarantees (say these in the demo)
1. Images and text values never leave the device. `DetectedField.toJson()` excludes `value` and `box`.
2. The server rejects any request that looks like it contains values (PII gate).
3. The server stores nothing and logs only method, path, status and latency (never request bodies).
4. Redaction is destructive: pixels are overwritten and the image is re-encoded, so EXIF and hidden layers are gone.
5. Custom purpose text is checked by the same gate, and the UI warns "don't type personal details here".

## Where Gemini adds value (technical depth, 30%)
- Reasoning about **purpose and recipient context**, including free-text custom purposes.
- **Structured output** with a response schema: per-field action + reason + localised reason.
- **Multilingual** explanations (Marathi, Hindi, English).
- Deterministic rules layered on top, so the model's judgment is checked, not blindly trusted.
- Multimodality happens on device (text + face + QR) by design, which is the privacy argument.
