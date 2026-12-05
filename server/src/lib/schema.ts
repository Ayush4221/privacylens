import { z } from "zod";

export const documentTypes = ["id_card", "aadhaar_card", "pan_card", "bank_statement", "payslip", "unknown"] as const;
export const presets = ["hotel_checkin", "rental_agreement", "loan_application", "job_joining", "custom"] as const;
export const languages = ["en", "mr", "hi"] as const;
export const fieldTypes = [
  "name", "date_of_birth", "gender", "id_number_aadhaar", "id_number_pan",
  "address", "phone", "email", "account_number", "ifsc", "balance_amount",
  "salary_amount", "photo", "qr_code", "other_text",
] as const;

const fieldId = z.string().regex(/^f\d{1,3}$/);
const fieldSchema = z.strictObject({ id: fieldId, type: z.enum(fieldTypes) });
const purposeSchema = z.strictObject({
  preset: z.enum(presets),
  customText: z.string().max(200).nullable(),
}).refine(
  ({ preset, customText }) => preset === "custom"
    ? Boolean(customText?.trim()) : customText === null,
  { path: ["customText"], message: "Free text is available only for a custom purpose" },
);

export const decideRequestSchema = z.strictObject({
  documentType: z.enum(documentTypes),
  purpose: purposeSchema,
  language: z.enum(languages),
  fields: z.array(fieldSchema).min(1).max(40),
}).refine(
  ({ fields }) => new Set(fields.map(({ id }) => id)).size === fields.length,
  { path: ["fields"], message: "Field ids must be unique" },
);

export const actions = ["keep", "mask", "remove"] as const;
export const decisionSchema = z.strictObject({
  id: fieldId,
  action: z.enum(actions),
  reason: z.string().trim().min(1).max(240),
  reasonLocal: z.string().trim().min(1).max(240),
  // For `mask`: how many trailing characters stay visible (0-4, default 4).
  visibleLast: z.number().int().min(0).max(4).optional(),
});
export const modelResponseSchema = z.strictObject({
  decisions: z.array(decisionSchema).max(40),
  summary: z.string().trim().min(1).max(300),
});
export const decideResponseSchema = modelResponseSchema.extend({
  source: z.enum(["gemini", "rules"]),
  ruleNotes: z.array(z.strictObject({ id: fieldId, note: z.string().min(1) })),
  watermark: z.string().min(1),
});

export type DecideRequest = z.infer<typeof decideRequestSchema>;
export type DecideResponse = z.infer<typeof decideResponseSchema>;
export type Field = z.infer<typeof fieldSchema>;
export type FieldType = Field["type"];
export type Preset = DecideRequest["purpose"]["preset"];
export type Language = DecideRequest["language"];
export type Decision = z.infer<typeof decisionSchema>;
export type Action = Decision["action"];
export type ModelResponse = z.infer<typeof modelResponseSchema>;
