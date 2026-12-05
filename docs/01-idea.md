# 01 · Idea

## Problem
People send full ID cards, bank statements and payslips to hotels, landlords, loan agents and HR, even though each needs only a few fields. These copies circulate on WhatsApp, through staff and vendors, with no deletion policy. Every extra field shared is extra exposure for fraud and identity misuse.

## Who it's for
- **Primary:** Anyone in India who shares ID or financial documents over WhatsApp or email: travellers checking into hotels, tenants, loan applicants, new joiners.
- **Secondary:** Low-literacy and elderly users who don't know what is safe to hide, helped by plain-language reasons (Marathi, Hindi, English).

## Why now
- **DPDP Rules (notified Nov 2025):** Data minimisation is a core principle.
- **UIDAI direction:** Moving away from Aadhaar photocopies towards sharing the minimum information.

## The core insight
To decide what a hotel needs, an AI does not need *your* Aadhaar. It only needs to know the document *contains* a name, date of birth, ID number, address, photo and QR code. So PrivacyLens sends Gemini **field types plus purpose**, never values or images.

> Most AI privacy tools ask you to trust the AI with your data. PrivacyLens doesn't need to. The model only ever sees what kind of fields your document has, never what's in them.

## User flow
1. Pick or capture a document (synthetic in the demo).
2. Pick a recipient: Hotel check-in · Rental agreement · Loan application · Job joining · Custom ("describe who it's for").
3. On-device: OCR, face and QR detection find fields and their boxes; a local classifier labels each field's type.
4. Gemini receives only `{documentType, fieldTypes[], purpose}` and returns keep / mask / remove per field, with a reason in the chosen language.
5. Rules check adjusts unsafe suggestions (e.g. never keep a full Aadhaar number).
6. User reviews decisions and can toggle any field.
7. Device burns redactions into pixels, re-encodes (strips EXIF), adds a watermark: *For hotel check-in only · 5 Dec 2026 · Not valid for other use*.
8. Share or save the safe copy.

## Hotel check-in example

| Field | Decision | Reason |
|---|---|---|
| Name, photo | Keep | Staff match you to the booking |
| Address | Keep | Usually recorded in the guest register |
| ID number | Mask to last 4 | Enough to reference, not to misuse |
| DOB, gender, QR | Remove | Not needed for a stay; the QR encodes everything |

## MVP scope (2-hour build)
- One synthetic document image at a time (gallery pick or camera)
- Four presets + custom purpose
- Gemini decisions with reasons (English + Marathi/Hindi toggle)
- Rules check on the server
- Review screen with toggles
- Real pixel redaction, watermark, save/share
- One Cloud Run service, no database, no logging of payloads

## Out of scope
- Checking whether a document is genuine
- Legal advice on what a business may collect (presets are defaults the user can override)
- Aadhaar QR / e-KYC flows, auto-sending to WhatsApp
- Multi-page PDFs, video, live camera stream
- Real personal data anywhere

## Stretch goals (only if MVP is done)
1. Read decisions aloud (Flutter TTS) in Marathi/Hindi.
2. "Compare recipients" screen: same document, two safe copies side by side.
3. Share-sheet entry point on Android.

## Future scope (pitch only)
On-device model (Gemma) for zero cloud calls · more document types · face blurring for the photo field · a business-side checker that compares what a company collects against what it needs.

## Risks and mitigations
| Risk | Mitigation |
|---|---|
| A missed field leaks data | Rules check, mandatory review, final preview, "add box" manual tool |
| OCR misreads | User toggles any field; manual boxes |
| Judges ask "isn't sending to AI a leak?" | That's the point: only field types leave the device; backend has a no-PII gate |
| Lower multimodality score | On-device multimodal (text + face + QR), Gemini reasoning + multilingual explanations, structured output |
| Flutter build slow/offline on train | Pre-warm Gradle and pub caches the day before (see build plan) |
