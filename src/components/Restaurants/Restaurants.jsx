import React, { useEffect, useState } from "react";
import "./Restaurants.scss";

const CITIES = ["All", "Ho Chi Minh City", "Ha Noi", "Da Nang"];

const formatVnd = (value) =>
  `${Number(value || 0).toLocaleString("en-US")} VND`;

const Restaurants = () => {
  const [city, setCity] = useState("All");
  const [query, setQuery] = useState("");
  const [restaurants, setRestaurants] = useState([]);
  const [loading, setLoading] = useState(true);
  const [offline, setOffline] = useState(false);

  const [selected, setSelected] = useState(null);
  const [menuItems, setMenuItems] = useState([]);
  const [cart, setCart] = useState({});

  const [authMode, setAuthMode] = useState("login");
  const [name, setName] = useState("");
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [token, setToken] = useState("");
  const [user, setUser] = useState(null);
  const [message, setMessage] = useState("");

  useEffect(() => {
    let active = true;
    const params = new URLSearchParams();
    if (city !== "All") params.set("city", city);
    if (query.trim()) params.set("q", query.trim());
    const qs = params.toString();

    setLoading(true);
    fetch(`/api/restaurants${qs ? `?${qs}` : ""}`)
      .then((res) => {
        if (!res.ok) throw new Error("api unavailable");
        return res.json();
      })
      .then((data) => {
        if (!active) return;
        setRestaurants(Array.isArray(data.restaurants) ? data.restaurants : []);
        setOffline(false);
      })
      .catch(() => {
        if (!active) return;
        setOffline(true);
        setRestaurants([]);
      })
      .finally(() => {
        if (active) setLoading(false);
      });

    return () => {
      active = false;
    };
  }, [city, query]);

  const openMenu = async (restaurant) => {
    setMessage("");
    setSelected(restaurant);
    setCart({});
    try {
      const res = await fetch(`/api/restaurants/${restaurant.id}/menu`);
      if (!res.ok) throw new Error("menu error");
      const data = await res.json();
      setMenuItems(Array.isArray(data.items) ? data.items : []);
    } catch {
      setMenuItems([]);
      setMessage("Unable to load menu right now.");
    }
  };

  const addToCart = (itemId) => {
    setCart((prev) => ({ ...prev, [itemId]: (prev[itemId] || 0) + 1 }));
  };

  const cartEntries = menuItems
    .filter((item) => cart[item.id] > 0)
    .map((item) => ({ ...item, quantity: cart[item.id] }));

  const cartTotal = cartEntries.reduce(
    (sum, item) => sum + Number(item.price) * item.quantity,
    0,
  );

  const handleAuth = async (e) => {
    e.preventDefault();
    setMessage("");
    const endpoint =
      authMode === "register" ? "/api/auth/register" : "/api/auth/login";
    const body =
      authMode === "register" ? { name, email, password } : { email, password };
    try {
      const res = await fetch(endpoint, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(body),
      });
      const data = await res.json();
      if (!res.ok) {
        setMessage(data.error || "Authentication failed");
        return;
      }
      setToken(data.token);
      setUser(data.user);
      setMessage(`Signed in as ${data.user.name}`);
    } catch {
      setMessage("Auth service unavailable.");
    }
  };

  const placeOrder = async () => {
    if (!token || !selected || cartEntries.length === 0) return;
    setMessage("");
    try {
      const res = await fetch("/api/orders", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Authorization: `Bearer ${token}`,
        },
        body: JSON.stringify({
          restaurantId: selected.id,
          items: cartEntries.map((i) => ({
            menuItemId: i.id,
            quantity: i.quantity,
          })),
        }),
      });
      const data = await res.json();
      if (!res.ok) {
        setMessage(data.error || "Order failed");
        return;
      }
      setCart({});
      setMessage(
        `Order #${data.order.id} placed (${formatVnd(data.order.total_amount)})`,
      );
    } catch {
      setMessage("Order service unavailable.");
    }
  };

  return (
    <section className="restaurants" aria-label="Order online">
      <div className="restaurantsHeader">
        <div>
          <h2>Order from live restaurants</h2>
          <p>Powered by zomato-api &amp; PostgreSQL</p>
        </div>
        <div className="restaurantsFilters">
          <select
            aria-label="Filter by city"
            value={city}
            onChange={(e) => setCity(e.target.value)}
          >
            {CITIES.map((c) => (
              <option key={c} value={c}>
                {c}
              </option>
            ))}
          </select>
          <input
            type="text"
            placeholder="Search dish or cuisine"
            value={query}
            onChange={(e) => setQuery(e.target.value)}
          />
        </div>
      </div>

      {loading && <p className="restaurantsStatus">Loading restaurants...</p>}
      {!loading && offline && (
        <p className="restaurantsStatus">
          Live ordering API is currently offline. Showing landing showcase.
        </p>
      )}
      {!loading && !offline && restaurants.length === 0 && (
        <p className="restaurantsStatus">No matching restaurants found.</p>
      )}

      {!loading && !offline && restaurants.length > 0 && (
        <div className="restaurantsGrid">
          {restaurants.map((r) => (
            <div className="restaurantCard" key={r.id}>
              <div className="restaurantTop">
                <h3>{r.name}</h3>
                <span className="rating">{r.rating}</span>
              </div>
              <p className="meta">
                {r.city} • {r.cuisine}
              </p>
              <p className="meta">
                {r.delivery_time_min} min • {formatVnd(r.price_for_two)} for two
              </p>
              <button type="button" onClick={() => openMenu(r)}>
                View Menu
              </button>
            </div>
          ))}
        </div>
      )}

      {selected && (
        <div className="orderPanel">
          <div className="menuBox">
            <div className="menuHead">
              <h3>{selected.name} – Menu</h3>
              <button
                type="button"
                className="linkBtn"
                onClick={() => setSelected(null)}
              >
                Close
              </button>
            </div>
            {menuItems.map((item) => (
              <div className="menuRow" key={item.id}>
                <span>
                  {item.name} ({formatVnd(item.price)})
                </span>
                <button type="button" onClick={() => addToCart(item.id)}>
                  Add
                </button>
              </div>
            ))}
          </div>

          <div className="checkoutBox">
            <h4>Your Order</h4>
            <p className="meta">
              {cartEntries.length === 0
                ? "No items added yet."
                : `${cartEntries.reduce((s, i) => s + i.quantity, 0)} item(s) • ${formatVnd(cartTotal)}`}
            </p>

            {!user ? (
              <form className="authForm" onSubmit={handleAuth}>
                <div className="authTabs">
                  <button
                    type="button"
                    className={authMode === "login" ? "active" : ""}
                    onClick={() => setAuthMode("login")}
                  >
                    Login
                  </button>
                  <button
                    type="button"
                    className={authMode === "register" ? "active" : ""}
                    onClick={() => setAuthMode("register")}
                  >
                    Register
                  </button>
                </div>
                {authMode === "register" && (
                  <input
                    type="text"
                    placeholder="Full name"
                    value={name}
                    onChange={(e) => setName(e.target.value)}
                    required
                  />
                )}
                <input
                  type="email"
                  placeholder="Account email"
                  value={email}
                  onChange={(e) => setEmail(e.target.value)}
                  required
                />
                <input
                  type="password"
                  placeholder="Password"
                  value={password}
                  onChange={(e) => setPassword(e.target.value)}
                  required
                />
                <button type="submit">
                  {authMode === "register" ? "Create Account" : "Sign In"}
                </button>
              </form>
            ) : (
              <div className="signedInBox">
                <p className="meta">Signed in: {user.name}</p>
                <button
                  type="button"
                  disabled={cartEntries.length === 0}
                  onClick={placeOrder}
                >
                  Place Order
                </button>
              </div>
            )}

            {message && <p className="restaurantsStatus">{message}</p>}
          </div>
        </div>
      )}
    </section>
  );
};

export default Restaurants;
