# Báo cáo bảo mật - Zomato Clone

**Đối tượng:** bản phát hành `4-1164128` (build #4 của pipeline GitOps, 26/12/2026), commit `1164128` trên `master` (PR #31), image `iamduy06/zomato@sha256:57412b6a828bef9589acfc842e7c44fc9ef9a00989e625fd258cee646f3aa6ac`.

**Nguồn số liệu:**

| Ký hiệu | Nguồn | Áp dụng cho |
|---|---|---|
| **[A]** | Quét lại ngày 26/12/2026 trên máy cá nhân, đúng commit và digest ở trên, cùng tham số chặn với `Jenkinsfile`. Trivy 0.77.0 (dữ liệu CVE 26/12/2026 07:15 UTC), Gitleaks 8.30.1 | Trivy, Gitleaks, ESLint, Jest |
| **[B]** | Build `zomato #17` của pipeline cũ (06/12/2026, commit `6ad45ac`) | SonarQube, OWASP Dependency-Check |

> Số liệu [B] cần thay bằng kết quả của build #4 (trang SonarQube và mục Build Artifacts trên Jenkins). Số liệu [A] có thể lệch nhẹ so với artifact của build #4 nếu phiên bản Trivy hoặc dữ liệu CVE khác nhau.

## 1. Kết luận chính

- **Image đang phát hành không có lỗ hổng HIGH/CRITICAL nào mà Trivy phát hiện được.** Thư viện chạy thật cũng sạch.
- **Còn 20 phát hiện (1 Critical, 19 High) ở công cụ build**, chủ yếu kéo theo từ `react-scripts 5.0.1`. Chúng không có trong image, nhưng vẫn là rủi ro cho máy build.
- **Cần xử lý sớm: Node.js 20 đã hết hỗ trợ từ 30/04/2026.** Image đang chạy Node 20.20.2 và Trivy không cảnh báo việc này (xem mục 3.3). Dockerfile đã đổi sang `node:24-alpine`, có hiệu lực từ bản phát hành kế tiếp.
- **Pipeline đã chuyển từ báo cáo sang chặn.** Lỗ hổng HIGH/CRITICAL đã có bản vá trong image hoặc thư viện chạy thật sẽ làm build dừng trước khi đẩy image.

**Đã sửa sau bản `4-1164128`, chờ phát hành.** Kết quả quét lại mã nguồn ngày 26/12/2026:

| Hạng mục | Bản `4-1164128` | Phiên bản hiện tại |
|---|---|---|
| Trivy FS đầy đủ (Critical + High) | 20 (1 + 19) | 0 (đã bỏ `react-scripts` sang Vite + Vitest) |
| Base image | `node:20-alpine` (`serve`) | `nginx/nginx-unprivileged:stable-alpine` (Alpine 3.24, Security Headers, `/healthz`) |
| Test / độ phủ dòng | 1 / 79,31% | 9 / 100% (Vitest v8) |
| Supply Chain / DAST / Runtime | Chưa có | SBOM CycloneDX, Cosign + Kyverno `verifyImages`, OWASP ZAP DAST, Falco eBPF |
| Tách mạng & Co giãn | Chưa có | NetworkPolicy (`cni0` + chặn egress) + HPA (`2 -> 5`) |
| Governance & Zero-Trust | Thủ công, state local | Renovate Bot, Caddy HTTPS Jenkins, SonarQube qua SSH tunnel, S3 AES256 + DynamoDB |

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

**Trivy Config** đạt sau khi bỏ qua 4 cảnh báo nhóm đã chấp nhận, xem mục 3.4.

**SonarQube:** build #17 đạt Quality Gate, 0 bug, 0 vulnerability, 0 hotspot, 0 code smell. Build #4 cũng đã qua Quality Gate, vì pipeline chỉ đẩy image và ghi nhánh `gitops` sau khi cổng này đạt; số liệu chi tiết của build #4 chưa được chép vào đây.

**Kiểm tra mã [A]:** ESLint không có lỗi. Jest có 1 test, đạt; độ phủ dòng 79,31%, độ phủ nhánh 43,75%. Build #17 chưa có test. Số trên SonarQube có thể khác vì `sonar-project.properties` loại `index.js` và `data.js` khỏi coverage.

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

**Cách đếm của OWASP:** 9 phát hiện High thực chất chỉ ứng với 4 lỗ hổng, vì `underscore` (CVE-2026-27601) bị đếm 6 lần: gói `underscore:1.13.6` trong `package-lock.json` và 5 file trong `node_modules/underscore` (`index.js`, `underscore-esm.js`, `underscore-esm-min.js`, `underscore-min.js`, `underscore-umd.js`). Nếu gộp theo thư viện thì còn **6 lỗ hổng Critical/High**.

**Đối chiếu với Trivy:** hai công cụ cùng báo `postcss` (CVE-2026-45623), `nth-check`, `underscore`. OWASP bỏ sót nhiều gói vì pipeline tắt nguồn `npm audit` (`--disableNodeAudit`). Phần chỉ OWASP báo gồm `ejs`, `html-minifier-terser` (đều bị NVD ghi *disputed*), `webpack-dev-server` và các lỗi mức Medium, là mức Trivy được cấu hình bỏ qua. Từ pipeline mới, OWASP chỉ quét `package-lock.json`, nên số dòng trùng của `underscore` có thể giảm.

### 3.3. Trivy Image và điểm mù Node.js

Trivy nhận diện 18 gói Alpine và 68 gói Node.js (gồm `serve 14.2.8`), không gói nào có lỗ hổng HIGH/CRITICAL.

Danh sách đó **không có bản thân Node.js**, vì image gốc `node` cài Node từ file nhị phân chứ không qua `apk`. Vì vậy kết quả 0 không nói gì về lỗ hổng của Node.js. Biến `NODE_VERSION` trong image cho thấy đang dùng 20.20.2, bản cuối của nhánh 20. Nhánh này hết hỗ trợ từ 30/04/2026 nên không còn bản vá miễn phí từ dự án Node.js. `apk upgrade` trong Dockerfile cũng không cập nhật được phần này.

### 3.4. Cảnh báo cấu hình được chấp nhận

Khai báo kèm lý do trong `.trivyignore.yaml`, thêm mục mới phải qua Pull Request.

| Mã | Mức độ | Vị trí | Nội dung | Lý do chấp nhận |
|---|---|---|---|---|
| AWS-0104 | CRITICAL | `main.tf`, `k8s.tf` | Security Group cho đi ra mọi địa chỉ | Cần tải gói, image, dữ liệu CVE và gọi GitHub, Discord |
| AWS-0107 | HIGH | `main.tf`, `k8s.tf` | Security Group cho SSH từ mọi địa chỉ | Thành viên không có IP cố định; đăng nhập chỉ bằng SSH key |

Rủi ro còn lại của AWS-0107 là cổng SSH bị dò quét, và ai có file key đều đăng nhập được từ bất kỳ đâu. Khi nhóm có IP cố định hoặc VPN thì giới hạn bằng `ssh_cidr`.

## 4. Các cổng chặn trong pipeline

| Cổng | Dừng khi | Pull Request | `master` |
|---|---|---|---|
| Gitleaks | Phát hiện secret | Có | Có |
| ESLint, Jest | Lỗi lint hoặc test | Có | Có |
| SonarQube | Không đạt `Zomato-Gate` | Có | Có |
| Trivy FS | HIGH/CRITICAL đã có bản vá trong thư viện chạy thật | Có | Có |
| Trivy Config, kubeconform | Cấu hình sai mức HIGH/CRITICAL, manifest sai schema | Có | Có |
| Trivy Image (trước khi push) | HIGH/CRITICAL đã có bản vá | Có | Có |
| OWASP Dependency-Check | Không chặn | - | Có |

Trong cụm, Kyverno chặn thêm ở `zomato-dev` và `zomato-prod`: Pod dùng image ngoài `iamduy06/zomato`, dùng tag `latest`, chạy root, cho phép leo thang đặc quyền hoặc thiếu khai báo tài nguyên.

**Giới hạn:** Trivy dùng `--ignore-unfixed`, nên lỗ hổng chưa có bản vá không làm build dừng mà chỉ hiện trong báo cáo. Bằng chứng từng cổng chặn được lỗi thật thuộc các kịch bản KB4-KB9 và KB12 trong [docs/KIEM_THU.md](docs/KIEM_THU.md), hiện chưa điền kết quả.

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

- **Thư viện npm:** chạy `npm audit fix` và nâng `react-scripts` lên 5.0.1, loại các lỗi nặng như `lodash` (code injection), `shell-quote` (command injection), `loader-utils` (prototype pollution), `pbkdf2`, `sha.js`, `form-data`, `proxy-addr`, `immer`, `tough-cookie`, `flatted`.
- **Base image:** đổi `node:16-alpine` (Node 16 hết vòng đời, Alpine 3.18.3 hết hỗ trợ) sang `node:20-alpine` (Node 20.20.2, Alpine 3.23.4). Image chạy bằng user không phải root (`USER node`) và có `HEALTHCHECK`.
- **SonarQube:** xóa thuộc tính `color` bị lặp trong `Footer.scss`, từ 1 bug còn 0 (Reliability C lên A).
- **Pipeline:** Quality Gate dừng pipeline khi không đạt; Trivy chuyển từ chỉ báo cáo sang chặn; image được quét trước khi đẩy; thêm Gitleaks và quét cấu hình; kiểm tra ngay từ Pull Request.
- **Phân loại thư viện:** chuyển công cụ build sang `devDependencies`, để cổng chặn chỉ xét thư viện chạy thật.
- **Build image:** dùng `--pull --no-cache` để `apk upgrade` luôn lấy bản vá Alpine mới.
- **Triển khai:** Jenkins không có quyền vào cụm; image cố định bằng digest; container không chạy root, hệ thống file chỉ đọc, bỏ mọi capability.

- **Bổ sung bảo mật và vận hành:**
  - **Supply Chain:** Trivy xuất SBOM CycloneDX (`sbom.cdx.json`), Cosign ký số image digest, Kyverno `zomato-image-signature` xác thực chữ ký (mặc định `Audit`, đổi `Enforce` sau khi nạp key thật).
  - **App & DAST:** Chuyển `react-scripts` sang Vite + Vitest (0 CVE, 9 test, 100% coverage), runtime Nginx Unprivileged với đủ HTTP Security Headers và `/healthz`, thêm OWASP ZAP Baseline Scan (`zap-report.*`).
  - **Runtime & Network:** Falco (`modern_ebpf`) + Falcosidekick cảnh báo về Loki/Discord, bổ sung `10.42.0.1/32` cho NetworkPolicy (`cni0` k3s), thêm HPA `2 -> 5` cho `prod`.
  - **Governance & Zero-Trust:** Renovate Bot (`renovate.json`), Caddy HTTPS cho Jenkins, đóng cổng SonarQube `9000` (xem qua SSH tunnel), Terraform Remote State trên S3 AES256 + DynamoDB lock.

## 7. Khuyến nghị

Theo thứ tự ưu tiên:

1. **Sinh cặp key Cosign thật**, nạp Jenkins Credentials (`cosign-key`, `cosign-password`), dán `cosign.pub` vào `zomato-image-signature.yaml` và chuyển `Audit -> Enforce` sau build đầu tiên đã ký.
2. **Nâng SonarQube 9.9** lên bản còn hỗ trợ, rồi bỏ công cụ `node16` trên Jenkins.
3. **Di chuyển state Terraform lên S3** (`terraform/bootstrap/`) và bật Caddy HTTPS trên máy CI (`scripts/https-ci.sh`).
4. **Cài GitHub App Mend Renovate** cho repo để tự động mở PR vá CVE định kỳ.
