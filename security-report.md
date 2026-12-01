# Báo cáo bảo mật - Zomato Clone

## 1. Công cụ và phạm vi
- **SonarQube:** phân tích mã tĩnh (project Zomato Clone, khoảng 1,2k dòng).
- **OWASP Dependency-Check:** quét thư viện, chạy trên Jenkins (project `zomato #9`), nguồn dữ liệu NVD. Phạm vi gồm `package-lock.json` và `node_modules`.
- **Trivy:** quét mã nguồn (`package-lock.json`) và image `node:16-alpine`.
- **npm audit:** đối chiếu thư viện npm.
- **Mốc quét OWASP:** trước khi sửa lúc 08:18 GMT, sau khi sửa lúc 12:57 GMT, cùng ngày 1/12/2026.

## 2. Tổng quan trước khi sửa

Số phát hiện mức Critical và High:

| Công cụ | Critical | High |
|---|---|---|
| OWASP Dependency-Check | 13 | 33 |
| Trivy FS (`package-lock.json`) | 9 | 80 |
| Trivy Image (`node:16-alpine`) | 1 | 41 |
| npm audit | 8 | 58 |

Mức Medium và Low (chỉ OWASP và npm audit thống kê):

| Công cụ | Medium | Low |
|---|---|---|
| OWASP Dependency-Check | 29 | 2 |
| npm audit | 129 | 9 |

SonarQube: 1 issue mức Major, không có Blocker hay Critical.

Ghi chú:
- **Trivy FS:** 89 phát hiện (76 mã CVE khác nhau), toàn bộ nằm ở `package-lock.json`.
- **Trivy Image:** 42 phát hiện (23 mã CVE khác nhau): 6 HIGH ở gói hệ điều hành Alpine, 35 HIGH và 1 CRITICAL ở gói Node.js trong image.
- **npm audit:** tổng 204 lỗ hổng.
- **OWASP:** 77 phát hiện (65 mã CVE khác nhau, 41 thư viện). Mức độ lấy theo CVSS v3, nếu thiếu thì dùng v4 hoặc v2. Lỗi nặng nhất gồm lodash CVE-2026-4800 (xuất hiện ở 4 vị trí), immer, shell-quote, sha.js, flatted, tough-cookie, postcss.
- **SonarQube:** Quality Gate Passed. Issue duy nhất là Bug mức Major: `Unexpected duplicate "color"` tại `src/components/Footer/Footer.scss` dòng 66. Vulnerabilities: 0 (hạng A), Security Hotspots Reviewed: hạng A, Code Smells: 0 (hạng A), Reliability: hạng C.

## 3. Chi tiết CVE tiêu biểu

### 3.1. Đã sửa
| CVE | Thư viện / Image | Phiên bản | Mức độ | Mô tả | Cách khắc phục | Trạng thái |
|---|---|---|---|---|---|---|
| CVE-2026-4800 | lodash (OWASP) | 4.17.21 | CRITICAL (9.8) | Code injection. Xuất hiện ở 4 vị trí: `lodash.js`, `lodash.min.js`, `lodash.template 4.5.0` (qua `workbox-build`), `lodash 4.17.21` (qua `webpack-manifest-plugin`) | Nâng lodash và các gói kéo theo lên bản đã vá | Đã sửa |
| CVE-2025-7783 | form-data (FS) | 2.3.3 | CRITICAL | Dùng hàm random không an toàn | Nâng lên 2.5.4 / 3.0.4 / 4.0.4 | Đã sửa |
| CVE-2022-37601 | loader-utils (FS) | 1.2.3 | CRITICAL | Prototype pollution trong parseQuery | Nâng lên 1.4.1 / 2.0.3 | Đã sửa |
| CVE-2025-6545 | pbkdf2 (FS) | 3.1.2 | CRITICAL | Trả về khóa dự đoán được | Nâng lên 3.1.3 | Đã sửa |
| CVE-2025-9288 | sha.js (FS, OWASP) | 2.4.11 | CRITICAL | Thiếu kiểm tra kiểu dữ liệu, sai hash | Nâng lên 2.4.12 | Đã sửa |
| CVE-2021-42740 | shell-quote (FS, OWASP) | 1.7.2 | CRITICAL | Command injection | Nâng lên 1.7.3 trở lên | Đã sửa |
| CVE-2026-54466 | websocket-driver (FS) | 0.7.4 | CRITICAL | Lỗi xử lý giao thức WebSocket | Nâng lên 0.7.5 | Đã sửa |
| CVE-2026-90711 | proxy-addr (FS) | 2.0.7 | CRITICAL | Giả mạo IP qua IPv4-mapped IPv6 | Nâng lên 2.0.8 | Đã sửa |
| CVE-2026-59873 | tar (Image) | 6.1.11 | CRITICAL | DoS qua gzip bomb | Nâng lên 7.5.19 | Đã sửa |
| CVE-2024-6119 | libssl3 / libcrypto3 (Image) | 3.1.2-r0 | HIGH | DoS khi kiểm tra X.509 | Nâng lên 3.1.7-r0 (đổi base image) | Đã sửa |
| CVE-2025-26519 | musl (Image) | 1.2.4-r1 | HIGH | Ghi ngoài vùng nhớ | Nâng lên 1.2.4-r3 (đổi base image) | Đã sửa |
| CVE-2020-11023 | jQuery trong `live.bundle.js` (OWASP) | - | MEDIUM (6.1) | XSS. Có trong danh sách CISA KEV (khai thác thực tế, thêm ngày 2025-01-23) | Nâng jQuery lên 3.5.0 trở lên | Đã sửa |

