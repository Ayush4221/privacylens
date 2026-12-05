# Synthetic sample documents

Never use a real ID, statement or payslip, in development or the demo. Make fake ones today (data, not code, so this is fine before 5 Dec).

## What to make
| File | Contents |
|---|---|
| `sample_id_card.png` | Header "GOVERNMENT OF INDIA (SAMPLE)", a stock or AI-generated face, Name, DOB, Gender, a 12-digit number in `XXXX XXXX XXXX` format, address with 6-digit PIN, a QR code (encode the text "SAMPLE"), big "SPECIMEN" diagonal text |
| `sample_bank_statement.png` | Bank name "Sample Bank", account holder, account number, IFSC, address, a few transactions, closing balance |
| `sample_payslip.png` | Company "Sample Corp", employee name, employee id, PAN-format string, gross pay, deductions, net pay |

## Rules
- Mark every sample "SPECIMEN / SAMPLE" clearly so it can't be mistaken for a real document.
- Use obviously fake names (e.g. "Priya Sharma (Sample)") and numbers that are not tied to any real person. Don't copy the design of a real government card; a plain layout with the same field types is enough.
- Use high-contrast, straight-on images so OCR works first time.
- Keep copies on the laptop **and** the phone (gallery), since train internet is patchy.

## How to make them quickly
Any of: Google Slides/Docs → export PNG; Figma; or an HTML page you screenshot. 1080 px wide is plenty.
