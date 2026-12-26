# Báo cáo bảo mật - Zomato Clone

Đối tượng: bản phát hành `4-1164128` (build #4 của pipeline GitOps, 26/12/2026), commit `1164128` trên `master` (PR #31), image `iamduy06/zomato@sha256:57412b6a828bef9589acfc842e7c44fc9ef9a00989e625fd258cee646f3aa6ac`, và kết quả quét cục bộ của phiên bản hiện tại (frontend Vite/Nginx + backend Node.js 24/PostgreSQL).

Nguồn số liệu:

| Ký hiệu | Nguồn | Áp dụng cho |
|---|---|---|
| **[A]** | Quét lại ngày 26/12/2026 trên máy cá nhân, đúng commit và digest ở trên, cùng tham số chặn với `Jenkinsfile`. Trivy 0.77.0 (dữ liệu CVE 26/12/2026 07:15 UTC), Gitleaks 8.30.1 | Trivy, Gitleaks, ESLint, Jest |
| **[B]** | Build `zomato #17` của pipeline cũ (06/12/2026, commit `6ad45ac`) | SonarQube, OWASP Dependency-Check |

> Số liệu [B] cần thay bằng kết quả của build #4 (trang SonarQube và mục Build Artifacts trên Jenkins). Số liệu [A] có thể lệch nhẹ so với artifact của build #4 nếu phiên bản Trivy hoặc dữ liệu CVE khác nhau.

## 1. Kết luận chính

- Image đang phát hành không có lỗ hổng HIGH/CRITICAL mà Trivy phát hiện được; thư viện chạy thật sạch.
- Ở bản `4-1164128`, còn 20 phát hiện (1 Critical, 19 High) từ `react-scripts 5.0.1` trong công cụ build.
- Node.js 20 đã hết hỗ trợ từ 30/04/2026; Dockerfile hiện dùng `node:24-alpine` và `nginx/nginx-unprivileged:stable-alpine`.
- Pipeline chặn build ngay khi gặp lỗ hổng HIGH/CRITICAL đã có bản vá trước khi đẩy image.

Kết quả quét cục bộ phiên bản hiện tại (chờ phát hành):

| Hạng mục | Bản `4-1164128` | Phiên bản hiện tại |
|---|---|---|
| Trivy FS đầy đủ (Critical + High) | 20 (1 + 19) | 0 (web + backend, gồm `devDependencies`) |
| Base image | `node:20-alpine` (`serve`) | Web: `nginx/nginx-unprivileged:stable-alpine` (Alpine 3.24); API: `node:24-alpine` |
| Test / độ phủ dòng | 1 / 79,31% | Web: 11 test / 91,85%; API: 6 test / 93,33% (Vitest) |
| Supply chain, DAST, runtime | Chưa có | SBOM CycloneDX, Cosign + Kyverno `verifyImages`, OWASP ZAP DAST, Falco eBPF |
| Mạng và co giãn | Chưa có | NetworkPolicy 3 tầng (`cni0`, chặn egress), HPA 2-5 cho `prod`, PDB |
| Quản trị và state | Thủ công, state local | Renovate Bot, Caddy HTTPS Jenkins, SonarQube qua SSH tunnel, S3 `AES256` + DynamoDB, ESO (AWS SSM Parameter Store) |

Các mục 2, 3 và 5 bên dưới mô tả bản `4-1164128`. Image mới cần được quét lại sau khi phát hành.

## 2. Tổng quan kết quả

| Công cụ | Đối tượng | Critical | High | Medium | Chặn pipeline | Nguồn |
|---|---|---|---|---|---|---|
| Gitleaks | Lịch sử Git (38 commit được quét, không tính commit merge) | 0 secret | | | Có | [A] |
| Trivy FS, thư viện chạy thật | `package-lock.json`, bỏ `devDependencies` | 0 | 0 | - | Có | [A] |
| Trivy FS, đầy đủ | `package-lock.json`, gồm `devDependencies` | 1 | 19 | - | Không, để theo dõi | [A] |
| Trivy Config | Terraform, Kubernetes, Dockerfile | 0 | 0 | - | Có | [A] |
| Trivy Image | Image đã phát hành (Alpine 3.23.4) | 0 | 0 | - | Có | [A] |
| SonarQube | Thư mục `src` | 0 | 0 | 0 | Có, theo `Zomato-Gate` | [B] |
| OWASP Dependency-Check | `package-lock.json` (build #17 quét cả `node_modules`) | 2 | 9 | 8 | Không, để đối chiếu | [B] |

Trivy Config đạt sau khi thêm 3 ngoại lệ nhóm chấp nhận (mục 3.4).

SonarQube: build #17 đạt Quality Gate, 0 bug, 0 vulnerability, 0 hotspot, 0 code smell. Build #4 cũng qua Quality Gate vì pipeline chỉ đẩy image và ghi nhánh `gitops` sau khi cổng này đạt; số liệu chi tiết của build #4 chưa chép vào đây.

Kiểm tra mã [A]: ESLint không có lỗi. Ở bản `4-1164128`, Jest có 1 test đạt (độ phủ dòng 79,31%, nhánh 43,75%). Bản hiện tại dùng Vitest với 11 test frontend (91,85% dòng) và 6 test backend (93,33% dòng).

## 3. Chi tiết

### 3.1. Trivy FS: công cụ build (20 phát hiện, 8 thư viện)

| CVE / GHSA | Thư viện | Phiên bản | Bản vá | Mức độ | Mô tả |
|---|---|---|---|---|---|
| CVE-2026-140004 | websocket-driver | 0.7.5 | 0.8.0 | CRITICAL | DoS qua chuỗi byte được dựng sẵn |
| CVE-2026-140000, -140001, -140002, -140003, -140005, -144302, -144303 | websocket-driver | 0.7.5 | 0.8.0 - 0.8.3 | HIGH (7 CVE) | Chủ yếu là DoS khi xử lý giao thức WebSocket |
| CVE-2026-145165 | domutils | 1.7.0 và 2.8.0 | 4.1.0 | HIGH (2 phát hiện) | Thuật toán kém hiệu quả, **mới so với build #17** |
| CVE-2026-145164 | domutils | 2.8.0 | 4.1.0 | HIGH | Cạn bộ nhớ, **mới so với build #17** |
| GHSA-5c6j-r48x-rmvq | serialize-javascript | 4.0.0 và 6.0.2 | 7.0.3 | HIGH (2 phát hiện) | RCE qua `RegExp.flags` và `Date.prototype.toISOString` |
| CVE-2026-45623 | postcss | 7.0.39 | 8.5.12 | HIGH | Lộ thông tin và DoS qua CSS đầu vào |
| CVE-2026-73646 | postcss | 7.0.39 | 8.5.18 | HIGH | Lộ thông tin qua path traversal khi tự nạp source map |
| CVE-2026-73650 | svgo | 1.3.2 | 2.8.3 / 3.3.4 / 4.0.2 | HIGH | Lỗi trong SVG Optimizer |
| CVE-2026-84370 | svgo | 1.3.2 | 2.8.4 / 3.3.5 / 4.1.0 | HIGH | Chạy script tùy ý do lọc link chưa đủ |
| CVE-2021-3803 | nth-check | 1.0.2 | 2.0.1 | HIGH | ReDoS |
| CVE-2026-27601 | underscore | 1.13.6 | 1.13.8 | HIGH | DoS qua cấu trúc dữ liệu đệ quy |
| CVE-2026-76844 | webpack-dev-middleware | 5.3.4 | 7.4.6 / 8.3.0 | HIGH | Path traversal |

Các gói này nằm trong `devDependencies` hoặc được chúng kéo theo. Dockerfile build nhiều giai đoạn: image cuối chỉ nhận thư mục `build/` và gói `serve`, không nhận `node_modules` của dự án.

### 3.2. OWASP Dependency-Check (19 phát hiện, số liệu [B])

| CVE | Thư viện | Phiên bản | CVSS | Mức độ | Mô tả | Đánh giá |
|---|---|---|---|---|---|---|
| CVE-2023-29827 | ejs | 3.1.10 | 9.8 | CRITICAL | Template injection khi attacker kiểm soát tùy chọn render | **Nghi false positive:** NVD ghi là *disputed*, mô tả nói về bản 3.1.9, Trivy không báo |
| CVE-2026-45623 | postcss | 7.0.39 | 9.1 | CRITICAL | Lộ thông tin và DoS qua CSS đầu vào | Trùng với Trivy |
| CVE-2026-112085 | webpack-dev-server | 4.15.2 | 8.2 | HIGH | Thiếu kiểm tra origin của WebSocket | Chỉ chạy khi `npm start` (dev) |
| CVE-2022-37620 | html-minifier-terser | 6.1.0 | 7.5 | HIGH | ReDoS (qua `html-webpack-plugin 5.6.8`) | **Nghi false positive:** NVD ghi là *disputed*, Trivy không báo |
| CVE-2021-3803 | nth-check | 1.0.2 | 7.5 | HIGH | ReDoS | Trùng với Trivy |
| CVE-2026-27601 | underscore | 1.13.6 | 5.9 | HIGH (6 dòng) | DoS trong `flatten` | Trùng với Trivy; điểm CVSS 5.9 thuộc mức Medium nhưng OWASP gắn nhãn HIGH |
| CVE-2026-69153, CVE-2023-44270 | postcss | 7.0.39 | 5.3 | MEDIUM | Lỗi phân tích CSS | |
| CVE-2025-30360, CVE-2026-6402, CVE-2025-30359, CVE-2026-14631, CVE-2026-14620, CVE-2026-9595 | webpack-dev-server | 4.15.2 | 4.3 - 6.5 | MEDIUM (6 CVE) | Lộ mã nguồn qua cross-origin, DoS, lộ endpoint nội bộ, lỗi proxy | Chỉ chạy khi `npm start` (dev) |

Cách đếm của OWASP: 9 phát hiện High thực chất chỉ ứng với 4 lỗ hổng, vì `underscore` (CVE-2026-27601) bị đếm 6 lần (`package-lock.json` và 5 file trong `node_modules/underscore`). Nếu gộp theo thư viện thì còn 6 lỗ hổng Critical/High.

Đối chiếu với Trivy: hai công cụ cùng báo `postcss` (CVE-2026-45623), `nth-check` và `underscore`. OWASP bỏ sót nhiều gói vì pipeline tắt nguồn `npm audit` (`--disableNodeAudit`). Phần chỉ OWASP báo gồm `ejs`, `html-minifier-terser` (đều bị NVD ghi *disputed*), `webpack-dev-server` và các lỗi mức Medium (Trivy bỏ qua mức này theo cấu hình).

### 3.3. Trivy Image và điểm mù Node.js

Trivy nhận diện 18 gói Alpine và 68 gói Node.js (gồm `serve 14.2.8`), không gói nào có lỗ hổng HIGH/CRITICAL.

Danh sách đó **không có bản thân Node.js**, vì image gốc `node` cài Node từ file nhị phân chứ không qua `apk`. Vì vậy kết quả 0 không nói gì về lỗ hổng của Node.js. Biến `NODE_VERSION` trong image cho thấy đang dùng 20.20.2, bản cuối của nhánh 20. Nhánh này hết hỗ trợ từ 30/04/2026 nên không còn bản vá miễn phí từ dự án Node.js. `apk upgrade` trong Dockerfile cũng không cập nhật được phần này.

### 3.4. Cảnh báo cấu hình được chấp nhận

Khai báo kèm lý do trong `.trivyignore.yaml`, thêm mục mới phải qua Pull Request.

| Mã | Mức độ | Vị trí | Nội dung | Lý do chấp nhận |
|---|---|---|---|---|
| AWS-0104 | CRITICAL | `main.tf`, `k8s.tf` | Security Group cho đi ra mọi địa chỉ | Cần tải gói, image, dữ liệu CVE và gọi GitHub, Discord |
| AWS-0107 | HIGH | `main.tf`, `k8s.tf` | Security Group cho SSH từ mọi địa chỉ | Thành viên không có IP cố định; đăng nhập chỉ bằng SSH key |
| AWS-0132 | HIGH | `bootstrap/main.tf` | S3 mã hóa bằng SSE-S3 thay vì KMS CMK | Tiết kiệm chi phí CMK (~1 USD/tháng); bucket vẫn mã hóa `AES256`, bật versioning, chặn public và bắt buộc TLS |

Rủi ro còn lại của AWS-0107 là cổng SSH bị dò quét, và ai có file key đều đăng nhập được từ bất kỳ đâu. Khi nhóm có IP cố định hoặc VPN thì giới hạn bằng `ssh_cidr`.

## 4. Các cổng chặn trong pipeline

| Cổng | Dừng khi | Pull Request | `master` |
|---|---|---|---|
| Gitleaks | Phát hiện secret | Có | Có |
| ESLint, Vitest | Lỗi lint hoặc test (web và API) | Có | Có |
| SonarQube | Không đạt `Zomato-Gate` | Có | Có |
| Trivy FS | HIGH/CRITICAL đã có bản vá (gồm `devDependencies`) | Có | Có |
| Trivy Config, kubeconform | Cấu hình sai mức HIGH/CRITICAL, manifest sai schema | Có | Có |
| Trivy Image (trước khi push) | HIGH/CRITICAL đã có bản vá | Có | Có |
| SBOM CycloneDX, OWASP ZAP DAST | Lưu artifact, không chặn | Có | Có |
| Cosign ký digest | Lỗi ký hoặc xác thực | - | Có |
| OWASP Dependency-Check | Không chặn | - | Có |

Trong cụm, Kyverno chặn thêm ở `zomato-dev` và `zomato-prod`: Pod dùng image ngoài `iamduy06/zomato`, `iamduy06/zomato-api`, `postgres:17-alpine`, dùng tag `latest`, chạy root, cho phép leo thang đặc quyền hoặc thiếu khai báo tài nguyên.

Giới hạn: Trivy dùng `--ignore-unfixed`, nên lỗ hổng chưa có bản vá không làm build dừng mà chỉ hiện trong báo cáo. Bằng chứng từng cổng chặn được lỗi thật thuộc các kịch bản KB4-KB9 và KB12 trong [docs/KIEM_THU.md](docs/KIEM_THU.md), hiện chưa điền kết quả.

## 5. Diễn biến qua các đợt quét

| Công cụ | 01/12, trước khi sửa | 01/12, build #9 | 06/12, build #17 | 26/12, bản `4-1164128` |
|---|---|---|---|---|
| Trivy FS đầy đủ (Critical + High) | 89 (9 + 80) | 9 (0 + 9) | 17 (1 + 16) | 20 (1 + 19) |
| Trivy FS, thư viện chạy thật | Chưa tách | Chưa tách | Chưa tách | 0 |
| Trivy Image (Critical + High) | 42 (1 + 41), `node:16-alpine` | 0 | 0, `node:20-alpine` | 0, `node:20-alpine` |
| OWASP (Critical + High) | 46 (13 + 33) | 5 (2 + 3) | 11 (2 + 9) | Chưa cập nhật |
| OWASP (tổng phát hiện / số CVE) | 77 / 65 | 19 / 14 | 19 / 14 | Chưa cập nhật |
| SonarQube | Passed, 1 bug Major | Passed, 0 bug | Passed, 0 bug | Passed, chi tiết chưa cập nhật |
| Số test | 0 | 0 | 0 | 1 |

Trivy FS tăng từ 17 lên 20 do `domutils` có 3 phát hiện mới; 17 phát hiện cũ vẫn còn nguyên.

## 6. Các biện pháp đã thực hiện

- Thay `react-scripts 5.0.1` và `node:20-alpine` bằng Vite, Vitest và Node.js 24 giúp Trivy FS (gồm `devDependencies`) đạt 0 HIGH/CRITICAL cho cả frontend lẫn backend.
- Frontend dùng `nginx/nginx-unprivileged:stable-alpine` (UID 101, filesystem chỉ đọc, đủ HTTP Security Headers và `/healthz`); backend dùng `node:24-alpine` (`USER node`, gỡ `npm`, `corepack`, `yarn`).
- Xóa thuộc tính `color` bị lặp trong `Footer.scss` đưa bug SonarQube từ 1 về 0.
- Pipeline chặn build khi Quality Gate đỏ hoặc Trivy gặp CVE trước khi push, đồng thời chạy Gitleaks, Trivy Config, kubeconform, SBOM CycloneDX, OWASP ZAP DAST và ký digest bằng Cosign.
- Falco (`modern_ebpf`) và Falcosidekick gửi cảnh báo về Loki/Discord; NetworkPolicy 3 tầng (`web`, `api`, `db`) thêm `10.42.0.1/32` cho `cni0`; PostgreSQL bật `readOnlyRootFilesystem: true`.
- Cấu hình Renovate Bot (`renovate.json`), Caddy HTTPS cho Jenkins, đóng cổng SonarQube 9000 (xem qua SSH tunnel), remote state S3 `AES256` kèm DynamoDB lock và ESO đồng bộ từ AWS SSM Parameter Store (Standard Tier).

## 7. Khuyến nghị

Theo thứ tự ưu tiên:

1. Sinh cặp key Cosign thật, nạp Jenkins Credentials (`cosign-key`, `cosign-password`), dán `cosign.pub` vào `zomato-image-signature.yaml` và đổi `Audit` sang `Enforce` sau build đầu tiên đã ký.
2. Nâng SonarQube 9.9 lên bản còn hỗ trợ, rồi bỏ công cụ `node16` trên Jenkins.
3. Khởi tạo remote state S3 (`terraform/bootstrap/`) và bật Caddy HTTPS trên máy CI (`scripts/https-ci.sh`).
4. Cài GitHub App Mend Renovate cho repo để tự mở PR cập nhật gói định kỳ.
