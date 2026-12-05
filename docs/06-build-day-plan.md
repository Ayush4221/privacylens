# 06 · Build-day plan

## Today (Fri 4 Dec): setup only, no app code
- [ ] **Confirm the seat** from the shortlist email today.
- [ ] Google Cloud project with billing on (paid-tier Gemini data terms); enable Cloud Run, Cloud Build, Artifact Registry, Secret Manager.
- [ ] `gcloud auth login`, `gcloud config set project <id>`, `gcloud config set run/region asia-south1`.
- [ ] Create a Gemini API key in AI Studio on that project; store it in Secret Manager as `gemini-api-key`.
- [ ] **Test Cloud Run deploy** (required by the organisers): deploy a hello-world Express app with a Dockerfile (a single `GET /` route listening on `PORT`, node:22-alpine), open the URL, then delete or keep it.
- [ ] Antigravity installed and signed in; open an empty `privacylens/` workspace containing these docs.
- [ ] Flutter: `flutter doctor` green for Android + web; enable USB debugging on the phone and check `flutter devices` lists it.
- [ ] **Pre-warm caches** so the train doesn't need big downloads: create a throwaway Flutter project, add the packages from `09-tech-reference.md`, run `flutter pub get`, `flutter build apk --debug` and `flutter build web` once, then delete the throwaway project. Same for Node: in a throwaway folder run `npm i express zod @google/genai` and `npm i -D typescript tsx @types/express @types/node vitest`. (Caches survive; your code doesn't exist yet.)
- [ ] Download `tesseract.min.js`, its worker and `eng` + `mar` + `hin` traineddata once and note where they are (or rely on the CDN on the day, which needs signal).
- [ ] Make the synthetic samples (`reference/sample-documents.md`); put them on laptop and phone.
- [ ] Public GitHub repo created, empty, cloned.
- [ ] Charge laptop, phone, power bank; pack USB cable and ID.

## On the train (11:00 → 1:00)
Total ≈ 120 min. If something slips, cut a stretch goal, never the deploy.

| Time | Goal | Done when |
|---|---|---|
| 11:00–11:05 | Paste `prompts/ONE_SHOT_BUILD_PROMPT.md` into the agent | Agent is scaffolding |
| 11:05–11:30 | Express backend: `/api/decide`, schema, PII gate, Gemini, rules, fallback | `curl` returns decisions for the hotel example |
| 11:30–11:45 | **First deploy** to Cloud Run (backend only) | `/api/health` works on the public URL |
| 11:30–12:15 | Flutter: home → detect → classify → call API → review screen (Android) | Boxes coloured on the sample ID on the phone |
| 12:15–12:35 | Redactor + watermark + save/share | Safe copy saved to gallery |
| 12:35–12:50 | Flutter web build with Tesseract + manual boxes, copy into `server/public`, redeploy | Public URL runs the full flow on a sample |
| 12:50–1:00 | Marathi toggle check, README, screenshots, push repo | Repo public, links work in incognito |
| 1:15–1:50 (lunch) | Paste writeup (`08`), submit form, optional 1-min screen recording | Submitted before 2:00 |

Rules of thumb:
- Deploy early, redeploy often. A deployed 70% beats a local 100%.
- If ML Kit fights you, use manual boxes plus OCR-only on Android too; the Gemini + redaction flow is the core.
- If Gemini is slow on train internet, the rules fallback keeps the demo alive. Say so honestly if it triggers.
- Commit every 20 minutes.

## Cut list (in order)
1. Compare-recipients screen
2. Read-aloud
3. Bank statement and payslip support (keep ID card only)
4. Web OCR (web becomes manual boxes only; Android shows the full on-device detection)
