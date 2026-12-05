// Local dev: load server/.env (does not override real environment variables).
try { process.loadEnvFile(path.resolve(__dirname, "../.env")); } catch { /* no .env file */ }

import express, { type ErrorRequestHandler } from "express";
import path from "node:path";
import { performance } from "node:perf_hooks";
import { decideRouter } from "./routes/decide";
import { healthRouter } from "./routes/health";

export const app = express();
const publicDir = path.resolve(__dirname, "../public");
const apiPaths = new Set(["/api/decide", "/api/health"]);

app.disable("x-powered-by");
app.set("case sensitive routing", true);
app.set("strict routing", true);

const contentSecurityPolicy = [
  "default-src 'self'",
  "script-src 'self' 'wasm-unsafe-eval'",
  "style-src 'self' 'unsafe-inline'",
  "img-src 'self' data: blob:",
  "font-src 'self' data:",
  "connect-src 'self'",
  "worker-src 'self' blob:",
  "object-src 'none'",
  "base-uri 'self'",
  "frame-ancestors 'none'",
  "form-action 'self'",
].join("; ");

app.use((_req, res, next) => {
  res.set("Content-Security-Policy", contentSecurityPolicy);
  res.set("X-Content-Type-Options", "nosniff");
  res.set("X-Frame-Options", "DENY");
  res.set("Referrer-Policy", "no-referrer");
  res.set("Permissions-Policy", "camera=(self), microphone=(), geolocation=()");
  next();
});

app.use((req, res, next) => {
  const start = performance.now();
  const route = apiPaths.has(req.path) ? req.path : req.path === "/" ? "/" : "/other";
  res.on("finish", () => console.info(JSON.stringify({
    method: req.method,
    path: route,
    status: res.statusCode,
    latencyMs: Math.round(performance.now() - start),
  })));
  next();
});

if (process.env.NODE_ENV !== "production" && process.env.ALLOW_DEV_CORS === "true") {
  app.use("/api", (req, res, next) => {
    const origin = req.get("origin");
    if (origin && /^https?:\/\/(?:localhost|127\.0\.0\.1)(?::\d+)?$/.test(origin)) {
      res.vary("Origin");
      res.set("Access-Control-Allow-Origin", origin);
      res.set("Access-Control-Allow-Methods", "GET, POST, OPTIONS");
      res.set("Access-Control-Allow-Headers", "content-type");
      if (req.method === "OPTIONS") {
        res.sendStatus(204);
        return;
      }
    }
    next();
  });
}

app.use("/api", (_req, res, next) => {
  res.set("Cache-Control", "no-store");
  next();
});
app.use("/api", express.json({ limit: "10kb", inflate: false }), healthRouter, decideRouter);
app.use("/api", (_req, res) => res.status(404).json({ error: "not_found" }));
app.use(express.static(publicDir));
app.get("/{*page}", (req, res) => {
  if (path.posix.extname(req.path)) {
    res.status(404).end();
    return;
  }
  res.sendFile(path.join(publicDir, "index.html"));
});

const handleError: ErrorRequestHandler = (error: unknown, _req, res, next) => {
  if (res.headersSent) {
    next();
    return;
  }
  const type = (error as { type?: string } | null)?.type;
  if (type === "entity.parse.failed" || type === "entity.too.large"
    || type === "request.size.invalid" || type === "encoding.unsupported" || type === "charset.unsupported") {
    res.status(400).json({ error: "invalid_request" });
    return;
  }
  res.status(500).json({ error: "internal_error" });
};
app.use(handleError);

if (require.main === module) {
  const host = process.env.NODE_ENV === "production" ? "0.0.0.0" : "127.0.0.1";
  app.listen(Number(process.env.PORT ?? 8080), host);
}
