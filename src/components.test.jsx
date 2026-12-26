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
