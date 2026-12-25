# 🍽 Zomato Clone – DevSecOps CI/CD (Đồ án nhóm)

Triển khai ứng dụng React "Zomato Clone" bằng pipeline DevSecOps trên **1 máy AWS EC2** (tạo bằng Terraform), giám sát bằng Prometheus + Grafana:

```
GitHub (push/merge) ──webhook──► Jenkins
   ├─► SonarQube Analysis ──► Quality Gate
   ├─► npm install
   ├─► OWASP Dependency-Check + Trivy FS   (quét thư viện / mã nguồn)
   ├─► Docker build & push Docker Hub      (tag BUILD_NUMBER + latest)
   ├─► Trivy Image Scan
   ├─► Deploy container   → http://<EC2_IP>:3000
   ├─► Deploy Kubernetes (k3s) → http://<EC2_IP>:30080
   └─► Thông báo Discord (thành công / thất bại)

Prometheus ◄── Node Exporter (EC2) + Jenkins metrics ──► Grafana :3001
```

Nguồn app: [NotHarshhaa/Zomato-Clone](https://github.com/NotHarshhaa/Zomato-Clone) · Hướng dẫn gốc: [blog ProDevOpsGuy](https://blog.prodevopsguytech.com/zomato-clone-secure-deployment-with-devsecops-cicd)

## Cấu trúc repo

| Đường dẫn | Mô tả |
|---|---|
| `src/`, `public/` | Mã nguồn React (`react-scripts` 5.0.1) |
| `Dockerfile`, `.dockerignore` | Multi-stage `node:20-alpine`, chạy bằng user `node` (non-root), có `HEALTHCHECK`, phục vụ bản build tĩnh bằng `serve` ở cổng 3000 |
| `Jenkinsfile` | Pipeline DevSecOps (Jenkins đọc từ repo) |
| `sonar-project.properties` | Cấu hình SonarQube Scanner |
| `scripts/` | Script cài Jenkins, Docker + SonarQube, Trivy trên EC2 |
| `terraform/` | Tạo EC2 + Security Group + Key pair + Elastic IP + AWS Budget, `user_data` tự cài công cụ ([hướng dẫn](terraform/README.md)) |
| `monitoring/` | Prometheus + Node Exporter + Grafana `:3001`, tự import dashboard 1860 và 9964 ([hướng dẫn](monitoring/README.md)) |
| `k8s/` | Manifest Kubernetes: namespace, deployment (2 replicas), service NodePort `30080` ([hướng dẫn](k8s/README.md)) |
| `security-report.md` | Báo cáo bảo mật: CVE, mức độ, cách khắc phục, so sánh trước/sau |
| `phancongcongviec.md` | Phân công công việc và tiến độ của nhóm |
| `docs/APP_README.md` | README gốc của app |

## Chạy app ở máy local

```bash
npm install
npm start            # http://localhost:3000
# hoặc bằng Docker
docker build -t zomato . && docker run -d -p 3000:3000 zomato
```

## Triển khai hạ tầng (1 người làm, cả nhóm dùng chung)

### 1. EC2 + cài công cụ

**Cách 1 – Terraform (khuyên dùng).** Xem [terraform/README.md](terraform/README.md):

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars   # sửa nếu cần
terraform init && terraform apply
terraform output urls
```

`user_data` tự clone repo và chạy `scripts/jenkins.sh`, `scripts/docker-sonar.sh`, `scripts/trivy.sh`, `monitoring/install-monitoring.sh`. Theo dõi tiến trình: `sudo tail -f /var/log/user-data.log`.

**Cách 2 – Tạo tay.**
- Ubuntu 22.04, **t2.large**, ổ 30GB.
- Security Group inbound: `22`, `8080` (Jenkins), `9000` (SonarQube), `3000` (App), `3001` (Grafana), `30080` (App trên k8s). Không mở `9090` (Prometheus) và `9100` (Node Exporter).
- Cài công cụ:
  ```bash
  git clone <URL_REPO_NHÓM> && cd zomato-devsecops
  chmod +x scripts/*.sh monitoring/*.sh
  ./scripts/jenkins.sh        # in ra mật khẩu admin Jenkins
  ./scripts/docker-sonar.sh
  ./scripts/trivy.sh
  sudo bash monitoring/install-monitoring.sh
  ```

Mở `http://<IP>:8080` → Install suggested plugins → tạo user admin (tạo thêm user cho từng thành viên trong *Manage Jenkins → Users*).

### 2. Cài k3s (cho stage Deploy to Kubernetes)

`user_data` **chưa** cài k3s, cần làm tay 1 lần theo [k8s/README.md](k8s/README.md): tạo swap, cài k3s, cấp kubeconfig cho user `jenkins`. Nếu bỏ qua bước này, stage `Deploy to Kubernetes` sẽ lỗi.

### 3. Plugin Jenkins
*Manage Jenkins → Plugins*: Eclipse Temurin Installer, SonarQube Scanner, NodeJS, OWASP Dependency-Check, Docker, Docker Commons, Docker Pipeline, Docker API, docker-build-step, **Prometheus metrics** (để Prometheus thu thập metrics Jenkins).

### 4. Tools (tên phải đúng)

| Loại | Tên | Cấu hình |
|---|---|---|
| JDK | `jdk17` | Install from adoptium.net – jdk-17 |
| NodeJS | `node16` | NodeJS 16.x |
| SonarQube Scanner | `sonar-scanner` | latest |
| Dependency-Check | `DP-Check` | Install from github.com |
| Docker | `docker` | latest |

### 5. SonarQube + Credentials
1. SonarQube `http://<IP>:9000` (`admin/admin`, đổi mật khẩu) → *My Account → Security* → tạo token.
2. Jenkins *Credentials → Global* (ID phải đúng):

   | ID | Loại | Giá trị |
   |---|---|---|
   | `Sonar-token` | Secret text | Token SonarQube |
   | `docker` | Username with password | Tài khoản Docker Hub |
   | `nvd-api-key` | Secret text | NVD API key ([đăng ký](https://nvd.nist.gov/developers/request-an-api-key)) |
   | `discord-webhook` | Secret text | URL webhook kênh Discord của nhóm |

3. *Manage Jenkins → System → SonarQube servers*: Name `sonar-server`, URL `http://<IP>:9000`, token `Sonar-token`.
4. SonarQube *Administration → Configuration → Webhooks*: `http://<IP>:8080/sonarqube-webhook/`

### 6. Tạo job
- Sửa `DOCKERHUB_USER` trong `Jenkinsfile` (và `image` trong `k8s/deployment.yaml`) nếu dùng tài khoản Docker Hub khác → commit.
- Jenkins → *New Item* → `zomato` → **Pipeline** → *Definition: Pipeline script from SCM* → Git → URL repo nhóm, branch `*/master`, Script Path `Jenkinsfile`.
  (Repo private: thêm credential GitHub username + Personal Access Token.)
- Tick *GitHub hook trigger for GITScm polling*, rồi tạo webhook trên GitHub: *Settings → Webhooks* → `http://<IP>:8080/github-webhook/`.
- *Build Now*. Lần đầu OWASP tải dữ liệu NVD mất 10–30 phút.

### 7. Kiểm tra

| Dịch vụ | Địa chỉ |
|---|---|
| App (Docker) | `http://<IP>:3000` |
| App (Kubernetes) | `http://<IP>:30080` · `kubectl get pods,svc -n zomato` |
| Jenkins | `http://<IP>:8080` |
| SonarQube | `http://<IP>:9000` – project `zomato` |
| Prometheus | `http://localhost:9090/targets` qua SSH tunnel: `ssh -i zomato-devsecops-key.pem -L 9090:localhost:9090 ubuntu@<IP>` |
| Grafana | `http://<IP>:3001` (`admin/admin`) – thư mục dashboard *DevSecOps* |

### 8. HTTPS và tên miền

Trên EC2 chạy `sudo bash scripts/https.sh` để cài **Caddy** làm reverse proxy HTTPS cho 2 link web Zomato. Jenkins, SonarQube, Grafana vẫn dùng `http://<IP>:<cổng>` như mục 7. Caddy tự xin và tự gia hạn chứng chỉ Let's Encrypt. Tên miền dùng **sslip.io** (miễn phí, `x-x-x-x.sslip.io` tự trỏ về IP `x.x.x.x`). Security Group đã mở cổng 80/443. Danh sách địa chỉ: `terraform output https_urls`.

| Dịch vụ | Địa chỉ HTTPS |
|---|---|
| App (Docker) | `https://zomato.<ip-gạch-ngang>.sslip.io` |
| App (Kubernetes) | `https://k8s.<ip-gạch-ngang>.sslip.io` |

Có tên miền riêng: tạo bản ghi DNS `A` cho `@` và `*` trỏ về Elastic IP, rồi chạy `sudo bash scripts/https.sh tenmien.com` và đặt `domain = "tenmien.com"` trong `terraform.tfvars`.

Báo cáo quét nằm trong *Artifacts* của mỗi build: `trivyfs.txt`, `trivyfs.json`, `trivy.txt`, `trivyimage.json`, `dependency-check-report.*`.

> ⚠️ Xong việc nhớ **Stop EC2** cuối ngày (Elastic IP giữ nguyên IP) và `terraform destroy` khi kết thúc đồ án để không bị tính phí.

## Quy trình làm việc nhóm

1. Cập nhật code: `git checkout master && git pull`
2. Không commit thẳng vào `master`. Tạo nhánh: `git checkout -b feature/<ten-viec>`
3. Commit nhỏ, rõ ràng → `git push -u origin feature/<ten-viec>`
4. Mở **Pull Request** vào `master`, ít nhất 1 người review.
5. Merge xong → webhook tự chạy pipeline Jenkins, kết quả báo về Discord.

Không commit mật khẩu, token, file `.pem`, `terraform.tfstate`. Chi tiết phân công: [phancongcongviec.md](phancongcongviec.md).

## Lỗi thường gặp
- **Quality Gate treo**: sai URL webhook SonarQube hoặc chưa mở cổng 8080.
- **permission denied /var/run/docker.sock**: `sudo usermod -aG docker jenkins && sudo systemctl restart jenkins`.
- **SonarQube tự tắt**: thiếu RAM hoặc thiếu `vm.max_map_count=262144`.
- **Stage Deploy to Kubernetes lỗi `kubectl: not found` / `connection refused`**: chưa cài k3s hoặc user `jenkins` chưa có kubeconfig (xem [k8s/README.md](k8s/README.md)).
- **Post build lỗi `Could not find credentials entry with ID 'discord-webhook'`**: chưa tạo credential Discord.
- **Target `jenkins` trong Prometheus báo DOWN**: chưa cài plugin *Prometheus metrics*.
- **Không vào được `:30080`**: Security Group chưa mở cổng 30080.
