# BÁO CÁO ĐỒ ÁN CUỐI KỲ

Môn học: NT548 - Công nghệ DevOps và ứng dụng
Đề tài: Xây dựng quy trình DevSecOps cho ứng dụng Zomato Clone theo mô hình GitOps với Jenkins và Argo CD
Nhóm thực hiện: (họ tên và MSSV từng thành viên)
Giảng viên hướng dẫn: (họ tên)

> Bản nháp. Các ô ngoặc vuông `[...]` cần nhóm bổ sung số đo và ảnh chụp sau khi chạy trên AWS. Xóa khối ghi chú này trước khi nộp.

## CHƯƠNG 1. MỞ ĐẦU

### 1.1. Lý do chọn đề tài

Ở phiên bản đầu của đồ án, một máy EC2 đảm nhận toàn bộ công việc: Jenkins build image, đẩy lên Docker Hub rồi chạy thẳng `kubectl apply` vào cụm k3s trên cùng máy. Cách triển khai này bộc lộ bốn vấn đề lớn.

1. Jenkins giữ kubeconfig quản trị cụm nên ai chiếm được Jenkins sẽ chiếm luôn môi trường chạy thật.
2. Trivy chỉ xuất báo cáo mà không chặn build, và image chỉ được quét sau khi đã đẩy lên Docker Hub.
3. Code merge xong lên thẳng bản người dùng thấy, không qua môi trường thử nghiệm.
4. Jenkins, SonarQube, k3s và các công cụ giám sát chạy chung 8GB RAM nên tranh tài nguyên.

Đề tài thiết kế lại quy trình để giải quyết bốn vấn đề trên.

### 1.2. Mục tiêu

| Mã | Mục tiêu | Giải quyết vấn đề |
|---|---|---|
| MT1 | CI không có quyền truy cập cụm; triển khai theo GitOps | 1 |
| MT2 | Mọi cổng bảo mật đều chặn được ngay từ Pull Request | 2 |
| MT3 | Tách môi trường `dev` và `prod`, bản `prod` cần người duyệt | 3 |
| MT4 | Tách máy CI và máy Kubernetes, tạo bằng Terraform | 4 |
| MT5 | Giám sát metrics, log, trace và cảnh báo tự động | - |

### 1.3. Phạm vi

Hệ thống gồm frontend React (Vite và Nginx unprivileged), backend REST API (`backend/`, Node.js 24, Express 5, JWT, Prometheus, OpenTelemetry) và PostgreSQL 17 (migration tự động, CronJob backup hằng ngày kèm script restore). Vì phục vụ học tập nên mỗi vai trò dùng 1 EC2; `dev` và `prod` chạy chung cụm nhưng tách bằng namespace và NetworkPolicy 3 tầng.

## CHƯƠNG 2. CƠ SỞ LÝ THUYẾT

### 2.1. CI/CD và DevSecOps

DevSecOps đưa các bước kiểm tra bảo mật lên sớm trong vòng đời phát triển (shift-left) thay vì chờ tới trước khi phát hành. Mỗi công cụ đảm nhận một lớp riêng. Gitleaks quét toàn bộ lịch sử Git để bắt secret bị commit nhầm. SonarQube (SAST) phân tích mã nguồn tĩnh tìm bug và lỗi logic, còn Trivy FS và OWASP Dependency-Check (SCA) đối chiếu thư viện phụ thuộc của cả frontend lẫn backend với cơ sở dữ liệu CVE. Ở tầng cấu hình, Trivy Config và kubeconform kiểm tra quyền hạn trong Terraform, Dockerfile và manifest Kubernetes. Với ứng dụng đang chạy, OWASP ZAP Baseline (DAST) gửi request thật tới web và API để kiểm tra security headers và lỗi phổ biến. Trước khi đưa vào cụm, image được quét lại bằng Trivy, xuất danh mục SBOM CycloneDX và ký digest bằng Cosign để chống đánh tráo artifact.

### 2.2. GitOps

