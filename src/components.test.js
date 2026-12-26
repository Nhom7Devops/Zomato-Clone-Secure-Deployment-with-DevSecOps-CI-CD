import "@testing-library/jest-dom";
import { render, screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import Header from "./components/Header/Header";
import CTA from "./components/CTA/CTA";
import Accordian from "./components/Accordian/Accordian";

test("Header: bấm nút menu để mở và đóng menu bên", async () => {
  const user = userEvent.setup();
  const { container } = render(<Header />);
  const button = container.querySelector(".hamburger");

  expect(screen.queryByText("Add restaurants")).not.toBeInTheDocument();
  await user.click(button);
  expect(screen.getByText("Add restaurants")).toBeInTheDocument();
  await user.click(button);
  expect(screen.queryByText("Add restaurants")).not.toBeInTheDocument();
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

test("Accordian: bấm tiêu đề để hiện và ẩn nội dung", async () => {
  const user = userEvent.setup();
  render(<Accordian question={{ title: "Câu hỏi", infos: "Trả lời" }} />);

  expect(screen.queryByText("Trả lời")).not.toBeInTheDocument();
  await user.click(screen.getByText("Câu hỏi"));
  expect(screen.getByText("Trả lời")).toBeInTheDocument();
  await user.click(screen.getByText("Câu hỏi"));
  expect(screen.queryByText("Trả lời")).not.toBeInTheDocument();
});
