# Báo cáo bảo mật - Zomato Clone

> Số liệu lấy từ **Jenkins build `zomato #17`** (06/12/2026, 08:03 UTC, kết quả SUCCESS), commit `6ad45ac` trên nhánh `master` (PR #18). Các file gốc nằm ở mục Build Artifacts của build #17.

> **Lưu ý:** số liệu dưới đây thuộc pipeline cũ. Pipeline mới có thêm Gitleaks, quét cấu hình, và Trivy chặn thay vì chỉ báo cáo (xem `Jenkinsfile`). Cần cập nhật báo cáo sau build đầu tiên của pipeline mới.

## 1. Công cụ và phạm vi

| Công cụ | Đối tượng quét | Cấu hình trong pipeline |
|---|---|---|
| **SonarQube** | Thư mục `src` (1.233 dòng: 507 JS, 726 CSS, 20 file) | Quality Gate `Zomato-Gate`, `abortPipeline: true` (pipeline dừng nếu gate không đạt) |
| **OWASP Dependency-Check** 13.0.0 | Toàn bộ thư mục dự án sau `npm install` (`package-lock.json` và `node_modules`) | Nguồn NVD (cập nhật 06/12/2026), tắt `npm audit` / `yarn audit`, xuất mọi định dạng |
| **Trivy FS** | `package-lock.json` | Chỉ lấy mức HIGH, CRITICAL |
| **Trivy Image** | `iamduy06/zomato:latest` (Node 20.20.2, Alpine 3.23.4) | Chỉ lấy mức HIGH, CRITICAL |

Stack hiện tại: `react-scripts 5.0.1`, base image `node:20-alpine` (cả stage build lẫn stage chạy), image chạy bằng user `node`, chỉ chứa `serve` và thư mục `build/`.

## 2. Tổng quan kết quả mới nhất (build #17)

| Công cụ | Critical | High | Medium | Ghi chú |
|---|---|---|---|---|
| SonarQube | 0 | 0 | 0 | Quality Gate **OK**, 0 bug, 0 vulnerability, 0 hotspot, 0 code smell |
| Trivy FS | 1 | 16 | - | 17 phát hiện, 6 thư viện, toàn bộ ở `package-lock.json` |
| Trivy Image | 0 | 0 | - | Cả gói Alpine lẫn gói Node.js trong image đều sạch |
| OWASP Dependency-Check | 2 | 9 | 8 | 19 phát hiện, 14 mã CVE, 6 thư viện |

**SonarQube:** Security A, Reliability A, Maintainability A, duplication 0%, coverage 0% (dự án chưa có test nên không có số liệu coverage, không phải lỗi). Bug Major duy nhất trước đây (`Unexpected duplicate "color"` trong `src/components/Footer/Footer.scss`) đã ở trạng thái **CLOSED / FIXED**.

**Cách đếm của OWASP:** 9 phát hiện High thực chất chỉ ứng với 4 lỗ hổng, vì `underscore` (CVE-2026-27601) bị đếm 6 lần: gói `underscore:1.13.6` trong `package-lock.json` và 5 file trong `node_modules/underscore` (`index.js`, `underscore-esm.js`, `underscore-esm-min.js`, `underscore-min.js`, `underscore-umd.js`). Nếu gộp theo thư viện thì còn **6 lỗ hổng Critical/High**.

## 3. Chi tiết lỗ hổng còn tồn tại

### 3.1. Trivy FS (17 phát hiện)
| CVE / GHSA | Thư viện | Phiên bản | Bản vá | Mức độ | Mô tả |
|---|---|---|---|---|---|
| CVE-2026-140004 | websocket-driver | 0.7.5 | 0.8.0 | CRITICAL | Lỗi xử lý giao thức WebSocket |
| CVE-2026-140000, -140001, -140002, -140003, -140005, -144302, -144303 | websocket-driver | 0.7.5 | 0.8.0 – 0.8.3 | HIGH (7 CVE) | Lỗi xử lý giao thức WebSocket |
| GHSA-5c6j-r48x-rmvq | serialize-javascript | 4.0.0 và 6.0.2 | 7.0.3 | HIGH (2 phát hiện) | RCE qua `RegExp.flags` và `Date.prototype.toISOString` |
| CVE-2026-45623 | postcss | 7.0.39 | 8.5.12 | HIGH | Lộ thông tin và DoS qua CSS đầu vào |
| CVE-2026-73646 | postcss | 7.0.39 | 8.5.18 | HIGH | Lộ thông tin qua path traversal khi tự nạp source map |
| CVE-2026-73650 | svgo | 1.3.2 | 2.8.3 / 3.3.4 / 4.0.2 | HIGH | Lỗi trong SVG Optimizer |
| CVE-2026-84370 | svgo | 1.3.2 | 2.8.4 / 3.3.5 / 4.1.0 | HIGH | Chạy script tùy ý do lọc link chưa đủ |
| CVE-2021-3803 | nth-check | 1.0.2 | 2.0.1 | HIGH | ReDoS |
| CVE-2026-27601 | underscore | 1.13.6 | 1.13.8 | HIGH | DoS qua cấu trúc dữ liệu đệ quy trong `flatten` |
| CVE-2026-76844 | webpack-dev-middleware | 5.3.4 | 7.4.6 / 8.3.0 | HIGH | Path traversal |

### 3.2. OWASP Dependency-Check (19 phát hiện)
| CVE | Thư viện | Phiên bản | CVSS | Mức độ | Mô tả | Đánh giá |
|---|---|---|---|---|---|---|
| CVE-2023-29827 | ejs | 3.1.10 | 9.8 | CRITICAL | Template injection khi attacker kiểm soát tùy chọn render | **Nghi false positive:** NVD ghi là *disputed*, mô tả nói về bản 3.1.9, Trivy không báo |
| CVE-2026-45623 | postcss | 7.0.39 | 9.1 | CRITICAL | Lộ thông tin và DoS qua CSS đầu vào | Trùng với Trivy |
| CVE-2026-112085 | webpack-dev-server | 4.15.2 | 8.2 | HIGH | Thiếu kiểm tra origin của WebSocket | Chỉ chạy khi `npm start` (dev) |
| CVE-2022-37620 | html-minifier-terser | 6.1.0 | 7.5 | HIGH | ReDoS (qua `html-webpack-plugin 5.6.8`) | **Nghi false positive:** NVD ghi là *disputed*, Trivy không báo |
| CVE-2021-3803 | nth-check | 1.0.2 | 7.5 | HIGH | ReDoS | Trùng với Trivy |
| CVE-2026-27601 | underscore | 1.13.6 | 5.9 | HIGH (6 dòng) | DoS trong `flatten` | Trùng với Trivy; điểm CVSS 5.9 thuộc mức Medium nhưng OWASP gắn nhãn HIGH |
| CVE-2026-69153, CVE-2023-44270 | postcss | 7.0.39 | 5.3 | MEDIUM | Lỗi phân tích CSS | |
| CVE-2025-30360, CVE-2026-6402, CVE-2025-30359, CVE-2026-14631, CVE-2026-14620, CVE-2026-9595 | webpack-dev-server | 4.15.2 | 4.3 – 6.5 | MEDIUM (6 CVE) | Lộ mã nguồn qua cross-origin, DoS, lộ endpoint nội bộ, lỗi proxy | Chỉ chạy khi `npm start` (dev) |

### 3.3. Đối chiếu hai công cụ
- **Cả hai cùng báo:** `postcss` (CVE-2026-45623), `nth-check`, `underscore`.
- **Chỉ Trivy báo:** `websocket-driver`, `serialize-javascript`, `svgo`, `webpack-dev-middleware`. OWASP bỏ sót vì pipeline tắt nguồn `npm audit` (`--disableNodeAudit`), chỉ còn dựa vào NVD.
- **Chỉ OWASP báo:** `ejs`, `html-minifier-terser` (đều bị NVD ghi *disputed*), `webpack-dev-server`, và các lỗi mức Medium (Trivy được cấu hình bỏ qua Medium).

## 4. Nhận xét
- **Runtime sạch:** toàn bộ lỗ hổng còn lại nằm trong chuỗi phụ thuộc lúc build/dev của `react-scripts 5.0.1` (webpack, webpack-dev-server, svgo, postcss...). Image chạy thật chỉ chứa `serve` và file tĩnh đã build, Trivy Image xác nhận **0 lỗ hổng HIGH/CRITICAL**. Rủi ro thực tế khi chạy app vì vậy thấp hơn nhiều so với số lượng phát hiện.
- **Trivy FS tăng từ 9 lên 17 không phải do code thay đổi:** 9 phát hiện cũ vẫn còn nguyên. 8 phát hiện mới đều thuộc `websocket-driver 0.7.5` (1 Critical, 7 High), do các CVE-2026-1400xx/1443xx được công bố sau đợt quét 01/12. Bản 0.7.5 là bản đã nâng ở đợt trước; giờ cần lên 0.8.x.
- **OWASP giữ nguyên 19 phát hiện, 14 CVE:** chỉ đổi cách phân loại. 6 dòng `underscore` chuyển từ Medium lên High do nguồn dữ liệu chấm lại mức độ, nên High từ 3 lên 9 và Medium từ 14 xuống 8.
- **`react-scripts` không còn để nâng:** dự án đã ở 5.0.1, bản cuối của Create React App (đã ngừng phát triển). Muốn loại hết các lỗi trên phải dùng `overrides` trong `package.json` hoặc chuyển sang công cụ build khác.
- **Pipeline chưa chặn theo lỗ hổng:** Quality Gate đã chặn được (`abortPipeline: true`), nhưng Trivy có `|| true` và OWASP không đặt ngưỡng `failBuildOnCVSS`. Build xanh chỉ có nghĩa là đã quét xong, chưa có nghĩa là không còn lỗ hổng.

## 5. Các biện pháp đã thực hiện
- **Thư viện npm:** chạy `npm audit fix` và nâng `react-scripts` lên 5.0.1, loại các lỗi nặng như `lodash` (code injection), `shell-quote` (command injection), `loader-utils` (prototype pollution), `pbkdf2`, `sha.js`, `form-data`, `proxy-addr`, `immer`, `tough-cookie`, `flatted`.
- **Base image:** đổi `node:16-alpine` (Node 16 hết vòng đời, Alpine 3.18.3 hết hỗ trợ) sang `node:20-alpine` (Node 20.20.2, Alpine 3.23.4). Image chạy bằng user không phải root (`USER node`) và có `HEALTHCHECK`.
- **SonarQube:** xóa thuộc tính `color` bị lặp trong `Footer.scss`, từ 1 bug còn 0 (Reliability C lên A).
- **Pipeline:** bật `abortPipeline: true` cho Quality Gate (PR #17), lưu toàn bộ báo cáo Trivy/OWASP làm artifact cho mỗi build.

## 6. Diễn biến qua các đợt quét
| Công cụ | 01/12 trước khi sửa | 01/12 sau khi sửa (build #9) | 06/12 hiện tại (build #17) |
|---|---|---|---|
| Trivy FS (Critical + High) | 89 (9 + 80) | 9 (0 + 9) | 17 (1 + 16) |
| Trivy Image (Critical + High) | 42 (1 + 41), `node:16-alpine` | 0 | 0, `node:20-alpine` |
| OWASP (Critical + High) | 46 (13 + 33) | 5 (2 + 3) | 11 (2 + 9), gộp theo thư viện còn 6 |
| OWASP (tổng phát hiện / số CVE) | 77 / 65 | 19 / 14 | 19 / 14 |
| SonarQube | Passed, 1 bug Major (Reliability C) | Passed, 0 bug (Reliability A) | Passed, 0 bug, 0 vulnerability, 0 hotspot |

## 7. Rủi ro còn lại và khuyến nghị
Thứ tự ưu tiên:

1. **Nâng các gói có bản vá tương thích bằng `overrides`** trong `package.json`: `serialize-javascript` → 7.0.3, `underscore` → 1.13.8, `websocket-driver` → 0.8.3. Sau đó chạy lại `npm run build` để kiểm tra build còn chạy, rồi quét lại.
2. **Xác nhận và ghi suppression cho false positive:** `ejs` (CVE-2023-29827) và `html-minifier-terser` (CVE-2022-37620) đều bị NVD ghi *disputed* và chỉ dùng lúc build. Đưa vào file suppression của OWASP kèm lý do thay vì để lẫn với lỗi thật.
3. **Loại chuỗi build cũ:** `postcss 7`, `svgo 1`, `nth-check 1`, `webpack-dev-server 4`, `webpack-dev-middleware 5` bị khóa bởi `react-scripts 5.0.1`. Hướng lâu dài là chuyển sang công cụ build còn được bảo trì (ví dụ Vite).
4. **Biến bước quét thành cổng chặn:** đổi Trivy Image sang `--exit-code 1 --severity CRITICAL` (bỏ `|| true`), thêm `--failOnCVSS 9` cho OWASP để pipeline dừng khi image chạy thật có lỗi nghiêm trọng.
5. **Bật lại nguồn npm cho OWASP** (bỏ `--disableNodeAudit`) để hai công cụ cho kết quả sát nhau hơn.
6. **Quét định kỳ:** như đợt `websocket-driver` cho thấy, CVE mới vẫn xuất hiện dù code không đổi. Nên chạy pipeline theo lịch (ví dụ hằng tuần) để cập nhật báo cáo.