GitOps dùng Git làm nguồn chân lý cho trạng thái mong muốn của hạ tầng và ứng dụng. Theo bốn nguyên tắc của OpenGitOps, toàn bộ cấu hình phải được khai báo tường minh, phiên bản hóa bất biến, tự động kéo về bởi agent trong cụm và đối chiếu liên tục để phát hiện lệch cấu hình. Ở mô hình đẩy trước đây, Jenkins giữ kubeconfig và chạy lệnh thẳng vào cụm Kubernetes nên rủi ro rất lớn nếu máy CI bị lộ. Ở mô hình kéo hiện tại, Jenkins chỉ ghi tag và digest của cả `zomato` (web) lẫn `zomato-api` (backend) vào nhánh `gitops`; Argo CD nằm trong cụm tự đọc về nên máy CI không cần quyền tới Kubernetes API.

### 2.3. Kubernetes, k3s và Kustomize

Kubernetes tự quản lý vòng đời container, cân bằng tải nội bộ và tự khôi phục khi Pod lỗi. Với cụm thử nghiệm một node 8GB RAM, bản k3s gọn hơn so với Kubernetes đầy đủ vì đóng gói control plane vào một tiến trình, tích hợp sẵn CoreDNS, bộ thực thi NetworkPolicy và tốn ít bộ nhớ hơn. Manifest được chia theo Kustomize gồm `k8s/base/` (web, API, PostgreSQL, NetworkPolicy 3 tầng) và `k8s/overlays/{dev,prod}/` ghi đè số replica, HPA, PDB, CronJob backup và tag/digest image cho từng môi trường.

### 2.4. Hạ tầng dưới dạng mã và quản lý secret

Terraform mô tả EC2, Security Group, Elastic IP, khóa SSH, IAM Role và cảnh báo ngân sách AWS Budgets dưới dạng mã khai báo. Khi có Pull Request sửa `terraform/`, workflow GitHub Actions chạy `fmt`, `validate`, `trivy config` (và `terraform plan` qua OIDC nếu đã cấu hình role AWS) trước khi merge. Remote state lưu trên S3 (SSE-S3 `AES256`, versioning, chặn public và bắt buộc TLS) kết hợp DynamoDB khóa state để tránh ghi đè. Với cấu hình Jenkins, `jenkins/casc.yaml` và `jenkins/plugins.txt` quản lý plugins, tools và Multibranch job bằng JCasC. Riêng secret ứng dụng và giám sát được lưu trên AWS SSM Parameter Store (Standard Tier, `SecureString`) và đồng bộ động vào Kubernetes bằng External Secrets Operator thông qua EC2 Instance Profile mà không lưu AWS access key tĩnh.

### 2.5. Admission control và bảo mật runtime

Quét bảo mật ở bước CI chưa đủ vì người vận hành hoặc kẻ tấn công vẫn có thể tạo Pod trực tiếp trong cụm. Kyverno chạy như Admission Webhook của Kubernetes để kiểm tra mọi yêu cầu tạo hoặc sửa Pod trước khi lưu vào etcd: `zomato-pod-security` chặn image ngoài danh sách cho phép (`iamduy06/zomato`, `iamduy06/zomato-api`, `postgres:17-alpine`), tag `latest`, chạy root hoặc thiếu `requests` CPU/RAM, còn `zomato-image-signature` kiểm chữ ký Cosign trên digest (`verifyImages`). Song song đó, Falco dùng driver `modern_ebpf` theo dõi system call ở tầng nhân Linux, bắt các hành vi như mở shell trong container, đọc `/etc/passwd`, `/etc/shadow` hoặc chạy `curl`, `wget`, `nc` lạ rồi đẩy cảnh báo qua Falcosidekick tới Loki và Discord.

### 2.6. Khả năng quan sát

Hệ thống thu thập đủ ba trụ cột metrics, log và trace phân tán. Prometheus thu metrics từ Node Exporter của hai máy, kube-state-metrics, Argo CD, Jenkins và endpoint `/metrics` của `zomato-api` (gồm `zomato_orders_created_total`). Alloy gom log của các Pod (gồm cả log JSON có `request_id` từ API và log cảnh báo Falco) đưa vào Loki. Với truy vết độ trễ, `zomato-api` gắn OpenTelemetry SDK xuất span HTTP và PostgreSQL theo chuẩn OTLP HTTP về Grafana Tempo. Tất cả hiển thị tập trung trên Grafana; Alertmanager đối chiếu luật cảnh báo rồi gửi Discord, còn Blackbox Exporter kiểm tra HTTP định kỳ mỗi 30 giây.

