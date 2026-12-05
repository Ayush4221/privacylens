# 04 · Redaction rules

Machine-readable version: `reference/redaction-rules.json`. The server loads it at startup.

## How decisions are made
1. **Gemini proposes** keep / mask / remove for each field, using the purpose (preset or custom text) and document type.
2. **Hard limits apply** (cannot be overridden by Gemini, only by the user on the review screen):
   - Aadhaar number → never kept in full; `keep` becomes `mask`.
   - Account number → never kept in full; `keep` becomes `mask`.
   - QR code → always `remove`.
3. **Missing decisions** are filled from the preset's defaults.
4. Every override is returned in `ruleNotes` so the UI can show "Adjusted by safety rule".
5. **Fallback:** if Gemini fails or times out, the server returns preset defaults with `source: "rules"`; the UI shows a small "offline rules" badge.

## Actions on the device
| Action | What the redactor does |
|---|---|
| `keep` | Nothing |
| `mask` | Fill the box with a solid colour, then draw `XXXX XXXX 1234` (last 4 chars of the local value) inside it. If the value is unknown (manual box), behaves like `remove` |
| `remove` | Fill the box with solid black (expand box 4 px on each side) |

Then: draw the watermark strip along the bottom, encode as PNG. Re-encoding drops EXIF and any original metadata.

## Preset summary

| Field | Hotel | Rental | Loan | Job | Custom default |
|---|---|---|---|---|---|
| Name | keep | keep | keep | keep | keep |
| Photo | keep | keep | keep | keep | remove |
| Address | keep | keep | keep | keep | remove |
| Date of birth | remove | keep | keep | keep | remove |
| Gender | remove | remove | keep | keep | remove |
| Aadhaar number | mask | mask | mask | mask | mask |
| PAN | mask | mask | keep | keep | mask |
| QR code | remove | remove | remove | remove | remove |
| Phone | keep | keep | keep | keep | remove |
| Email | remove | keep | keep | keep | remove |
| Account number | remove | remove | mask | mask | remove |
| IFSC | remove | remove | keep | keep | remove |
| Balance | remove | remove | keep | remove | remove |
| Salary | remove | remove | keep | remove | remove |
| Other text | keep | keep | keep | keep | keep |

Custom purposes start strict (share little) and let Gemini argue for more.

These are reasonable defaults for a demo, not statements of what any business is legally entitled to. Some hotels may ask for date of birth to confirm a guest is an adult; the user can keep any field and the app explains the trade-off.
