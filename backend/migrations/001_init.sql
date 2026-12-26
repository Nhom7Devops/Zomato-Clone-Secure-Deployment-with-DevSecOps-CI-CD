CREATE TABLE IF NOT EXISTS schema_migrations (
  filename TEXT PRIMARY KEY,
  applied_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS users (
  id SERIAL PRIMARY KEY,
  name TEXT NOT NULL,
  email TEXT NOT NULL UNIQUE,
  password_hash TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS restaurants (
  id SERIAL PRIMARY KEY,
  name TEXT NOT NULL,
  city TEXT NOT NULL,
  cuisine TEXT NOT NULL,
  category TEXT NOT NULL,
  rating NUMERIC(2,1) NOT NULL,
  delivery_time_min INT NOT NULL,
  price_for_two INT NOT NULL,
  UNIQUE (name, city)
);

CREATE TABLE IF NOT EXISTS menu_items (
  id SERIAL PRIMARY KEY,
  restaurant_id INT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  price INT NOT NULL CHECK (price > 0),
  is_veg BOOLEAN NOT NULL DEFAULT FALSE,
  UNIQUE (restaurant_id, name)
);

CREATE TABLE IF NOT EXISTS orders (
  id SERIAL PRIMARY KEY,
  user_id INT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  restaurant_id INT NOT NULL REFERENCES restaurants(id) ON DELETE RESTRICT,
  total_amount INT NOT NULL CHECK (total_amount >= 0),
  status TEXT NOT NULL DEFAULT 'PLACED',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS order_items (
  id SERIAL PRIMARY KEY,
  order_id INT NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
  menu_item_id INT NOT NULL REFERENCES menu_items(id) ON DELETE RESTRICT,
  quantity INT NOT NULL CHECK (quantity > 0),
  unit_price INT NOT NULL CHECK (unit_price > 0)
);

CREATE INDEX IF NOT EXISTS idx_restaurants_city ON restaurants(city);
CREATE INDEX IF NOT EXISTS idx_orders_user_id ON orders(user_id);

INSERT INTO restaurants (name, city, cuisine, category, rating, delivery_time_min, price_for_two) VALUES
  ('Pho Hoa Pasteur', 'Ho Chi Minh City', 'Vietnamese, Pho', 'Order Online', 4.7, 25, 180000),
  ('Pizza 4P''s Ben Thanh', 'Ho Chi Minh City', 'Italian, Pizza', 'Dining', 4.9, 35, 650000),
  ('Banh Mi Huynh Hoa', 'Ho Chi Minh City', 'Street Food, Banh Mi', 'Order Online', 4.6, 20, 140000),
  ('Bun Cha Huong Lien', 'Ha Noi', 'Vietnamese, Bun Cha', 'Dining', 4.5, 30, 160000),
  ('The Rooftop Ha Noi', 'Ha Noi', 'Lounge, Cocktails', 'Nightlife', 4.4, 40, 800000),
  ('Madame Lan', 'Da Nang', 'Central Vietnamese', 'Dining', 4.8, 30, 350000)
ON CONFLICT (name, city) DO NOTHING;

INSERT INTO menu_items (restaurant_id, name, price, is_veg)
SELECT r.id, v.item_name, v.price, v.is_veg
FROM restaurants r
JOIN (VALUES
  ('Pho Hoa Pasteur', 'Pho Dac Biet', 85000, FALSE),
  ('Pho Hoa Pasteur', 'Pho Tai Nam', 75000, FALSE),
  ('Pho Hoa Pasteur', 'Goi Cuon Chay', 45000, TRUE),
  ('Pizza 4P''s Ben Thanh', 'Burrata Parma Ham Pizza', 290000, FALSE),
  ('Pizza 4P''s Ben Thanh', 'Four Cheese Pizza', 240000, TRUE),
  ('Pizza 4P''s Ben Thanh', 'Crab Tomato Cream Pasta', 250000, FALSE),
  ('Banh Mi Huynh Hoa', 'Banh Mi Thap Cam', 68000, FALSE),
  ('Banh Mi Huynh Hoa', 'Pate Box', 95000, FALSE),
  ('Banh Mi Huynh Hoa', 'Tra Tac', 20000, TRUE),
  ('Bun Cha Huong Lien', 'Bun Cha Dac Biet', 65000, FALSE),
  ('Bun Cha Huong Lien', 'Nem Cua Be', 40000, FALSE),
  ('Bun Cha Huong Lien', 'Tra Da', 10000, TRUE),
  ('The Rooftop Ha Noi', 'Classic Mojito', 180000, TRUE),
  ('The Rooftop Ha Noi', 'Truffle Fries', 140000, TRUE),
  ('The Rooftop Ha Noi', 'Grilled Wagyu Skewers', 360000, FALSE),
  ('Madame Lan', 'Mi Quang Ga', 75000, FALSE),
  ('Madame Lan', 'Banh Xeo Mien Trung', 95000, FALSE),
  ('Madame Lan', 'Goi Buoi Chay', 85000, TRUE)
) AS v(rest_name, item_name, price, is_veg)
ON r.name = v.rest_name
ON CONFLICT (restaurant_id, name) DO NOTHING;