## CHƯƠNG 3. THIẾT KẾ HỆ THỐNG

### 3.1. Kiến trúc tổng thể

```
Pull Request -> Jenkins: chỉ chạy các cổng kiểm tra, không phát hành

Merge vào master --webhook--> Jenkins (EC2 máy CI, JCasC, Caddy HTTPS)
   |-> Gitleaks -> lint, Vitest (web + API) -> SonarQube + Quality Gate
   |-> Trivy FS (gồm devDeps), Trivy Config + kubeconform -> OWASP Dependency-Check
   |-> Build web (Nginx unprivileged) & API (Node.js 24) -> Trivy Image -> SBOM -> ZAP DAST
   |-> Push Docker Hub (digest) -> Cosign ký số digest
   |-> Ghi tag + digest vào nhánh gitops
                                   | Argo CD tự kéo về
                                   v
                    k3s (EC2 máy Kubernetes)
                      |-> zomato-dev   tự đồng bộ (NetworkPolicy 3 tầng)
                      |-> zomato-prod  chờ bấm SYNC (PDB, HPA 2-5, backup CronJob)
                      |-> Kyverno      Pod Security + verifyImages (Cosign)
                      |-> Falco eBPF   phát hiện xâm nhập -> Loki + Discord
                      |-> ESO          đồng bộ secret từ AWS SSM Parameter Store
                      |-> Prometheus, Grafana, Loki, Tempo, Alertmanager -> Discord
```

| Máy | Thành phần | Mở ra Internet |
|---|---|---|
| CI | Jenkins (JCasC), SonarQube, Docker, Trivy, Cosign, Caddy | 22, 80, 443 (Jenkins HTTPS); 9000 qua SSH tunnel |
| Kubernetes | k3s, Argo CD, Kyverno, Falco, ESO, web, API, PostgreSQL, giám sát | 22, 80, 443, 30080, 30081 |

Hai máy chỉ liên hệ trực tiếp ở một chiều: Prometheus trong cụm đọc metrics của máy CI qua mạng nội bộ. Máy CI không có kết nối nào vào cụm.

### 3.2. Pipeline CI

| Cổng | Công cụ | Dừng khi | PR | master |
|---|---|---|---|---|
| Secret | Gitleaks, quét toàn bộ lịch sử | Phát hiện secret | Có | Có |
| Chất lượng | ESLint 9, Vitest (web 11 test / 91,85%, API 6 test / 93,33% dòng) | Lỗi lint hoặc test | Có | Có |
| Mã nguồn | SonarQube | Quality Gate không đạt | Có | Có |
| Thư viện | Trivy (kể cả `devDependencies`) | HIGH/CRITICAL đã có bản vá | Có | Có |
| Cấu hình | Trivy, kubeconform | Cấu hình sai mức HIGH/CRITICAL, manifest sai schema | Có | Có |
| Thư viện (bổ sung) | OWASP Dependency-Check | Chỉ báo cáo | - | Có |
| Image | Trivy, chạy trước khi push | HIGH/CRITICAL đã có bản vá | Có | Có |
| SBOM | Trivy CycloneDX (`sbom-web.cdx.json`, `sbom-api.cdx.json`) | Lưu artifact | Có | Có |
| DAST | OWASP ZAP Baseline (`zap-report.*`, `zap-api-report.*`) | Chỉ báo cáo, lưu artifact | Có | Có |
| Phát hành và ký số | Docker Hub, Cosign ký digest, ghi nhánh `gitops` | Lỗi push hoặc ký số | - | Có |

Nhờ bỏ `react-scripts 5.0.1` sang Vite/Vitest và cập nhật OTel SDK mới trên `node:24-alpine`, cả `package-lock.json` của frontend lẫn backend đều đạt 0 lỗ hổng HIGH/CRITICAL và cổng Trivy FS quét cả `devDependencies`.

