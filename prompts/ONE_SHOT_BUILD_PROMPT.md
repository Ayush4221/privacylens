# One-shot build prompt

**Use on Sat 5 Dec, after the train departs.** Paste everything below the line into the coding agent inside **Antigravity** (the event requires Google AI Studio or Antigravity). The workspace must contain this `privacylens/` folder with `docs/`, `reference/` and `AGENTS.md`.

---

You are building **PrivacyLens** for a 2-hour hackathon that is already running. Work fast, keep the app working after every step, and prefer simple, boring code.

## 0. Read first (do not skip)
Read `AGENTS.md`, `docs/02-architecture.md`, `docs/03-api-contract.md`, `docs/04-redaction-rules.md`, `reference/redaction-rules.json`, `reference/gemini-system-prompt.md`. These are the spec. Follow the non-negotiables in `AGENTS.md` exactly. If anything here conflicts with those files, the files win.

## 1. What to build
A Flutter app (`app/`, Android + web) and an Express + TypeScript backend (`server/`) deployed as **one** Google Cloud Run service that serves both the API and the Flutter web build.

The user picks a document image, picks a recipient (Hotel check-in, Rental agreement, Loan application, Job joining, or Custom text) and a language (English, Marathi, Hindi). The app detects fields **on the device**, sends **only field ids + types + purpose** to `/api/decide`, shows Gemini's keep/mask/remove decisions with reasons, lets the user toggle them, then burns the redactions into the image, adds a watermark and saves/shares the result.

## 2. Build order (stop and verify at each checkpoint)

### Step A — Backend (`server/`), target 25 min
1. Scaffold: `mkdir server && cd server && npm init -y && npm i express zod @google/genai && npm i -D typescript tsx @types/express @types/node vitest`. Only these packages (no helmet, no cors package unless you implement the optional dev CORS by hand). `package.json` scripts: `dev` = `tsx watch src/server.ts`, `build` = `tsc`, `start` = `node dist/server.js`, `test` = `vitest run`. `tsconfig.json`: `strict`, `outDir: "dist"`, `rootDir: "src"`, `resolveJsonModule: true`, `esModuleInterop: true`, CommonJS output.
2. `src/lib/schema.ts`: Zod schemas exactly as in `docs/03-api-contract.md` (`.strict()` objects, enums, 1–40 fields, id regex `^f\d{1,3}$`).
3. `src/lib/pii-gate.ts`: reject if any string anywhere in the body contains `\d{4,}`, a PAN pattern `[A-Z]{5}\d{4}[A-Z]`, an email, or if `customText` > 200 chars. Return 422 `{error:"possible_personal_data"}`; never echo input.
4. `src/lib/rules.ts`: load `reference/redaction-rules.json` (copy it to `server/src/lib/redaction-rules.json` and `import` it). Functions: `defaultsFor(preset, fields)`, `applyHardLimits(decisions)` returning `{decisions, ruleNotes}`, `fillMissing(decisions, fields, preset)`. `src/lib/fallback.ts`: rules-only decisions with `source:"rules"`.
5. `src/lib/gemini.ts`: `GoogleGenAI({apiKey: process.env.GEMINI_API_KEY})`, model `process.env.GEMINI_MODEL`, system instruction = the prompt text from `reference/gemini-system-prompt.md` (inline it as a constant), `responseMimeType: "application/json"`, `responseSchema` as given there. User content = JSON of the validated request. 8-second timeout via `Promise.race`. Parse and validate the response with Zod; on any failure throw.
6. `src/routes/decide.ts`: `POST /api/decide`. Flow: Zod parse (400 on fail) → PII gate (422) → Gemini (on error/timeout: preset defaults with `source:"rules"`) → `fillMissing` → `applyHardLimits` → build watermark `For <preset label or "custom use"> only · <DD Mon YYYY in Asia/Kolkata> · Not valid for other use` → respond per contract.
7. `src/routes/health.ts`: `GET /api/health` → `{ ok: true, model: process.env.GEMINI_MODEL }`.
8. `src/server.ts`: create the app; `app.disable("x-powered-by")`; `express.json({limit:"10kb"})`; a tiny logging middleware that logs only method, path, status and `latencyMs` (never bodies); optional dev CORS only when `ALLOW_DEV_CORS=true` (default off, none in production); mount the two routes; `express.static("public")`; SPA fallback sending `public/index.html` for any non-`/api` GET; final error middleware returning 500 `{error:"internal_error"}` and never echoing input, with malformed JSON (body-parser error) returning 400 `{error:"invalid_request"}`; `listen(process.env.PORT ?? 8080)`. Put a placeholder `public/index.html` that says "PrivacyLens API is running" for now.
9. `Dockerfile`: multi-stage (`node:22-alpine`): install deps, `tsc` build, prod deps only (`npm ci --omit=dev`) plus `dist/` and `public/`, run `node dist/server.js` on `PORT` (default 8080). Add `.dockerignore` (`node_modules`, `dist`, `.env*`).
10. Tiny tests (vitest): PII gate rejects `"1234"` and a PAN-like string; hard limits turn Aadhaar `keep` → `mask` and QR `keep` → `remove`; fallback returns one decision per field.

