import { defaultsFor } from "./rules";
import type { DecideRequest, Decision } from "./schema";

export function summarize(decisions: Decision[]): string {
  let kept = 0;
  let masked = 0;
  let removed = 0;
  for (const { action } of decisions) {
    if (action === "keep") kept++;
    if (action === "mask") masked++;
    if (action === "remove") removed++;
  }
  return kept + masked === 0
    ? "The selected purpose does not require sharing any marked fields."
    : "Share " + kept + " unchanged and " + masked + " masked; remove " + removed + ".";
}

export function fallback(request: DecideRequest) {
  const decisions = defaultsFor(request.purpose.preset, request.fields, request.language);
  return { decisions, summary: summarize(decisions), source: "rules" as const };
}