### 3.3. Triển khai với Argo CD

Pipeline ghi tag và digest vào nhánh `gitops`, trong một commit cho cả `dev` và `prod`. Dùng digest giúp cụm luôn chạy đúng image đã quét, kể cả khi tag trên Docker Hub bị ghi đè. Nhánh `gitops` được tách riêng thay vì ghi vào `master` để tránh vòng lặp kích hoạt Jenkins và giữ ruleset bắt buộc Pull Request cho `master`.

| Thuộc tính | dev | prod |
|---|---|---|
| Namespace / cổng | `zomato-dev` / `30081` | `zomato-prod` / `30080` |
| Đồng bộ | Tự động (prune, selfHeal) | Thủ công (xem APP DIFF rồi bấm SYNC) |
| Số Pod | 1 | 2 (HPA scale 2-5 khi CPU > 65%), kèm PDB |
| Image | Cùng tag và digest (web + API) | Cùng tag và digest (web + API) |

Thứ tự sync wave trong Argo CD:

| Wave | Application |
|---|---|
| 0 | `kyverno`, `external-secrets` |
| 1 | `kyverno-policies`, `external-secrets-config` |
| 2 | `zomato-dev` |
| 3 | `monitoring` |
| 4 | `blackbox`, `monitoring-config`, `loki`, `tempo` |
| 5 | `alloy`, `falco` |
| 6 | `zomato-prod` |

### 3.4. Các lớp bảo mật

| Lớp | Biện pháp | Rủi ro được giảm |
|---|---|---|
| Mã nguồn | Gitleaks, SonarQube, Renovate Bot, review bắt buộc | Lộ secret, lỗi trong mã, CVE mới phát sinh |
| Phụ thuộc, image | Trivy chặn (gồm `devDependencies`), SBOM CycloneDX, Cosign ký digest, OWASP ZAP DAST | CVE đã biết, image bị thay, thiếu security headers |
| CI | Không có kubeconfig; Jenkins qua Caddy HTTPS; bỏ PR từ fork | Chiếm cụm qua Jenkins, nghe lén mật khẩu |
| Cụm | Kyverno (Pod Security và `verifyImages`); AppProject giới hạn namespace; NetworkPolicy 3 tầng (`web`, `api`, `db` có `egress: []`); HPA và PDB cho `prod` | Pod nguy hiểm, image chưa ký, triển khai sai chỗ, lây lan giữa hai môi trường |
| Runtime | Falco (`modern_ebpf`) và Falcosidekick gửi cảnh báo về Discord và Loki | Xâm nhập, mở shell lạ, đọc file nhạy cảm trong Pod |
| Container | Nginx unprivileged (UID 101), API (`USER node`), PostgreSQL (UID 70); đều bật `readOnlyRootFilesystem`, bỏ mọi capability | Leo thang đặc quyền, tấn công XSS hoặc Clickjacking |
| Hạ tầng và state | Terraform remote state (S3 mã hóa `AES256`, DynamoDB lock) | Mất hoặc đè state, lộ `.pem` trên máy cá nhân |
| Truy cập quản trị | SSH tunnel (Argo CD, Grafana, Prometheus, Alertmanager, SonarQube) | Dò quét trang quản trị từ Internet |
| Secret | Jenkins Credentials (JCasC cho cấu hình), AWS SSM Parameter Store (Standard Tier) và External Secrets Operator | Secret trong Git, cấu hình tay |
| Tracing và DB | OpenTelemetry, Grafana Tempo, initContainer migration, CronJob backup `pg_dump` và `scripts/restore-db.sh` | Mất dữ liệu, khó truy vết độ trễ API tới DB |
| IaC | GitHub Actions Terraform CI (`fmt`, `validate`, `trivy config`, `plan` qua OIDC) | Merge Terraform lỗi không được phát hiện |

### 3.5. Giám sát và cảnh báo

```
Máy CI:   Jenkins :8080/prometheus, Node Exporter :9100 --+ (mạng nội bộ)
Cụm:      kube-state-metrics, Node Exporter, Argo CD -----+-> Prometheus -> Alertmanager -> Discord
          Blackbox gọi HTTP tới app dev/prod -------------+       |
          log của Pod (gồm Falco) -> Alloy -> Loki ---------------+-> Grafana
          OTLP Traces từ zomato-api -> Tempo ---------------------+
          Falco eBPF -> Falcosidekick -> Loki + Discord
```

