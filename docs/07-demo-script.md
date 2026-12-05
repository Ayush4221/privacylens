# 07 · Demo script (≈3 minutes)

**Setup:** Phone mirrored to the laptop (scrcpy or Android Studio mirroring), public URL open in a second tab, sample ID ready.

## 0:00 – Hook (20 s)
"Last time you checked into a hotel, you probably WhatsApped a photo of your full Aadhaar. Date of birth, the full number, the QR code that encodes everything. The hotel needed your name and a reference number. That copy now lives on a front-desk phone forever."

## 0:20 – The twist (20 s)
"The obvious fix is 'let AI redact it'. But that means uploading your Aadhaar to an AI. PrivacyLens solves that: the AI decides what to share without ever seeing your data."

## 0:40 – Live flow (80 s)
1. Pick the sample ID. Choose **Hotel check-in**, language **Marathi**.
2. Point at the boxes appearing: "Text, face and QR are detected on the phone with ML Kit."
3. "Gemini receives only this" → show the request payload panel: field types and purpose, no values.
4. Decisions appear: name and photo kept, number masked to last 4, DOB, gender and QR removed, each with a Marathi reason.
5. Show a rule note: "Adjusted by safety rule: full Aadhaar never kept."
6. Generate the safe copy with the watermark. Save it.

## 2:00 – Same document, different recipient (25 s)
Switch to **Loan application**: PAN and DOB are now kept. "Minimisation depends on who you're sharing with. That's the reasoning Gemini does."

## 2:25 – Why it matters (25 s)
"India's DPDP Rules make data minimisation a core principle, and UIDAI is moving away from photocopies. PrivacyLens gives every person that protection before they hit send. Next: a fully on-device model, so even field types never leave the phone."

## Prepared answers
| Question | Answer |
|---|---|
| Isn't sending to Gemini a leak? | Only field types and purpose leave the device; the server rejects anything that looks like data and stores nothing. Billing-enabled project, so paid-tier data terms. |
| What if detection misses a field? | Rules check, mandatory review, manual "add box", final preview. |
| Why not just regex? | Regex finds fields; it can't reason about whether a landlord needs your DOB, or interpret "my CA for ITR filing". |
| Is the redaction reversible? | No; pixels are overwritten and the PNG is re-encoded, which also drops EXIF. |
| Legal? | Presets are defaults, not legal advice; the user can keep any field. |
