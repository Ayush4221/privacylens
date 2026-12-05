import { describe, expect, it } from "vitest";
import { fallback } from "../src/lib/fallback";
import { createModelBudget, validateModelResponse, withDeadline } from "../src/lib/gemini";
import { containsPossiblePersonalData } from "../src/lib/pii-gate";
import { applyHardLimits } from "../src/lib/rules";
import { decideRequestSchema, type DecideRequest } from "../src/lib/schema";

const request: DecideRequest = {
  documentType: "id_card",
  purpose: { preset: "hotel_checkin", customText: null },
  language: "mr",
  fields: [
    { id: "f1", type: "id_number_aadhaar" },
    { id: "f2", type: "qr_code" },
  ],
};

describe("decision boundary", () => {
  it.each(["1234", "ZZZZZ0000Z", "sam@example.test", "१२३४", "000-000-123", "00 00 11 11 22 22", "x".repeat(201)])(
    "rejects suspected personal data in a custom purpose",
    (customText) => expect(containsPossiblePersonalData({ purpose: { customText } })).toBe(true),
  );

  it("rejects extraneous purpose text for standard presets", () => {
    expect(decideRequestSchema.safeParse({
      ...request, purpose: { ...request.purpose, customText: "Conference badge verification" },
    }).success).toBe(false);
  });

  it("does not accept identifier-shaped text in model output", () => {
    expect(() => validateModelResponse(JSON.stringify({
      decisions: [{ id: "f1", action: "keep", reason: "000011112222", reasonLocal: "Fixture" }],
      summary: "Test only",
    }))).toThrow();
  });

  it("bounds model usage and aborts a timed-out wait", async () => {
    let now = 0;
    const reserve = createModelBudget(1, 1, () => now);
    const release = reserve();
    expect(release).toBeTypeOf("function");
    expect(reserve()).toBeNull();
    release?.();
    expect(reserve()).toBeNull();
    now = 60_000;
    expect(reserve()).toBeTypeOf("function");
    const controller = new AbortController();
    await expect(withDeadline(new Promise(() => {}), controller, 5)).rejects.toThrow("timed out");
    expect(controller.signal.aborted).toBe(true);
  });

  it("rejects local field values and repeated ids", () => {
    expect(decideRequestSchema.safeParse({
      ...request, fields: [{ ...request.fields[0], value: "local value" }],
    }).success).toBe(false);
    expect(decideRequestSchema.safeParse({
      ...request, fields: [request.fields[0], request.fields[0]],
    }).success).toBe(false);
  });

  it.each(["keep", "mask"] as const)("enforces QR removal against %s", (qrAction) => {
    const result = applyHardLimits([
      { id: "f1", action: "keep", reason: "Keep", reasonLocal: "Keep" },
      { id: "f2", action: qrAction, reason: "Share", reasonLocal: "Share" },
    ], request.fields, "mr");
    expect(result.decisions.map(({ action }) => action)).toEqual(["mask", "remove"]);
    expect(result.ruleNotes.map(({ id }) => id)).toEqual(["f1", "f2"]);
    expect(result.decisions[0].reasonLocal).toMatch(/[\u0900-\u097f]/);
  });

  it("returns one localized fallback decision per field", () => {
    const result = fallback(request);
    expect(result.source).toBe("rules");
    expect(result.decisions.map(({ id }) => id)).toEqual(["f1", "f2"]);
    expect(result.decisions.every(({ reasonLocal }) => /[\u0900-\u097f]/.test(reasonLocal))).toBe(true);
  });
});