| Cảnh báo | Điều kiện | Thời gian | Mức |
|---|---|---|---|
| ZomatoProdDown | Không còn Pod prod sẵn sàng | 2 phút | critical |
| ZomatoDevDown | Không còn Pod dev sẵn sàng | 2 phút | warning |
| ZomatoHttpFailed | Pod sẵn sàng nhưng HTTP lỗi | 2 phút | critical |
| ZomatoSlow | Phản hồi trung bình > 500 ms | 10 phút | warning |
| PodCrashLooping | Khởi động lại > 3 lần trong 15 phút | 5 phút | warning |
| PodMemoryHigh | RAM > 85% giới hạn | 5 phút | warning |
| NodeMemoryLow | Máy còn < 10% RAM | 5 phút | warning |
| NodeDiskLow | Ổ `/` còn < 15% | 10 phút | warning |
| JenkinsDown | Không lấy được metrics Jenkins | 5 phút | warning |
| ArgoAppDegraded | Application ở trạng thái Degraded | 5 phút | warning |

## CHƯƠNG 4. THỰC NGHIỆM VÀ ĐÁNH GIÁ

### 4.1. Môi trường

| Thành phần | Phiên bản / cấu hình |
|---|---|
| EC2 | 2 máy `m7i-flex.large`, Ubuntu 22.04, `ap-southeast-1` |
| k3s | [kết quả `kubectl version` trên máy Kubernetes] |
| Argo CD | 3.6.7 |
| Kyverno (chart) | 3.10.0 |
| Falco (chart) | 4.21.3 (`modern_ebpf` + Falcosidekick) |
| External Secrets Operator (chart) | 3.0.0 (`external-secrets.io/v1`) |
| kube-prometheus-stack (chart) | 96.10.0 |
| Loki / Alloy (chart) | 3.7.11 / 1.17.0 |
| Grafana Tempo | cấu hình tại `k8s/platform/tracing/tempo/` |
| Web / API / DB | `nginx/nginx-unprivileged:stable-alpine` (Alpine 3.24), `node:24-alpine` (Express 5), `postgres:17-alpine` |
| Công cụ quét cục bộ | Gitleaks 8.30.1, Trivy (`latest`), OWASP ZAP (`stable`), `kubeconform` v0.8.0 |
| Jenkins, SonarQube trên EC2 | [phiên bản trên máy CI] |

### 4.2. Các bước triển khai

1. Chạy `terraform/bootstrap/` một lần để tạo S3 bucket và bảng DynamoDB lock, điền `backend.hcl` rồi chạy `terraform init -backend-config=backend.hcl && terraform apply` trong `terraform/`.
2. Nạp 3 tham số `SecureString` JSON vào AWS SSM Parameter Store (`/zomato-devsecops/{platform,dev-app,prod-app}`) theo hướng dẫn trong [terraform/README.md](../terraform/README.md).
3. Chạy `scripts/https-ci.sh` và tùy chọn `scripts/jenkins-casc.sh` trên máy CI; nạp các credentials nhạy cảm vào Jenkins Credentials; xem SonarQube (9000) qua SSH tunnel.
4. Cài GitHub App Mend Renovate cho repo và bật ruleset *Require status checks* trên `master`.
5. Build `master` lần đầu để tạo nhánh `gitops`; Argo CD tự đồng bộ `external-secrets`, `zomato-dev`, `tempo` và các thành phần nền tảng.
6. Kiểm tra `zomato-dev` trên cổng 30081, mở Argo CD qua SSH tunnel, xem APP DIFF của `zomato-prod` rồi bấm SYNC. `[chèn ảnh: terraform apply, Stage View Jenkins, cây Application Argo CD, app dev/prod, trace Tempo]`

### 4.3. Kết quả kiểm thử

Chi tiết lệnh và tiêu chí đạt của 20 kịch bản nằm ở [docs/KIEM_THU.md](KIEM_THU.md). Bảng dưới tổng hợp khi nhóm điền số đo thật từ AWS:

