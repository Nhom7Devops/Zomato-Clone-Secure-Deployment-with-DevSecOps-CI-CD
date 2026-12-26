import "@testing-library/jest-dom";
import { render, screen } from "@testing-library/react";
import App from "./App";

test("trang chủ hiển thị tiêu đề và các khối chính", () => {
  const { container } = render(<App />);
  expect(screen.getByText(/Discover the best food/i)).toBeInTheDocument();
  expect(container.querySelector(".App").children.length).toBe(7);
});
