# PrivacyLens

PrivacyLens creates a watermarked copy of a document for a specific recipient. Pick a hotel check-in, rental agreement, loan application, job joining, or custom purpose. Review what Gemini recommends sharing, change any decision, and export a PNG with the redactions applied to the pixels.

## What Gemini sees

The review screen shows the exact JSON sent to the Express decision endpoint. Each detected field contributes only its `id` and `type`. The request also includes the guessed document type, language, and recipient purpose. Images, OCR values, face data, barcode values and box coordinates stay on the device. Avoid personal details in a custom purpose. The server rejects unknown keys and checks accepted strings for personal-data patterns before contacting Gemini.

```mermaid
flowchart TD
    A[Document on device] --> B[Local detection]
    B --> C[Express API]
    C --> D[Gemini decisions]
    D --> E[Preset and safety rules]
    C --> E
    E --> F[Review and edit on device]
    B --> F
    F --> G[Redacted PNG]
```

On Android, ML Kit detects Latin text, faces and barcodes. On web, Tesseract.js runs text recognition in a same-origin browser worker. The API uses localized preset rules when Gemini is unavailable, misconfigured, over its call budget or takes more than eight seconds. The review screen removes unclassified text by default and asks for confirmation before keeping a full Aadhaar number, account number, QR code or unclassified field. Check the full document before confirming the export.

## Run locally on Windows

Use Node.js 22+, Flutter 3.47 with Android and web support, and JDK 17 for Android. From the project root, open two PowerShell terminals.

**Terminal 1 · Express API**

```powershell
Set-Location .\server
npm.cmd install
if (-not (Test-Path .env)) { Copy-Item .env.example .env }
node --env-file=.env --import tsx --watch src/server.ts
```

`GET http://127.0.0.1:8080/api/health` reports the configured model. The example leaves Gemini settings empty and uses the rules fallback. For live Gemini, set both `GEMINI_API_KEY` and `GEMINI_MODEL` in `server/.env`, then restart the command. Choose a model with structured output enabled for your account. [Gemini model list](https://ai.google.dev/gemini-api/docs/models)

**Terminal 2 · Browser**

Stage the pinned OCR assets before starting Flutter. If the assets are missing, the browser can still use manual boxes.

```powershell
Push-Location .\app\ocr
try {
    npm.cmd install --ignore-scripts
    if ($LASTEXITCODE -ne 0) { throw 'OCR dependency resolution failed' }
    npm.cmd run stage
    if ($LASTEXITCODE -ne 0) { throw 'OCR asset staging failed' }
} finally { Pop-Location }
```

```powershell
Set-Location .\app
flutter pub get
if (-not (Test-Path .env)) { Copy-Item .env.example .env }
flutter run -d chrome --web-port 5173 --dart-define-from-file=.env
```

**Android**

Start from `app/` and copy `.env.example` to `.env` if needed. Set `API_BASE` in `app/.env` to `http://10.0.2.2:8080` for the Android emulator, `http://127.0.0.1:8080` over USB with `adb reverse tcp:8080 tcp:8080`, or a deployed HTTPS URL. Debug builds permit HTTP on those local hosts.

```powershell
flutter devices
flutter run -d <android-device-id> --dart-define-from-file=.env
```

## Test the main flow

1. Choose **Try a sample → Identity card**, select **Hotel check-in** and **मराठी**, then analyse.
2. Check that the review shows Marathi reasons. Aadhaar should be masked or removed, and the QR code removed after it is marked. Web users must add photo and QR boxes manually.
3. Open **What Gemini sees** and confirm every field contains only `id` and `type`.
4. Create a safe copy. Inspect the actual PNG for redacted pixels, the remaining permitted characters and the recipient watermark. Save to the Android gallery or download in the browser.
5. Choose **Try another recipient** and check that the original image is still selected.

```powershell
# server/
npm.cmd test
npm.cmd run build

# app/
flutter analyze
flutter test
```

## Deploy to Cloud Run

Stage the OCR assets as described above. Build the web app from `app/` without `API_BASE` so it can call the API on the same origin. Serve the web renderer from the same origin as well.

```powershell
Push-Location .\app
try {
    flutter pub get
    if ($LASTEXITCODE -ne 0) { throw 'Flutter dependency resolution failed' }
    flutter build web --release --base-href / --no-web-resources-cdn
    if ($LASTEXITCODE -ne 0) { throw 'Flutter web build failed' }
} finally { Pop-Location }
Copy-Item -Path .\app\build\web\* -Destination .\server\public -Recurse -Force
```

Select a billing-enabled Google Cloud project. Enable Cloud Run, Cloud Build, Artifact Registry and Secret Manager. Add the Gemini API key as `gemini-api-key` in Secret Manager, then grant the Cloud Run runtime service account access to that secret. Source deployment uses `server/Dockerfile`. [Cloud Run source deployment](https://docs.cloud.google.com/run/docs/deploying-source-code)

```powershell
Set-Location .\server
gcloud run deploy privacylens --source . --region asia-south1 --allow-unauthenticated --max-instances 2 --concurrency 8 `
    --set-secrets GEMINI_API_KEY=gemini-api-key:latest `
    --set-env-vars "GEMINI_MODEL=$env:GEMINI_MODEL"
```

Use the returned service URL for both the web app and `/api/health`. The web build replaces `server/public/index.html` for deployment. Commit the source and the placeholder index rather than the generated bundle.

| Setting | Where | Purpose |
| --- | --- | --- |
| `GEMINI_API_KEY` | Server | Gemini credential from Secret Manager or the local environment |
| `GEMINI_MODEL` | Server | Gemini model name. Without it, rules are used and `/api/health` reports `null`. |
| `PORT` | Server | HTTP port. Defaults to `8080`. |
| `ALLOW_DEV_CORS` | Server | Set to `true` for a browser dev server on a loopback host. Disabled in production. |
| `API_BASE` | Flutter build define | API origin for Android and split local web development. Leave it empty for same-origin web. |

## Demo limits

- Use the bundled synthetic documents. The presets are for the demo and do not establish legal requirements.
- OCR can miss or misclassify a field. Inspect the full image and add or correct boxes before exporting.
- The browser loads the OCR engine and English model from the application server. Manual boxes work if OCR cannot load. Browser face and QR detection are manual.
- Custom-purpose input rejects common identifier patterns. Use generic recipient descriptions because free-text screening cannot identify every name or address.
- The public service limits Gemini to four simultaneous calls and 60 starts per minute per instance. Extra requests use rules. A customer release also needs deployment, dependency and device verification.
- A mask with no usable value, or with too little room for the suffix, still covers the field. The export always overwrites the pixels.

See the [API contract](docs/03-api-contract.md), [redaction rules](docs/04-redaction-rules.md), and [demo script](docs/07-demo-script.md).
