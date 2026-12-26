import crypto from "node:crypto";
import express from "express";
import helmet from "helmet";
import rateLimit from "express-rate-limit";
import bcrypt from "bcryptjs";
import jwt from "jsonwebtoken";
import client from "prom-client";

const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

export function createApp({ pool, jwtSecret, enableRateLimit = true }) {
  if (!jwtSecret) {
    throw new Error("jwtSecret is required");
  }

  const app = express();
  app.disable("x-powered-by");

  const register = new client.Registry();
  client.collectDefaultMetrics({ register, prefix: "zomato_api_" });

  const httpRequestsTotal = new client.Counter({
    name: "zomato_http_requests_total",
    help: "Total HTTP requests processed by zomato-api",
    labelNames: ["method", "route", "status"],
    registers: [register],
  });

  const httpRequestDuration = new client.Histogram({
    name: "zomato_http_request_duration_seconds",
    help: "HTTP request duration in seconds",
    labelNames: ["method", "route", "status"],
    buckets: [0.01, 0.05, 0.1, 0.25, 0.5, 1, 2.5],
    registers: [register],
  });

  const ordersCreatedTotal = new client.Counter({
    name: "zomato_orders_created_total",
    help: "Total orders created through zomato-api",
    registers: [register],
  });

  app.use(helmet());
  app.use(express.json({ limit: "64kb" }));

  app.use((req, res, next) => {
    const start = process.hrtime.bigint();
    const requestId =
      req.headers["x-request-id"]?.toString().slice(0, 64) ||
      crypto.randomUUID();
    res.setHeader("X-Request-Id", requestId);

    res.on("finish", () => {
      const durationSec = Number(process.hrtime.bigint() - start) / 1e9;
      const route = req.route?.path
        ? `${req.baseUrl || ""}${req.route.path}`
        : req.path;
      const labels = {
        method: req.method,
        route,
        status: String(res.statusCode),
      };
      httpRequestsTotal.inc(labels);
      httpRequestDuration.observe(labels, durationSec);

      if (req.path !== "/healthz" && req.path !== "/metrics") {
        console.log(
          JSON.stringify({
            timestamp: new Date().toISOString(),
            level: res.statusCode >= 500 ? "error" : "info",
            request_id: requestId,
            method: req.method,
            path: req.path,
            status: res.statusCode,
            duration_ms: Number((durationSec * 1000).toFixed(2)),
          }),
        );
      }
    });
    next();
  });

  if (enableRateLimit) {
    app.use(
      "/api/auth",
      rateLimit({
        windowMs: 60 * 1000,
        max: 30,
        standardHeaders: true,
        legacyHeaders: false,
        message: { error: "Too many auth requests, please try again later" },
      }),
    );
  }

  function requireAuth(req, res, next) {
    const header = req.headers.authorization || "";
    if (!header.startsWith("Bearer ")) {
      return res.status(401).json({ error: "Missing or invalid token" });
    }
    try {
      const payload = jwt.verify(header.slice(7), jwtSecret);
      req.user = { id: Number(payload.sub), email: payload.email, name: payload.name };
      return next();
    } catch {
      return res.status(401).json({ error: "Missing or invalid token" });
    }
  }

  app.get("/healthz", async (_req, res) => {
    try {
      await pool.query("SELECT 1");
      return res.status(200).json({ status: "ok", db: "connected" });
    } catch {
      return res.status(503).json({ status: "error", db: "disconnected" });
    }
  });

  app.get("/metrics", async (_req, res) => {
    res.set("Content-Type", register.contentType);
    res.send(await register.metrics());
  });

  app.get("/api/restaurants", async (req, res, next) => {
    try {
      const conditions = [];
      const params = [];

      if (typeof req.query.city === "string" && req.query.city.trim()) {
        params.push(req.query.city.trim());
        conditions.push(`LOWER(city) = LOWER($${params.length})`);
      }
      if (typeof req.query.category === "string" && req.query.category.trim()) {
        params.push(req.query.category.trim());
        conditions.push(`LOWER(category) = LOWER($${params.length})`);
      }
      if (typeof req.query.q === "string" && req.query.q.trim()) {
        params.push(`%${req.query.q.trim()}%`);
        conditions.push(
          `(name ILIKE $${params.length} OR cuisine ILIKE $${params.length})`,
        );
      }

      const where = conditions.length ? `WHERE ${conditions.join(" AND ")}` : "";
      const result = await pool.query(
        `SELECT id, name, city, cuisine, category, rating, delivery_time_min, price_for_two
         FROM restaurants ${where}
         ORDER BY rating DESC, id ASC`,
        params,
      );
      return res.json({ restaurants: result.rows });
    } catch (err) {
      return next(err);
    }
  });

  app.get("/api/restaurants/:id/menu", async (req, res, next) => {
    const id = Number(req.params.id);
    if (!Number.isInteger(id) || id <= 0) {
      return res.status(400).json({ error: "Invalid restaurant id" });
    }
    try {
      const rest = await pool.query(
        `SELECT id, name, city, cuisine, category, rating, delivery_time_min, price_for_two
         FROM restaurants WHERE id = $1`,
        [id],
      );
      if (rest.rowCount === 0) {
        return res.status(404).json({ error: "Restaurant not found" });
      }
      const items = await pool.query(
        `SELECT id, restaurant_id, name, price, is_veg
         FROM menu_items WHERE restaurant_id = $1 ORDER BY id ASC`,
        [id],
      );
      return res.json({ restaurant: rest.rows[0], items: items.rows });
    } catch (err) {
      return next(err);
    }
  });

  app.post("/api/auth/register", async (req, res, next) => {
    const name = typeof req.body?.name === "string" ? req.body.name.trim() : "";
    const email =
      typeof req.body?.email === "string"
        ? req.body.email.trim().toLowerCase()
        : "";
    const password =
      typeof req.body?.password === "string" ? req.body.password : "";

    if (!name || !EMAIL_RE.test(email) || password.length < 8) {
      return res.status(400).json({
        error: "Name, valid email, and password (min 8 chars) are required",
      });
    }

    try {
      const passwordHash = await bcrypt.hash(password, 10);
      const result = await pool.query(
        `INSERT INTO users (name, email, password_hash)
         VALUES ($1, $2, $3)
         RETURNING id, name, email, created_at`,
        [name, email, passwordHash],
      );
      const user = result.rows[0];
      const token = jwt.sign(
        { sub: String(user.id), email: user.email, name: user.name },
        jwtSecret,
        { expiresIn: "2h" },
      );
      return res.status(201).json({ token, user });
    } catch (err) {
      if (err.code === "23505") {
        return res.status(409).json({ error: "Email already registered" });
      }
      return next(err);
    }
  });

  app.post("/api/auth/login", async (req, res, next) => {
    const email =
      typeof req.body?.email === "string"
        ? req.body.email.trim().toLowerCase()
        : "";
    const password =
      typeof req.body?.password === "string" ? req.body.password : "";

    if (!EMAIL_RE.test(email) || !password) {
      return res.status(400).json({ error: "Email and password are required" });
    }

    try {
      const result = await pool.query(
        "SELECT id, name, email, password_hash FROM users WHERE email = $1",
        [email],
      );
      if (result.rowCount === 0) {
        return res.status(401).json({ error: "Invalid email or password" });
      }
      const user = result.rows[0];
      const valid = await bcrypt.compare(password, user.password_hash);
      if (!valid) {
        return res.status(401).json({ error: "Invalid email or password" });
      }
      const token = jwt.sign(
        { sub: String(user.id), email: user.email, name: user.name },
        jwtSecret,
        { expiresIn: "2h" },
      );
      return res.json({
        token,
        user: { id: user.id, name: user.name, email: user.email },
      });
    } catch (err) {
      return next(err);
    }
  });

  app.post("/api/orders", requireAuth, async (req, res, next) => {
    const restaurantId = Number(req.body?.restaurantId);
    const items = Array.isArray(req.body?.items) ? req.body.items : [];

    if (!Number.isInteger(restaurantId) || restaurantId <= 0 || items.length === 0) {
      return res
        .status(400)
        .json({ error: "restaurantId and non-empty items are required" });
    }

    for (const item of items) {
      const menuItemId = Number(item?.menuItemId);
      const quantity = Number(item?.quantity);
      if (
        !Number.isInteger(menuItemId) ||
        menuItemId <= 0 ||
        !Number.isInteger(quantity) ||
        quantity <= 0 ||
        quantity > 50
      ) {
        return res.status(400).json({ error: "Invalid order item payload" });
      }
    }

    const dbClient = await pool.connect();
    try {
      await dbClient.query("BEGIN");
      const menuIds = [...new Set(items.map((i) => Number(i.menuItemId)))];
      const menuResult = await dbClient.query(
        `SELECT id, price FROM menu_items
         WHERE restaurant_id = $1 AND id = ANY($2::int[])`,
        [restaurantId, menuIds],
      );

      if (menuResult.rowCount !== menuIds.length) {
        await dbClient.query("ROLLBACK");
        return res
          .status(400)
          .json({ error: "One or more menu items do not belong to restaurant" });
      }

      const priceMap = new Map(
        menuResult.rows.map((r) => [Number(r.id), Number(r.price)]),
      );
      let totalAmount = 0;
      const normalized = items.map((i) => {
        const menuItemId = Number(i.menuItemId);
        const quantity = Number(i.quantity);
        const unitPrice = priceMap.get(menuItemId);
        totalAmount += unitPrice * quantity;
        return { menuItemId, quantity, unitPrice };
      });

      const orderRes = await dbClient.query(
        `INSERT INTO orders (user_id, restaurant_id, total_amount, status)
         VALUES ($1, $2, $3, 'PLACED')
         RETURNING id, user_id, restaurant_id, total_amount, status, created_at`,
        [req.user.id, restaurantId, totalAmount],
      );
      const order = orderRes.rows[0];

      for (const item of normalized) {
        await dbClient.query(
          `INSERT INTO order_items (order_id, menu_item_id, quantity, unit_price)
           VALUES ($1, $2, $3, $4)`,
          [order.id, item.menuItemId, item.quantity, item.unitPrice],
        );
      }

      await dbClient.query("COMMIT");
      ordersCreatedTotal.inc();
      return res.status(201).json({ order });
    } catch (err) {
      await dbClient.query("ROLLBACK");
      return next(err);
    } finally {
      dbClient.release();
    }
  });

  app.get("/api/orders", requireAuth, async (req, res, next) => {
    try {
      const result = await pool.query(
        `SELECT o.id, o.restaurant_id, r.name AS restaurant_name,
                o.total_amount, o.status, o.created_at,
                COUNT(oi.id)::int AS item_count
         FROM orders o
         JOIN restaurants r ON r.id = o.restaurant_id
         LEFT JOIN order_items oi ON oi.order_id = o.id
         WHERE o.user_id = $1
         GROUP BY o.id, r.name
         ORDER BY o.created_at DESC`,
        [req.user.id],
      );
      return res.json({ orders: result.rows });
    } catch (err) {
      return next(err);
    }
  });

  app.use((_req, res) => {
    res.status(404).json({ error: "Not found" });
  });

  app.use((err, _req, res, _next) => {
    console.error(
      JSON.stringify({
        timestamp: new Date().toISOString(),
        level: "error",
        msg: "unhandled error",
        error: err.message,
      }),
    );
    res.status(500).json({ error: "Internal server error" });
  });

  return app;
}
