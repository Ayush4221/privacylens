import { Router } from "express";
import { fallback, summarize } from "../lib/fallback";
import { askGemini } from "../lib/gemini";
import { containsPossiblePersonalData } from "../lib/pii-gate";
import { applyHardLimits, enforceRequired, fillMissing, presetLabel } from "../lib/rules";
import { decideRequestSchema, type DecideResponse } from "../lib/schema";

export const decideRouter = Router();
const dateFormatter = new Intl.DateTimeFormat("en-GB", {
  timeZone: "Asia/Kolkata", day: "2-digit", month: "short", year: "numeric",
});

decideRouter.post("/decide", async (req, res) => {
  const parsed = decideRequestSchema.safeParse(req.body);
  if (!parsed.success) {
    if (parsed.error.issues.some(({ code, path }) =>
      code === "too_big" && path.length === 2 && path[0] === "purpose" && path[1] === "customText"
    )) {
      res.status(422).json({ error: "possible_personal_data" });
      return;
    }
    res.status(400).json({
      error: "invalid_request",
      details: parsed.error.issues.map(({ code }) => ({ code })),
    });
    return;
  }

  const request = parsed.data;
  if (containsPossiblePersonalData(request)) {
    res.status(422).json({ error: "possible_personal_data" });
    return;
  }

  const recommendation = await askGemini(request)
    .then((result) => ({ ...result, source: "gemini" as const }))
    .catch(() => fallback(request));

  const preset = request.purpose.preset;
  const filled = fillMissing(recommendation.decisions, request.fields, preset, request.language);
  const required = enforceRequired(filled, request.fields, preset, request.language);
  const limited = applyHardLimits(required.decisions, request.fields, request.language);
  const decisions = limited.decisions;
  const ruleNotes = [...required.ruleNotes, ...limited.ruleNotes];
  const modelIds = new Set(recommendation.decisions.map(({ id }) => id));
  const complete = modelIds.size === recommendation.decisions.length
    && modelIds.size === filled.length && filled.every(({ id }) => modelIds.has(id));
  const summary = complete && ruleNotes.length === 0
    ? recommendation.summary : summarize(decisions);

  const response: DecideResponse = {
    source: recommendation.source,
    decisions,
    ruleNotes,
    watermark: "For " + presetLabel(preset) + " only — "
      + dateFormatter.format(new Date()) + " — Not valid for other use",
    summary,
  };
  res.json(response);
});
