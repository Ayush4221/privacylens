import { Router } from "express";

export const healthRouter = Router();
healthRouter.get("/health", (_req, res) => {
  res.json({ ok: true, model: process.env.GEMINI_MODEL ?? null });
});
