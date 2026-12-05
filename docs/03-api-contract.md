# 03 · API contract

Base URL: the Cloud Run service URL. Same origin as the Flutter web build.

## POST /api/decide

### Request
```json
{
  "documentType": "id_card",
  "purpose": { "preset": "hotel_checkin", "customText": null },
  "language": "mr",
  "fields": [
    { "id": "f1", "type": "name" },
    { "id": "f2", "type": "date_of_birth" },
    { "id": "f3", "type": "gender" },
    { "id": "f4", "type": "id_number_aadhaar" },
    { "id": "f5", "type": "address" },
    { "id": "f6", "type": "photo" },
    { "id": "f7", "type": "qr_code" }
  ]
}
```

| Field | Type | Rules |
|---|---|---|
| `documentType` | enum | `id_card` (several IDs), `aadhaar_card`, `pan_card`, `bank_statement`, `payslip`, `unknown` |
| `purpose.preset` | enum | `hotel_checkin`, `rental_agreement`, `loan_application`, `job_joining`, `custom` |
| `purpose.customText` | string \| null | Required when preset is `custom`; ≤ 200 chars; passes PII gate |
| `language` | enum | `en`, `mr`, `hi` |
| `fields` | array, 1–40 | `id` matches `^f\d{1,3}$`; `type` from the field-type enum in `02-architecture.md` |

Unknown keys are rejected (`.strict()`), so a client bug that adds `value` fails loudly.

### Response 200
```json
{
  "source": "gemini",
  "decisions": [
    { "id": "f1", "action": "keep",   "reason": "Staff match you to the booking",            "reasonLocal": "बुकिंगशी तुमची ओळख जुळवण्यासाठी" },
    { "id": "f4", "action": "mask",   "reason": "Last 4 digits are enough to reference the ID", "reasonLocal": "…" },
    { "id": "f7", "action": "remove", "reason": "The QR code encodes all your details",        "reasonLocal": "…" }
  ],
  "ruleNotes": [
    { "id": "f4", "note": "Full ID numbers are never kept; changed keep → mask" }
  ],
  "watermark": "For hotel check-in only · 05 Dec 2026 · Not valid for other use",
  "summary": "Share name, photo, address and the last 4 digits only."
}
```

| Field | Meaning |
|---|---|
| `source` | `gemini` or `rules` (fallback when Gemini fails/times out) |
| `decisions[].action` | `keep`, `mask` (show last 4 chars only), `remove` |
| `reasonLocal` | Same reason in `language`; equals `reason` when `language` is `en` |
| `ruleNotes` | Every place the rules layer overrode Gemini |
| `watermark` | Text the device stamps on the image (date in IST) |

Every input field id appears exactly once in `decisions`. The server fills any id Gemini skipped with the preset default.

### Errors
| Status | Body | When |
|---|---|---|
| 400 | `{ "error": "invalid_request", "details": [...] }` | Schema fails |
| 422 | `{ "error": "possible_personal_data" }` | PII gate trips (never echo the offending text) |
| 200 + `source: "rules"` | — | Gemini error or timeout (8 s) |

## GET /api/health
`{ "ok": true, "model": "<GEMINI_MODEL>" }`

## Environment variables
| Name | Purpose |
|---|---|
| `GEMINI_API_KEY` | From Google AI Studio, on a **billing-enabled** project (paid-tier data terms) |
| `GEMINI_MODEL` | Current fast Flash model id; check ai.google.dev/gemini-api/docs/models on build day |
| `PORT` | Set by Cloud Run |

Store `GEMINI_API_KEY` in Secret Manager or as a Cloud Run env var; never commit it, never ship it in the Flutter app.

## Decision extra: `visibleLast` (optional)
On a `mask` decision, `visibleLast` (integer 0-4, default 4) is how many trailing characters stay visible; the rest is blurred. The rules layer caps it per field type (`maxVisibleLast` in `reference/redaction-rules.json`). `0` hides the whole value.