| Mã | Nội dung kiểm thử | Kết quả | Ảnh / ghi chú |
|---|---|---|---|
| KB1 | Merge PR vào `master`, `zomato-dev` tự cập nhật | [đo thời gian] | [ảnh] |
| KB2 | SYNC `zomato-prod` không gián đoạn request | [số mã HTTP 200] | [ảnh] |
| KB3 | `git revert` trên nhánh `gitops` để rollback | [đo thời gian] | [ảnh] |
| KB4 | PR chứa token giả bị Gitleaks chặn | [đạt / chưa] | [ảnh] |
| KB5 | PR dùng `node:16-alpine` bị Trivy Image chặn | [đạt / chưa] | [ảnh] |
| KB6 | PR vi phạm Quality Gate bị SonarQube chặn | [đạt / chưa] | [ảnh] |
| KB7 | PR làm hỏng unit test bị Vitest chặn | [đạt / chưa] | [ảnh] |
| KB8 | PR bỏ `securityContext` bị Trivy Config chặn | [đạt / chưa] | [ảnh] |
| KB9 | Tạo Pod `nginx:latest` bị Kyverno từ chối | [đạt / chưa] | [ảnh] |
| KB10 | `kubectl scale` ở `dev`, Argo CD tự đưa về 1 | [đo thời gian] | [ảnh] |
| KB11 | Cho `prod` về 0 Pod, Discord nhận cảnh báo | [đo thời gian] | [ảnh] |
| KB12 | Pod `dev` gọi `prod` bị NetworkPolicy chặn | [đạt / chưa] | [ảnh] |
| KB13 | Pod dùng image chưa ký Cosign bị từ chối (`Enforce`) | [đạt / chưa] | [ảnh] |
| KB14 | Kiểm tra 7 security headers, `/healthz` và báo cáo ZAP | [đạt / chưa] | [ảnh] |
| KB15 | `kubectl exec` mở shell kích hoạt Falco -> Discord/Loki | [đạt / chưa] | [ảnh] |
| KB16 | Load test bằng `scripts/load-test.sh`, HPA scale 2-5 | [đạt / chưa] | [ảnh] |
| KB17 | Đặt đơn full-stack, lưu PostgreSQL và tăng metric | [đạt / chưa] | [ảnh] |
| KB18 | Chạy CronJob backup và khôi phục bằng `restore-db.sh` | [đạt / chưa] | [ảnh] |
| KB19 | Xem trace `zomato-api` tới `pg.query` trên Tempo | [đạt / chưa] | [ảnh] |
| KB20 | ESO đồng bộ SSM (`SecretSynced`) và PR chạy Terraform CI | [đạt / chưa] | [ảnh] |

### 4.4. So sánh trước và sau

| Tiêu chí | Bản cũ | Bản hiện tại |
|---|---|---|
| Jenkins có quyền vào cụm | Có | Không |
| Thời điểm quét image | Sau khi push | Trước khi push |
| Lỗ hổng image HIGH/CRITICAL | Chỉ báo cáo | Chặn |
| Kiểm tra ở Pull Request | Không | Có |
| Test tự động | Không có | 17 test Vitest (web 11, API 6), độ phủ dòng 91,85% và 93,33% |
| Môi trường | 1 | `dev` và `prod` |
| Rollback | Chạy lại build cũ hoặc `kubectl` | `git revert`, [KB3] giây |
| Thời gian từ merge tới khi chạy | [đo từ lịch sử Jenkins cũ] | [KB1] |
| RAM lúc build | [ảnh Grafana cũ] | [máy CI] / [máy K8s] |
| Cảnh báo sự cố | Không có | [KB11] |

## CHƯƠNG 5. KẾT LUẬN

### 5.1. Mức độ đáp ứng mục tiêu

