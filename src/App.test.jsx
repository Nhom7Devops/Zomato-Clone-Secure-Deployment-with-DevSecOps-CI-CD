import { render, screen, waitFor } from "@testing-library/react";
import { vi } from "vitest";
import App from "./App";

beforeEach(() => {
  globalThis.fetch = vi.fn().mockResolvedValue({
    ok: true,
    json: async () => ({ restaurants: [] }),
  });
});

afterEach(() => {
  vi.restoreAllMocks();
});

test("trang chủ hiển thị tiêu đề và các khối chính", async () => {
  const { container } = render(<App />);
  expect(screen.getByText(/Discover the best food/i)).toBeInTheDocument();
  expect(container.querySelector(".App").children.length).toBe(8);
  await waitFor(() => expect(globalThis.fetch).toHaveBeenCalled());
});