**Checkpoint A:** `GEMINI_API_KEY=… GEMINI_MODEL=… npm run dev` (listens on `PORT`, default 8080), then
```bash
curl -s localhost:8080/api/decide -H 'content-type: application/json' -d '{"documentType":"id_card","purpose":{"preset":"hotel_checkin","customText":null},"language":"mr","fields":[{"id":"f1","type":"name"},{"id":"f2","type":"date_of_birth"},{"id":"f3","type":"gender"},{"id":"f4","type":"id_number_aadhaar"},{"id":"f5","type":"address"},{"id":"f6","type":"photo"},{"id":"f7","type":"qr_code"}]}'
```
must return 7 decisions with Marathi `reasonLocal`, Aadhaar masked, QR removed.

### Step B — Deploy backend, target 10 min
From `server/`:
```bash
gcloud run deploy privacylens --source . --region asia-south1 --allow-unauthenticated \
  --set-secrets GEMINI_API_KEY=gemini-api-key:latest \
  --set-env-vars GEMINI_MODEL=$GEMINI_MODEL
```
**Checkpoint B:** `/api/health` works on the public URL. Print the URL.

### Step C — Flutter Android flow (`app/`), target 45 min
1. `flutter create --org in.privacylens --platforms android,web app`. Add packages from `docs/09-tech-reference.md`. Set `minSdkVersion` as the ML Kit plugins require.
2. `lib/config.dart`: `const apiBase = String.fromEnvironment('API_BASE', defaultValue: '');` (empty means same origin on web).
3. `lib/models/detected_field.dart`: `id`, `type`, `Rect box`, `String? value` (local only). `toJson()` returns **only** `{id, type}`. Add `test/detected_field_test.dart` asserting the JSON has exactly those two keys.
4. `lib/models/decision.dart`, `lib/models/decide_response.dart`.
5. `lib/services/field_detector.dart`: abstract `Future<List<DetectedField>> detect(String path, Uint8List bytes)`; conditional import picks `mlkit_field_detector.dart` (mobile) or `web_field_detector.dart` (web).
6. `mlkit_field_detector.dart`: run text recognition (Latin), face detection, barcode scanning; convert results to `DetectedField`s with ids `f1..fn`; text lines go through the classifier; faces → `photo` (box expanded 30%); barcodes → `qr_code`.
7. `lib/services/field_classifier.dart`: regex/keyword rules from the table in `docs/02-architecture.md`; merge consecutive address lines into one field; also returns a `documentType` guess.
8. `lib/services/decision_api.dart`: POST to `$apiBase/api/decide`; show the exact outgoing JSON in a collapsible "What Gemini sees" panel on the review screen (this is a key demo moment).
9. Screens:
   - `HomeScreen`: pick image (gallery/camera), recipient chips + custom text field with hint "Describe the recipient — no personal details", language segmented control, "Analyse" button.
   - `ReviewScreen`: image with boxes coloured by action (green keep, amber mask, red remove; tap a box to cycle), list of decisions with `reasonLocal` (and `reason` small), "Adjusted by safety rule" chips from `ruleNotes`, `source:"rules"` badge if fallback, "Add box" mode (drag to draw a manual box, default `remove`), summary line, "Create safe copy" button.
   - `ResultScreen`: preview, watermark text, Save (gallery) and Share buttons, "Try another recipient" button that returns to Home with the same image.
10. `lib/services/redactor.dart` (run in `compute`): decode, downscale to max 1600 px (scale boxes too), for `remove` fill box (padded 4 px) black, for `mask` fill box dark grey then draw `XXXX XXXX` + last 4 chars of the local value in white (if no value, treat as remove), draw a bottom watermark strip with the server's watermark text, `encodePng`.
11. Simple, clean Material 3 UI, seed colour teal, large tap targets. App title "PrivacyLens".

**Checkpoint C:** On the Android phone with the synthetic sample ID and Hotel + Marathi: boxes appear, decisions show, safe copy saves with masked number and watermark. Run `flutter analyze` and the unit test.

### Step D — Flutter web on the same Cloud Run URL, target 20 min
1. `web/index.html`: load Tesseract.js from jsDelivr. `web_field_detector.dart`: call Tesseract via `dart:js_interop` (`createWorker('eng')`, `recognize(blobUrl)`, read `data.lines` with `bbox`), run the same classifier. No face/QR detection on web: add a visible hint "Draw boxes over the photo and QR code" and make "Add box" prominent.
2. If Tesseract interop isn't working within 10 minutes, ship web with manual boxes only plus a field-type picker for each box, and say so in the README.
3. `flutter build web --release --base-href /`, copy `build/web/*` into `server/public/` (replace the placeholder; Express serves it via `express.static("public")`), redeploy with the same command as Step B.

**Checkpoint D:** The public URL loads the app; the full flow works on a sample image in a desktop browser; save triggers a PNG download.

### Step E — Finish, target 10 min
1. `README.md` at repo root: one-paragraph pitch, the "What Gemini sees" privacy explanation, architecture diagram (ASCII from `docs/02-architecture.md`), run locally, deploy, env vars, limitations (synthetic docs only, presets aren't legal advice, web has no face/QR detection).
2. `.gitignore` covers `.env*`, `build/`, `node_modules/`, `dist/`. Search the repo for the API key before pushing.
3. Commit and push to the public GitHub repo.
4. Print: public URL, repo URL, and a list of anything not finished.

## 3. Constraints
- Only add a library if it saves time right now. No database, no auth, no analytics.
- Never send `value`, `box`, image bytes or OCR text to the server. Never put the API key in the app.
- Don't hardcode the Gemini model id; read `GEMINI_MODEL`.
- If a step is taking twice its target, choose the simpler fallback described and move on. Keep a running list of shortcuts taken.
- Train internet is patchy: avoid steps that need large downloads; reuse cached packages; if a network call fails, retry once, then continue with what works.