### 3.2. Còn tồn tại (OWASP, quét 12:57 GMT)
| CVE | Thư viện | Phiên bản | Mức độ | Mô tả | Hướng xử lý | Trạng thái |
|---|---|---|---|---|---|---|
| CVE-2023-29827 | ejs | 3.1.10 | CRITICAL (9.8) | Template injection khi attacker kiểm soát tùy chọn render. NVD ghi là disputed, mô tả nói lỗi ở bản 3.1.9 trong khi bản đang dùng là 3.1.10 | Nhiều khả năng false positive. Xác nhận cách dùng `ejs`, nếu đúng thì đưa vào file suppression của OWASP kèm lý do | Nghi false positive |
| CVE-2026-45623 | postcss | 7.0.39 | CRITICAL (9.1) | Path traversal, lộ thông tin | Loại bỏ postcss 7 qua việc nâng hoặc thay `react-scripts` | Chưa sửa |
| CVE-2026-112085 | webpack-dev-server | 4.15.2 | HIGH (8.2) | Thiếu kiểm tra origin của WebSocket | Cần bản vá cao hơn 4.15.2, xử lý cùng `react-scripts` | Chưa sửa |
| CVE-2022-37620 | html-minifier-terser | 6.1.0 | HIGH (7.5) | ReDoS (thuộc nhánh `html-webpack-plugin`) | Xử lý cùng `react-scripts` | Chưa sửa |
| CVE-2021-3803 | nth-check | 1.0.2 | HIGH (7.5) | ReDoS | Xử lý cùng `react-scripts` (qua `svgo`) | Chưa sửa |

