import "./tracing.js";
import { createPool } from "./db.js";
import { createApp } from "./app.js";

const port = Number(process.env.PORT || 4000);
const databaseUrl = process.env.DATABASE_URL;
const jwtSecret = process.env.JWT_SECRET;

if (process.env.NODE_ENV === "production" && !jwtSecret) {
  console.error(
    JSON.stringify({
      level: "error",
      msg: "JWT_SECRET must be configured in production",
    }),
  );
  process.exit(1);
}

const pool = createPool(databaseUrl);
const app = createApp({
  pool,
  jwtSecret: jwtSecret || "local-dev-only-change-in-production",
});

const server = app.listen(port, "0.0.0.0", () => {
  console.log(
    JSON.stringify({
      timestamp: new Date().toISOString(),
      level: "info",
      msg: "zomato-api listening",
      port,
    }),
  );
});

async function shutdown(signal) {
  console.log(JSON.stringify({ level: "info", msg: "shutting down", signal }));
  server.close(async () => {
    await pool.end();
    process.exit(0);
  });
}

process.once("SIGTERM", () => shutdown("SIGTERM"));
process.once("SIGINT", () => shutdown("SIGINT"));
