# 09 · Tech reference

Check versions on build day; pin whatever resolves in the pre-warmed cache.

## Flutter packages
| Package | Use | Platforms |
|---|---|---|
| `image_picker` | Pick from gallery / camera | Android, web |
| `google_mlkit_text_recognition` | On-device OCR (Latin + Devanagari scripts) | Android/iOS only |
| `google_mlkit_face_detection` | Photo box | Android/iOS only |
| `google_mlkit_barcode_scanning` | QR box | Android/iOS only |
| `image` | Decode, fill rects, draw text, encode PNG (pure Dart, works on web) | all |
| `http` | Call `/api/decide` | all |
| `share_plus` | Share safe copy | Android, web |
| `gal` or `image_gallery_saver_plus` | Save to gallery (Android) | Android |
| `flutter_tts` (stretch) | Read reasons aloud | Android, web |

Web OCR: load Tesseract.js from `web/index.html` and call it through `dart:js_interop` in `web_field_detector.dart`. Use a conditional import (`if (dart.library.js_interop)`) so ML Kit isn't compiled for web.

ML Kit gotchas:
- Devanagari recognition needs `TextRecognitionScript.devanagiri` (note the package's spelling); run Latin first for the demo.
- Use `InputImage.fromFilePath`; bounding boxes are in image pixel coordinates, which is exactly what the redactor needs.
- Android `minSdkVersion` 21+ (raise if the plugin asks).

Redactor gotchas (`image` package):
- `fillRect(img, x1:, y1:, x2:, y2:, color: ColorRgb8(0,0,0))`
- `drawString(img, text, font: arial24, x:, y:)` — built-in bitmap fonts are Latin only, so the watermark stays English.
- Decode → modify → `encodePng`. Do it in `compute()` to keep UI smooth on big images; downscale to max 1600 px first.

## Express backend
| Package | Use |
|---|---|
| `express` | HTTP server, JSON body parsing, static serving of the Flutter web build |
| `@google/genai` | Gemini API (`new GoogleGenAI({ apiKey })`, `ai.models.generateContent({ model, contents, config: { systemInstruction, responseMimeType: "application/json", responseSchema } })`) |
| `zod` | Request/response validation |

Dev deps: `typescript`, `tsx`, `@types/express`, `@types/node`, `vitest`. Dev: `tsx watch src/server.ts`. Prod: `tsc` then `node dist/server.js` (`PORT` default 8080).

- Serve Flutter web from `server/public/` (`flutter build web --base-href /`) with `express.static("public")`, plus a fallback that sends `index.html` for non-`/api` GET routes. API routes live under `/api`, so no clash.
- Same origin on Cloud Run, so no CORS in production. For local Flutter dev set `ALLOW_DEV_CORS=true` (default off).
- Body limit `express.json({ limit: "10kb" })`; `app.disable("x-powered-by")`; final error middleware returns `{ "error": "internal_error" }`.
- Gemini call timeout: wrap in `Promise.race` with 8 s → rules fallback.

## Cloud Run
```bash
# from server/
gcloud run deploy privacylens \
  --source . \
  --region asia-south1 \
  --allow-unauthenticated \
  --set-secrets GEMINI_API_KEY=gemini-api-key:latest \
  --set-env-vars GEMINI_MODEL=<current-flash-model-id>
```
`--source .` uses the Dockerfile in the folder via Cloud Build. Grant the Cloud Run service account `Secret Manager Secret Accessor` on the secret.

## Docs to keep open (download for offline where possible)
- Gemini API models list: https://ai.google.dev/gemini-api/docs/models
- Gemini structured output: https://ai.google.dev/gemini-api/docs/structured-output
- Google Gen AI JS SDK: https://github.com/googleapis/js-genai
- Gemini API terms (paid vs unpaid data use): https://ai.google.dev/gemini-api/terms
- Cloud Run deploy from source: https://cloud.google.com/run/docs/deploying-source-code
- Express docs: https://expressjs.com/
- ML Kit Flutter plugins: https://github.com/flutter-ml/google_ml_kit_flutter
- Flutter JS interop: https://dart.dev/interop/js-interop
- Tesseract.js: https://github.com/naptha/tesseract.js
- `image` package: https://pub.dev/packages/image
