import request from "supertest";
import bcrypt from "bcryptjs";
import { createApp } from "../src/app.js";

const TEST_SECRET = "unit-test-secret-key-only";

function createFakePool() {
  const restaurants = [
    {
      id: 1,
      name: "Pho Hoa Pasteur",
      city: "Ho Chi Minh City",
      cuisine: "Vietnamese, Pho",
      category: "Order Online",
      rating: 4.7,
      delivery_time_min: 25,
      price_for_two: 180000,
    },
    {
      id: 2,
      name: "Bun Cha Huong Lien",
      city: "Ha Noi",
      cuisine: "Vietnamese, Bun Cha",
      category: "Dining",
      rating: 4.5,
      delivery_time_min: 30,
      price_for_two: 160000,
    },
  ];
  const menuItems = [
    { id: 10, restaurant_id: 1, name: "Pho Dac Biet", price: 85000, is_veg: false },
    { id: 11, restaurant_id: 1, name: "Goi Cuon Chay", price: 45000, is_veg: true },
  ];
  const users = [];
  const orders = [];
  const orderItems = [];
  let failHealth = false;

  const query = async (sql, params = []) => {
    const q = sql.replace(/\s+/g, " ").trim();
    if (q === "SELECT 1") {
      if (failHealth) throw new Error("db down");
      return { rowCount: 1, rows: [{ "?column?": 1 }] };
    }
    if (q === "BEGIN" || q === "COMMIT" || q === "ROLLBACK") {
      return { rowCount: 0, rows: [] };
    }
    if (q.includes("FROM restaurants") && q.includes("WHERE id = $1")) {
      const rows = restaurants.filter((r) => r.id === Number(params[0]));
      return { rowCount: rows.length, rows };
    }
    if (q.includes("FROM restaurants")) {
      let rows = [...restaurants];
      if (q.includes("LOWER(city)")) {
        rows = rows.filter((r) => r.city.toLowerCase() === String(params[0]).toLowerCase());
      }
      if (q.includes("LOWER(category)")) {
        const idx = q.includes("LOWER(city)") ? 1 : 0;
        rows = rows.filter((r) => r.category.toLowerCase() === String(params[idx]).toLowerCase());
      }
      if (q.includes("ILIKE")) {
        const last = String(params[params.length - 1]).replace(/%/g, "").toLowerCase();
        rows = rows.filter(
          (r) =>
            r.name.toLowerCase().includes(last) ||
            r.cuisine.toLowerCase().includes(last),
        );
      }
      return { rowCount: rows.length, rows };
    }
    if (q.includes("FROM menu_items WHERE restaurant_id = $1 AND id = ANY")) {
      const [restId, ids] = params;
      const rows = menuItems.filter(
        (m) => m.restaurant_id === Number(restId) && ids.includes(m.id),
      );
      return { rowCount: rows.length, rows };
    }
    if (q.includes("FROM menu_items WHERE restaurant_id = $1")) {
      const rows = menuItems.filter((m) => m.restaurant_id === Number(params[0]));
      return { rowCount: rows.length, rows };
    }
    if (q.startsWith("INSERT INTO users")) {
      const [name, email, password_hash] = params;
      if (users.some((u) => u.email === email)) {
        const err = new Error("duplicate");
        err.code = "23505";
        throw err;
      }
      const user = {
        id: users.length + 1,
        name,
        email,
        password_hash,
        created_at: new Date().toISOString(),
      };
      users.push(user);
      return {
        rowCount: 1,
        rows: [{ id: user.id, name: user.name, email: user.email, created_at: user.created_at }],
      };
    }
    if (q.startsWith("SELECT id, name, email, password_hash FROM users")) {
      const rows = users.filter((u) => u.email === params[0]);
      return { rowCount: rows.length, rows };
    }
    if (q.startsWith("INSERT INTO orders")) {
      const [user_id, restaurant_id, total_amount] = params;
      const order = {
        id: orders.length + 1,
        user_id,
        restaurant_id,
        total_amount,
        status: "PLACED",
        created_at: new Date().toISOString(),
      };
      orders.push(order);
      return { rowCount: 1, rows: [order] };
    }
    if (q.startsWith("INSERT INTO order_items")) {
      const [order_id, menu_item_id, quantity, unit_price] = params;
      orderItems.push({ order_id, menu_item_id, quantity, unit_price });
      return { rowCount: 1, rows: [] };
    }
    if (q.includes("FROM orders o JOIN restaurants r")) {
      const rows = orders
        .filter((o) => o.user_id === Number(params[0]))
        .map((o) => ({
          id: o.id,
          restaurant_id: o.restaurant_id,
          restaurant_name: restaurants.find((r) => r.id === o.restaurant_id)?.name || "",
          total_amount: o.total_amount,
          status: o.status,
          created_at: o.created_at,
          item_count: orderItems.filter((oi) => oi.order_id === o.id).length,
        }));
      return { rowCount: rows.length, rows };
    }
    throw new Error(`Unexpected query: ${q}`);
  };

  return {
    query,
    connect: async () => ({ query, release: () => {} }),
    setFailHealth: (v) => {
      failHealth = v;
    },
    seedUser: async (name, email, password) => {
      const hash = await bcrypt.hash(password, 4);
      users.push({ id: users.length + 1, name, email, password_hash: hash, created_at: new Date().toISOString() });
    },
  };
}

