# 08 · Final submission writeup (< 250 words)

Edit on build day so it describes only what actually works, then paste. Current draft ≈ 220 words.

---

**PrivacyLens: share only what each recipient needs**

**Track:** Everyday Productivity and Developer Tools

**The problem**
People send full ID cards, bank statements and payslips to hotels, landlords and loan agents, though each needs only a few fields. These copies spread through WhatsApp, staff and vendors with no deletion policy.

**What we built**
A Flutter app that turns a document into a safe copy containing only what a specific recipient needs.

1. On the phone, ML Kit detects text, faces and QR codes, and a local classifier labels field types.
2. An Express API on Cloud Run sends Gemini only those field types and the purpose. Gemini returns structured keep, mask or remove decisions with reasons in Marathi, Hindi or English.
3. A rules layer enforces hard limits, such as never keeping a full Aadhaar number.
4. The user reviews, then the phone overwrites redacted pixels and adds a purpose-and-date watermark.

The document never leaves the device, the server rejects anything resembling personal data, and nothing is stored. Gemini decides what to share without ever seeing the data.

**Why it matters**
India's DPDP Rules make data minimisation a core principle, and UIDAI is moving away from Aadhaar photocopies. PrivacyLens brings that protection to anyone, before they hit send.

**Live app:** <CLOUD_RUN_URL>
**Code:** <GITHUB_URL>
