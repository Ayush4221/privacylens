const digitRun = /\p{Nd}{4,}/u;
const formattedIdentifier = /(?<![\p{L}\p{Nd}])\p{Nd}(?:[\s()+.\-\u2010-\u2015]*\p{Nd}){6,}(?![\p{L}\p{Nd}])/u;
const pan = /\b[A-Z]{5}\d{4}[A-Z]\b/i;
const email = /[^\s@]+@[^\s@]+\.[^\s@]+/u;

export function containsPossiblePersonalData(value: unknown, key?: string): boolean {
  if (typeof value === "string") {
    const normalized = value.normalize("NFKC").replace(/\p{Cf}/gu, "");
    return (key === "customText" && value.length > 200)
      || digitRun.test(normalized) || formattedIdentifier.test(normalized)
      || pan.test(normalized) || email.test(normalized);
  }
  if (typeof value === "number") return digitRun.test(String(value));
  if (Array.isArray(value)) return value.some((item) => containsPossiblePersonalData(item));
  if (value !== null && typeof value === "object") {
    return Object.entries(value).some(([name, item]) => containsPossiblePersonalData(item, name));
  }
  return false;
}