## 4. Nhận xét
- **Lỗi nguy hiểm thật sự:** `shell-quote` (command injection), `lodash` (code injection), `loader-utils` (prototype pollution), `pbkdf2` và `sha.js` (liên quan mật mã) và `tar` trong image. Tất cả đã được xử lý.
- **Nguồn gốc chính của lỗi FS:** các gói phụ thuộc của `react-scripts` và `webpack-dev-server` (công cụ build, dev). Nhiều khả năng phần lớn nằm ở môi trường build chứ không chạy ở môi trường chạy thật, nên rủi ro thực tế thấp hơn số lượng gợi ý. Nhận định này cần xác nhận bằng `npm ls --omit=dev`.
- **Image:** base image `node:16-alpine` dùng Alpine 3.18.3 đã hết hỗ trợ (EOSL) và Node 16 đã hết vòng đời. Đây là nguyên nhân chính của lỗi ở image.
- **OWASP sau khi sửa:** còn 19 phát hiện (14 mã CVE, 11 thư viện): 2 Critical, 3 High, 14 Medium, không còn Low. Phát hiện Medium gồm 6 của `webpack-dev-server`, 2 của `postcss` và 6 dòng của `underscore` (cùng một CVE-2026-27601, xuất hiện ở gói chính và 5 file trong `node_modules/underscore`).
- **Nâng `webpack-dev-server` chưa đủ:** bản 3.2.1 có 7 CVE (1 High, 6 Medium), bản 4.15.2 vẫn còn đủ 7 CVE đó.
- **CVE mới xuất hiện sau khi sửa:** `CVE-2026-27601` (underscore) và `CVE-2023-29827` (ejs), có thể do `npm audit fix` kéo phiên bản mới vào.
- **Đối chiếu OWASP và Trivy:** `nth-check`, `postcss` và `underscore` còn xuất hiện ở cả hai công cụ. `serialize-javascript`, `svgo` và `webpack-dev-middleware` chỉ còn ở Trivy FS.
- **Nghi false positive:** `ejs` (xem mục 3.2). Các lỗi chỉ ảnh hưởng gói dev (webpack-dev-server, babel, jest) không được đưa vào bản production cũng có thể coi là rủi ro thấp sau khi xác nhận.

## 5. Các biện pháp đã thực hiện
- **Thư viện npm:** chạy `npm audit fix`, giảm Trivy FS từ 89 xuống 9 phát hiện, không còn CRITICAL.
- **Base image:** đổi Alpine 3.18.3 (hết hỗ trợ) sang Alpine 3.23.4, Trivy Image từ 42 xuống 0 phát hiện.
- **SonarQube:** xóa thuộc tính `color` bị lặp tại `src/components/Footer/Footer.scss` dòng 66, từ 1 bug còn 0 bug.
- **OWASP Dependency-Check:** tổng phát hiện từ 77 xuống 19, Critical+High từ 46 xuống 5 (2 Critical + 3 High). Lỗ hổng lodash, immer, shell-quote, sha.js, flatted, tough-cookie đã hết.
- **Còn lại ở Trivy FS:** 9 HIGH trong `package-lock.json`: nth-check, postcss (2), serialize-javascript, svgo (2), underscore, webpack-dev-middleware. Đều là gói build/dev, chưa xử lý.

## 6. So sánh trước / sau
| Công cụ | Trước | Sau |
|---|---|---|
| Trivy FS (Critical+High) | 89 (9 + 80) | 9 (0 + 9) |
| Trivy Image (Critical+High) | 42 (1 + 41) | 0 |
| OWASP (Critical+High) | 46 (13 + 33) | 5 (2 + 3) |
| OWASP (tổng phát hiện) | 77 | 19 |
| OWASP (số mã CVE) | 65 | 14 |
| SonarQube | Passed, 1 bug Major (Reliability C) | Passed, 0 bug (Reliability A) |

## 7. Rủi ro còn lại và khuyến nghị
Thứ tự ưu tiên:

1. **Xác nhận `ejs` (CVE-2023-29827):** kiểm tra dự án có dùng `ejs` ở runtime không và có để người dùng điều khiển tùy chọn render không. Nếu không, ghi vào file suppression của OWASP kèm lý do.
2. **Loại bỏ chuỗi build cũ:** nâng hoặc thay `react-scripts` (hoặc chuyển sang công cụ build khác) để loại `webpack-dev-server`, `postcss` 7, `nth-check`, `html-minifier-terser` và `svgo`. Đây là nguồn của phần lớn 5 phát hiện Critical/High còn lại của OWASP và 9 HIGH còn lại của Trivy.
3. **Xác nhận phạm vi production:** chạy `npm ls --omit=dev <tên gói>` hoặc `npm audit --omit=dev` để biết lỗi nào thực sự nằm trong bản chạy thật.
4. **Nâng Node:** chuyển từ Node 16 (đã hết vòng đời) lên bản LTS còn hỗ trợ cùng với việc nâng base image.
5. **Cập nhật `underscore`** (CVE-2026-27601, Medium) khi nâng các gói phụ thuộc.
6. **Quét lại và cập nhật số liệu:** chạy lại `npm audit` sau các thay đổi trên, và duy trì quét OWASP, Trivy định kỳ để theo dõi CVE mới.