| Mã | Mục tiêu | Trạng thái | Kịch bản chứng minh |
|---|---|---|---|
| MT1 | CI không có quyền vào cụm, triển khai GitOps | [Đạt / Một phần] | KB1, KB2, KB3, KB10 |
| MT2 | Cổng bảo mật chặn từ Pull Request | [Đạt / Một phần] | KB4-KB9, KB13, KB14, KB20 |
| MT3 | Tách `dev`/`prod`, `prod` chờ duyệt | [Đạt / Một phần] | KB2, KB12, KB16, KB17, KB18 |
| MT4 | Tách 2 máy EC2 tạo bằng Terraform | [Đạt / Một phần] | `terraform apply`, KB20 |
| MT5 | Giám sát metrics, log, trace, cảnh báo tự động | [Đạt / Một phần] | KB11, KB15, KB19 |

### 5.2. Chi phí

| Tài nguyên | Số lượng | Ghi chú chi phí |
|---|---|---|
| EC2 `m7i-flex.large` | 2 máy | Tắt cuối ngày bằng `aws ec2 stop-instances` |
| Ổ đĩa gp3 30GB | 2 ổ | Tính theo dung lượng cấp phát |
| Elastic IP / IPv4 công khai | 2 địa chỉ | Tính theo giờ |
| S3 remote state (`AES256`) + DynamoDB lock | 1 bucket, 1 bảng | Gần như 0 USD/tháng với lưu lượng đồ án |
| AWS SSM Parameter Store (Standard Tier) | 3 tham số | 0 USD/tháng (tối đa 10.000 tham số) |

Tổng chi phí thực tế sẽ tính trên AWS Pricing Calculator theo bảng giá vùng `ap-southeast-1` (USD/tháng).

### 5.3. Hạn chế

- Mỗi vai trò chỉ có một máy; máy hỏng thì dịch vụ dừng. Môi trường `dev` và `prod` chung cụm, chỉ tách bằng namespace và NetworkPolicy 3 tầng.
- Token GitHub của Jenkins là loại dài hạn, có quyền ghi cả repository.
- Kyverno bỏ qua kiểm tra khi chính nó tắt (`failurePolicy: Ignore`); `zomato-image-signature` mặc định ở `Audit` cho tới khi nhóm nạp key Cosign thật rồi đổi sang `Enforce`.
- Hạ tầng AWS vẫn dùng VPC mặc định (chưa tách Public/Private Subnet và ALB/WAF).

### 5.4. Hướng phát triển

Chuyển `zomato-image-signature` sang `Enforce` sau khi nạp key Cosign thật; dùng GitHub App thay token dài hạn; tách Custom VPC (Public/Private Subnet) kèm ALB/WAF và chuyển cụm `prod` sang EKS Multi-AZ.

## TÀI LIỆU THAM KHẢO

1. Argo CD Documentation: https://argo-cd.readthedocs.io/
2. OpenGitOps Principles: https://opengitops.dev/
3. Kyverno Documentation (`verifyImages` và Pod Security): https://kyverno.io/docs/
4. Falco Documentation (`modern_ebpf` và Falcosidekick): https://falco.org/docs/
5. Sigstore Cosign Documentation: https://docs.sigstore.dev/cosign/system_config/installation/
6. Aqua Security Trivy Documentation (FS, Config, Image, SBOM): https://trivy.dev/
7. OWASP ZAP Baseline Scan: https://www.zaproxy.org/docs/docker/baseline-scan/
8. OWASP Top 10 CI/CD Security Risks: https://owasp.org/www-project-top-10-ci-cd-security-risks/
9. Gitleaks Documentation: https://github.com/gitleaks/gitleaks
10. k3s Documentation: https://docs.k3s.io/
11. Prometheus, Grafana, Loki và Tempo Documentation: https://prometheus.io/docs/ , https://grafana.com/docs/
12. OpenTelemetry JavaScript Documentation: https://opentelemetry.io/docs/languages/js/
13. External Secrets Operator Documentation: https://external-secrets.io/
14. Jenkins Configuration as Code (JCasC): https://www.jenkins.io/projects/jcasc/
15. Terraform S3 Backend & DynamoDB Locking: https://developer.hashicorp.com/terraform/language/backend/s3

## PHỤ LỤC. PHÂN CÔNG CÔNG VIỆC

Xem chi tiết tại [phancongcongviec.md](../phancongcongviec.md).
