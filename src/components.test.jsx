import { render, screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import Header from "./components/Header/Header";
import Card from "./components/Card/Card";
import Collection from "./components/Collections/Collection";
import Cities from "./components/Cities/Cities";
import CTA from "./components/CTA/CTA";
import AccContainer from "./components/AccContainer/AccContainer";
import Accordian from "./components/Accordian/Accordian";
import Footer from "./components/Footer/Footer";
import Restaurants from "./components/Restaurants/Restaurants";
import { vi } from "vitest";

afterEach(() => {
  vi.restoreAllMocks();
});

test("Header: hiển thị tiêu đề, ô tìm kiếm, chọn thành phố và mở/đóng menu bên", async () => {
  const user = userEvent.setup();
  const { container } = render(<Header />);
  const button = container.querySelector(".hamburger");

  expect(screen.getByText(/Discover the best food/i)).toBeInTheDocument();
  expect(
    screen.getByPlaceholderText("Search for restaurant, cuisine or a dish"),
  ).toBeInTheDocument();
  const citySelect = screen.getByRole("combobox");
  await user.selectOptions(citySelect, "Mumbai");
  expect(citySelect).toHaveValue("Mumbai");

  expect(screen.queryByText("Add restaurants")).not.toBeInTheDocument();
  await user.click(button);
  expect(screen.getByText("Add restaurants")).toBeInTheDocument();
  await user.click(button);
  expect(screen.queryByText("Add restaurants")).not.toBeInTheDocument();
});

test("Card: hiển thị 3 thẻ dịch vụ chính", () => {
  render(<Card />);
  expect(screen.getByText("Order Online")).toBeInTheDocument();
  expect(screen.getByText("Nightlife and Clubs")).toBeInTheDocument();
  expect(screen.getByText("Dinning")).toBeInTheDocument();
});

test("Collection: hiển thị tiêu đề và 4 bộ sưu tập", () => {
  render(<Collection />);
  expect(screen.getByText("Collection")).toBeInTheDocument();
  expect(
    screen.getByText("10 Must-Visit Places for Christmas"),
  ).toBeInTheDocument();
  expect(screen.getByText("7 Finest Buffet Places")).toBeInTheDocument();
  expect(screen.getByText("Top 8 Picturesque Cafes")).toBeInTheDocument();
  expect(screen.getByText("10 Best Luxury Dining Places")).toBeInTheDocument();
});

test("Cities: hiển thị danh sách khu vực phổ biến", () => {
  render(<Cities />);
  expect(
    screen.getByText(/Popular localities in and around/i),
  ).toBeInTheDocument();
  expect(screen.getByText("Bodakdev")).toBeInTheDocument();
  expect(screen.getByText("Navrangpura")).toBeInTheDocument();
  expect(screen.getByText("See more")).toBeInTheDocument();
});

test("CTA: chọn Phone hoặc Email thì đổi ô nhập tương ứng", async () => {
  const user = userEvent.setup();
  render(<CTA />);

  expect(screen.getByPlaceholderText("Email")).toBeInTheDocument();
  await user.click(screen.getByLabelText("Phone"));
  expect(screen.getByPlaceholderText("Number")).toBeInTheDocument();
  expect(screen.queryByPlaceholderText("Email")).not.toBeInTheDocument();
  await user.click(screen.getByLabelText("Email"));
  expect(screen.getByPlaceholderText("Email")).toBeInTheDocument();
  expect(screen.queryByPlaceholderText("Number")).not.toBeInTheDocument();
});

test("AccContainer: hiển thị các mục tùy chọn khám phá", () => {
  render(<AccContainer />);
  expect(screen.getByText("Explore options near me")).toBeInTheDocument();
  expect(screen.getByText("Popular cuisines near me")).toBeInTheDocument();
  expect(
    screen.getByText("Popular restaurant types near me"),
  ).toBeInTheDocument();
  expect(screen.getByText("Top Restaurant Chains")).toBeInTheDocument();
});

test("Accordian: bấm tiêu đề để hiện và ẩn nội dung", async () => {
  const user = userEvent.setup();
  render(<Accordian question={{ title: "Câu hỏi", infos: "Trả lời" }} />);

  expect(screen.queryByText("Trả lời")).not.toBeInTheDocument();
  await user.click(screen.getByText("Câu hỏi"));
  expect(screen.getByText("Trả lời")).toBeInTheDocument();
  await user.click(screen.getByText("Câu hỏi"));
  expect(screen.queryByText("Trả lời")).not.toBeInTheDocument();
});

test("Footer: hiển thị thông tin bản quyền và các bộ chọn ngôn ngữ/quốc gia", () => {
  render(<Footer />);
  expect(screen.getByText("ABOUT ZOMATO")).toBeInTheDocument();
  expect(screen.getByText("ZOMAVERSE")).toBeInTheDocument();
  expect(screen.getByText(/Zomato™ Ltd\. All rights reserved\./i)).toBeInTheDocument();
  expect(screen.getAllByRole("combobox")).toHaveLength(2);
});

test("Restaurants: lọc nhà hàng, xem menu, đăng nhập và đặt đơn", async () => {
  const user = userEvent.setup();
  globalThis.fetch = vi.fn(async (url, options) => {
    if (String(url).startsWith("/api/restaurants?")) {
      return {
        ok: true,
        json: async () => ({
          restaurants: [
            {
              id: 1,
              name: "Pho Hoa Pasteur",
              city: "Ho Chi Minh City",
              cuisine: "Vietnamese",
              rating: 4.7,
              delivery_time_min: 25,
              price_for_two: 180000,
            },
          ],
        }),
      };
    }
    if (String(url) === "/api/restaurants") {
      return {
        ok: true,
        json: async () => ({
          restaurants: [
            {
              id: 1,
              name: "Pho Hoa Pasteur",
              city: "Ho Chi Minh City",
              cuisine: "Vietnamese",
              rating: 4.7,
              delivery_time_min: 25,
              price_for_two: 180000,
            },
          ],
        }),
      };
    }
    if (String(url) === "/api/restaurants/1/menu") {
      return {
        ok: true,
        json: async () => ({
          items: [{ id: 10, name: "Pho Dac Biet", price: 85000 }],
        }),
      };
    }
    if (String(url) === "/api/auth/login" && options?.method === "POST") {
      return {
        ok: true,
        json: async () => ({
          token: "jwt-token",
          user: { id: 1, name: "Duy" },
        }),
      };
    }
    if (String(url) === "/api/orders" && options?.method === "POST") {
      return {
        ok: true,
        json: async () => ({
          order: { id: 42, total_amount: 85000 },
        }),
      };
    }
    return { ok: false, json: async () => ({ error: "not found" }) };
  });

  render(<Restaurants />);
  expect(await screen.findByText("Pho Hoa Pasteur")).toBeInTheDocument();

  await user.selectOptions(screen.getByLabelText("Filter by city"), "Ho Chi Minh City");
  await user.type(screen.getByPlaceholderText("Search dish or cuisine"), "Pho");
  await user.click(await screen.findByRole("button", { name: "View Menu" }));
  expect(await screen.findByText(/Pho Dac Biet/)).toBeInTheDocument();

  await user.click(screen.getByRole("button", { name: "Add" }));
  await user.type(screen.getByPlaceholderText("Account email"), "duy@example.com");
  await user.type(screen.getByPlaceholderText("Password"), "Password123!");
  await user.click(screen.getByRole("button", { name: "Sign In" }));
  expect(await screen.findByText(/Signed in: Duy/)).toBeInTheDocument();

  await user.click(screen.getByRole("button", { name: "Place Order" }));
  expect(await screen.findByText(/Order #42 placed/)).toBeInTheDocument();

  await user.click(screen.getByRole("button", { name: "Close" }));
  expect(screen.queryByText(/– Menu/)).not.toBeInTheDocument();
});

test("Restaurants: hiển thị trạng thái offline khi API không khả dụng", async () => {
  globalThis.fetch = vi.fn().mockRejectedValue(new Error("offline"));
  render(<Restaurants />);
  expect(
    await screen.findByText(/Live ordering API is currently offline/i),
  ).toBeInTheDocument();
});