describe("zomato-api", () => {
  it("throws when jwtSecret missing", () => {
    expect(() => createApp({ pool: createFakePool() })).toThrow("jwtSecret is required");
  });

  it("GET /healthz returns 200 when db up and 503 when db down", async () => {
    const pool = createFakePool();
    const app = createApp({ pool, jwtSecret: TEST_SECRET, enableRateLimit: false });

    const ok = await request(app).get("/healthz");
    expect(ok.status).toBe(200);
    expect(ok.body).toEqual({ status: "ok", db: "connected" });

    pool.setFailHealth(true);
    const fail = await request(app).get("/healthz");
    expect(fail.status).toBe(503);
    expect(fail.body.db).toBe("disconnected");
  });

  it("GET /metrics exposes Prometheus metrics", async () => {
    const app = createApp({ pool: createFakePool(), jwtSecret: TEST_SECRET, enableRateLimit: false });
    await request(app).get("/api/restaurants");
    const res = await request(app).get("/metrics");
    expect(res.status).toBe(200);
    expect(res.text).toContain("zomato_http_requests_total");
  });

  it("GET /api/restaurants supports filtering by city, category, and search query safely", async () => {
    const app = createApp({ pool: createFakePool(), jwtSecret: TEST_SECRET, enableRateLimit: false });

    const all = await request(app).get("/api/restaurants");
    expect(all.status).toBe(200);
    expect(all.body.restaurants).toHaveLength(2);

    const hcm = await request(app).get("/api/restaurants?city=Ho%20Chi%20Minh%20City&category=Order%20Online&q=Pho");
    expect(hcm.status).toBe(200);
    expect(hcm.body.restaurants).toHaveLength(1);
    expect(hcm.body.restaurants[0].name).toBe("Pho Hoa Pasteur");

    const sqli = await request(app).get("/api/restaurants?q=' OR 1=1 --");
    expect(sqli.status).toBe(200);
    expect(sqli.body.restaurants).toHaveLength(0);
  });

  it("GET /api/restaurants/:id/menu handles 200, 400, and 404", async () => {
    const app = createApp({ pool: createFakePool(), jwtSecret: TEST_SECRET, enableRateLimit: false });

    expect((await request(app).get("/api/restaurants/abc/menu")).status).toBe(400);
    expect((await request(app).get("/api/restaurants/999/menu")).status).toBe(404);

    const ok = await request(app).get("/api/restaurants/1/menu");
    expect(ok.status).toBe(200);
    expect(ok.body.items).toHaveLength(2);
  });

  it("Auth register/login and protected orders lifecycle work end-to-end", async () => {
    const app = createApp({ pool: createFakePool(), jwtSecret: TEST_SECRET, enableRateLimit: false });

    expect((await request(app).post("/api/auth/register").send({ name: "", email: "bad", password: "123" })).status).toBe(400);

    const reg = await request(app).post("/api/auth/register").send({
      name: "Duy",
      email: "duy@example.com",
      password: "Password123!",
    });
    expect(reg.status).toBe(201);
    expect(reg.body.token).toBeTruthy();

    const dup = await request(app).post("/api/auth/register").send({
      name: "Duy",
      email: "duy@example.com",
      password: "Password123!",
    });
    expect(dup.status).toBe(409);

    expect((await request(app).post("/api/auth/login").send({ email: "bad", password: "" })).status).toBe(400);
    expect((await request(app).post("/api/auth/login").send({ email: "nope@example.com", password: "Password123!" })).status).toBe(401);
    expect((await request(app).post("/api/auth/login").send({ email: "duy@example.com", password: "wrongpassword" })).status).toBe(401);

    const login = await request(app).post("/api/auth/login").send({
      email: "duy@example.com",
      password: "Password123!",
    });
    expect(login.status).toBe(200);
    const token = login.body.token;

    expect((await request(app).get("/api/orders")).status).toBe(401);
    expect((await request(app).post("/api/orders").set("Authorization", "Bearer bad-token").send({})).status).toBe(401);

    expect((await request(app).post("/api/orders").set("Authorization", `Bearer ${token}`).send({ restaurantId: 1, items: [] })).status).toBe(400);
    expect((await request(app).post("/api/orders").set("Authorization", `Bearer ${token}`).send({ restaurantId: 1, items: [{ menuItemId: -1, quantity: 1 }] })).status).toBe(400);
    expect((await request(app).post("/api/orders").set("Authorization", `Bearer ${token}`).send({ restaurantId: 1, items: [{ menuItemId: 999, quantity: 1 }] })).status).toBe(400);

    const created = await request(app)
      .post("/api/orders")
      .set("Authorization", `Bearer ${token}`)
      .send({
        restaurantId: 1,
        items: [
          { menuItemId: 10, quantity: 2 },
          { menuItemId: 11, quantity: 1 },
        ],
      });
    expect(created.status).toBe(201);
    expect(created.body.order.total_amount).toBe(215000);

    const list = await request(app).get("/api/orders").set("Authorization", `Bearer ${token}`);
    expect(list.status).toBe(200);
    expect(list.body.orders).toHaveLength(1);
    expect(list.body.orders[0].item_count).toBe(2);

    const notFound = await request(app).get("/does-not-exist");
    expect(notFound.status).toBe(404);
  });
});
