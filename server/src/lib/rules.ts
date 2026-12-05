import rules from "./redaction-rules.json";
import type { Action, Decision, Field, FieldType, Language, Preset } from "./schema";

type HardLimit = { neverKeep: boolean; downgradeTo: Action; note: string; maxVisibleLast?: number };

type PresetRules = {
  label: string;
  defaults: Record<FieldType, Action>;
  required: Partial<Record<FieldType, Action>>;
};

const ruleData: {
  presets: Record<Preset, PresetRules>;
  hardLimits: Partial<Record<FieldType, HardLimit>>;
} = {
  presets: rules.presets as Record<Preset, PresetRules>,
  hardLimits: rules.hardLimits as Partial<Record<FieldType, HardLimit>>,
};

const reasons: Record<Action, Record<Language, string>> = {
  keep: {
    en: "This field supports the selected purpose.",
    mr: "निवडलेल्या उद्देशासाठी ही माहिती उपयोगी आहे.",
    hi: "चुने गए उद्देश्य के लिए यह जानकारी उपयोगी है।",
  },
  mask: {
    en: "The last four characters are enough for reference.",
    mr: "संदर्भासाठी शेवटची चार अक्षरे किंवा अंक पुरेसे आहेत.",
    hi: "संदर्भ के लिए अंतिम चार अक्षर या अंक पर्याप्त हैं।",
  },
  remove: {
    en: "The recipient can do without this field.",
    mr: "प्राप्तकर्त्याला या माहितीची गरज नाही.",
    hi: "प्राप्तकर्ता को इस जानकारी की आवश्यकता नहीं है।",
  },
};

const qrReason: Record<Language, string> = {
  en: "The QR code may reveal additional details.",
  mr: "क्यूआर कोडमधून अतिरिक्त माहिती उघड होऊ शकते.",
  hi: "क्यूआर कोड से अतिरिक्त जानकारी उजागर हो सकती है।",
};

function reasonFor(field: Field, action: Action, language: Language): Decision {
  const text = field.type === "qr_code" && action === "remove" ? qrReason : reasons[action];
  const decision: Decision = { id: field.id, action, reason: text.en, reasonLocal: text[language] };
  if (action === "mask") decision.visibleLast = 4;
  return decision;
}

export function defaultsFor(preset: Preset, fields: Field[], language: Language = "en"): Decision[] {
  return fields.map((field) => reasonFor(field, ruleData.presets[preset].defaults[field.type], language));
}

export function fillMissing(
  proposed: Decision[], fields: Field[], preset: Preset, language: Language = "en",
): Decision[] {
  const byId = new Map<string, Decision>();
  for (const decision of proposed) {
    if (!byId.has(decision.id)) byId.set(decision.id, decision);
  }
  return defaultsFor(preset, fields, language).map((fallback) => {
    const decision = byId.get(fallback.id);
    if (!decision) return fallback;
    const shown = language === "en" ? { ...decision, reasonLocal: decision.reason } : decision;
    if (shown.action !== "mask") return { ...shown, visibleLast: undefined };
    return { ...shown, visibleLast: shown.visibleLast ?? 4 };
  });
}

export function applyHardLimits(decisions: Decision[], fields: Field[], language: Language = "en") {
  const fieldById = new Map(fields.map((field) => [field.id, field]));
  const ruleNotes: { id: string; note: string }[] = [];

  const finalDecisions = decisions.map((decision) => {
    const field = fieldById.get(decision.id);
    if (!field) return decision;
    const limit = ruleData.hardLimits[field.type];
    if (!limit || decision.action === "remove") return decision;
    if (decision.action === "mask" && limit.maxVisibleLast !== undefined
      && (decision.visibleLast ?? 4) > limit.maxVisibleLast) {
      ruleNotes.push({ id: field.id, note: limit.note });
      return { ...decision, visibleLast: limit.maxVisibleLast };
    }
    if ((decision.action === "keep" && limit.neverKeep) || field.type === "qr_code") {
      ruleNotes.push({ id: field.id, note: limit.note });
      return reasonFor(field, limit.downgradeTo, language);
    }
    return decision;
  });
  return { decisions: finalDecisions, ruleNotes };
}

const visibility: Record<Action, number> = { remove: 0, mask: 1, keep: 2 };

/**
 * Raises any decision weaker than the preset's required minimum (e.g. a hotel
 * must see name, photo, address and the last 4 Aadhaar digits). Hard limits
 * run afterwards, so a full Aadhaar number is still never kept.
 */
export function enforceRequired(
  decisions: Decision[], fields: Field[], preset: Preset, language: Language = "en",
) {
  const required = ruleData.presets[preset].required;
  const fieldById = new Map(fields.map((field) => [field.id, field]));
  const ruleNotes: { id: string; note: string }[] = [];
  const label = ruleData.presets[preset].label;
  const adjusted = decisions.map((decision) => {
    const field = fieldById.get(decision.id);
    const minimum = field && required[field.type];
    if (!field || !minimum || visibility[decision.action] >= visibility[minimum]) return decision;
    ruleNotes.push({ id: field.id, note: label + " needs this field, so it was not hidden further" });
    return reasonFor(field, minimum, language);
  });
  return { decisions: adjusted, ruleNotes };
}

export const baselineFor = (preset: Preset) => ({
  defaults: ruleData.presets[preset].defaults,
  required: ruleData.presets[preset].required,
});

export const presetLabel = (preset: Preset) => (
  preset === "custom" ? "custom use" : ruleData.presets[preset].label.toLowerCase()
);
