# Zomato Clone - DevSecOps CI/CD với Jenkins và Argo CD (Đồ án nhóm)

Triển khai ứng dụng React "Zomato Clone" bằng quy trình DevSecOps theo mô hình **GitOps**, trên **2 máy AWS EC2** tạo bằng Terraform.

```
Pull Request ──► Jenkins: chỉ chạy các cổng kiểm tra, không phát hành

Merge vào master ──webhook──► Jenkins (EC2 máy CI, Caddy HTTPS)
   ├─► Gitleaks ─► lint, Vitest (coverage 100%) ─► SonarQube + Quality Gate
   ├─► Trivy FS (cả devDeps), Trivy Config + kubeconform ─► OWASP Dependency-Check
   ├─► Vite + Nginx Unprivileged build ─► Trivy Image ─► SBOM CycloneDX ─► OWASP ZAP DAST
   ├─► push Docker Hub (digest) ─► Cosign ký số digest
   └─► ghi tag + digest vào nhánh "gitops"
                                   │ Argo CD tự kéo về
                                   ▼
                    k3s (EC2 máy Kubernetes)
                      ├─► zomato-dev   tự đồng bộ (NetworkPolicy)
                      ├─► zomato-prod  chờ người bấm SYNC (PDB + HPA 2->5 Pod)
                      ├─► Kyverno      Pod Security + verifyImages (Cosign)
                      ├─► Falco eBPF   phát hiện xâm nhập ─► Loki + Discord
                      └─► Prometheus, Grafana, Loki, Alertmanager ─► Discord
```

Thiết kế chính:

- Jenkins không có quyền vào cụm Kubernetes. Jenkins chỉ ghi vào Git, Argo CD trong cụm tự kéo về.
- Image được quét **trước** khi đẩy lên Docker Hub. Dev và prod chạy cùng một image, cố định bằng digest.
- Quay lại bản cũ bằng `git revert` trên nhánh `gitops`.
- Các trang quản trị trong cụm không mở cổng ra Internet, chỉ xem qua SSH tunnel.

Nguồn app: [NotHarshhaa/Zomato-Clone](https://github.com/NotHarshhaa/Zomato-Clone) · Hướng dẫn gốc: [blog ProDevOpsGuy](https://blog.prodevopsguytech.com/zomato-clone-secure-deployment-with-devsecops-cicd)

## Cấu trúc repo

| Đường dẫn | Mô tả |
|---|---|
| `src/`, `public/`, `index.html`, `vite.config.js` | Mã nguồn React (Vite + Vitest + ESLint 9) và bộ test 9 case |
| `Dockerfile`, `nginx/default.conf` | Multi-stage `node:24-alpine` -> `nginx/nginx-unprivileged:stable-alpine`, Security Headers, `/healthz`, cổng 3000 |
| `Jenkinsfile` | Pipeline CI (Gitleaks, Vitest, SonarQube, Trivy FS/Config/Image, SBOM, ZAP DAST, Cosign, GitOps) |
| `renovate.json` | Cấu hình Renovate Bot tự động mở PR vá CVE định kỳ |
| `.trivyignore.yaml` | Cảnh báo cấu hình được chấp nhận, kèm lý do |
| `dependency-check-suppressions.xml` | Cảnh báo sai của OWASP, kèm lý do |
| `scripts/` | Cài công cụ (`jenkins.sh`, `docker-sonar.sh`, `trivy.sh`, `cosign.sh`, `k3s.sh`, `argocd.sh`), HTTPS (`https.sh`, `https-ci.sh`), `platform-secrets.sh`, `release-gitops.sh`, `validate-manifests.sh`, `load-test.sh` |
| `terraform/` | Hạ tầng AWS 2 EC2 + `bootstrap/` Remote State S3 AES256 + DynamoDB ([hướng dẫn](terraform/README.md)) |
| `k8s/` | Kustomize dev/prod (NetworkPolicy, PDB, HPA), Argo CD, Kyverno (+ `verifyImages`), Falco eBPF, giám sát ([hướng dẫn](k8s/README.md)) |
| `monitoring/` | Node Exporter cho máy CI, hướng dẫn giám sát ([hướng dẫn](monitoring/README.md)) |
| `docs/KIEM_THU.md` | Kịch bản kiểm thử |
| `docs/BAO_CAO.md` | Bản nháp báo cáo |
| `security-report.md` | Kết quả quét bảo mật |

Hai nhánh chính: `master` chứa mã nguồn và manifest gốc, sửa qua Pull Request. `gitops` do Jenkins ghi, Argo CD đọc; chỉ sửa tay khi rollback.

## Chạy app ở máy local

```bash
npm install
npm start            # http://localhost:3000
# hoặc bằng Docker
docker build -t zomato . && docker run -d -p 3000:3000 zomato
```

## Triển khai từ đầu

### 1. Tạo hạ tầng

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars   # sửa nếu cần
terraform init && terraform apply
terraform output
```

Máy CI tự cài Jenkins, SonarQube, Docker, Trivy. Máy Kubernetes tự cài k3s và Argo CD. Theo dõi trên từng máy: `sudo tail -f /var/log/user-data.log`.

> **Đang có máy cũ (1 EC2)?** Làm theo mục [Chuyển từ bản cũ](#chuyển-từ-bản-cũ-1-ec2) trước.

### 2. Plugin và Tools của Jenkins

Plugin: Eclipse Temurin Installer, SonarQube Scanner, NodeJS, OWASP Dependency-Check, Docker, Docker Commons, Docker Pipeline, Docker API, docker-build-step, GitHub Branch Source, **Prometheus metrics**.

*Manage Jenkins -> Tools* (tên phải đúng):

| Loại | Tên | Cấu hình |
|---|---|---|
| JDK | `jdk17` | Install from adoptium.net - jdk-17 |
| NodeJS | `node16` | NodeJS 16.x (chỉ cho sonar-scanner; lint và test chạy trong container `node:24-alpine`) |
| SonarQube Scanner | `sonar-scanner` | latest |
| Dependency-Check | `DP-Check` | Install from github.com |
| Docker | `docker` | latest |

*Manage Jenkins -> Nodes -> Built-In Node*: đặt **Number of executors = 1** để hai build không tranh RAM.

### 3. Credentials (ID phải đúng)

| ID | Loại | Giá trị |
|---|---|---|
| `Sonar-token` | Secret text | Token SonarQube |
| `docker` | Username with password | Tài khoản Docker Hub |
| `nvd-api-key` | Secret text | NVD API key ([đăng ký](https://nvd.nist.gov/developers/request-an-api-key)) |
| `discord-webhook` | Secret text | URL webhook Discord |
| `cosign-key` | Secret file | File private key `cosign.key` (sinh bằng `cosign generate-key-pair`, không commit lên Git) |
| `cosign-password` | Secret text | Mật khẩu mở `cosign.key` |
| `github-token` | Username with password | Tên GitHub + fine-grained token, **chỉ** repo này, quyền *Contents: Read and write*, *Pull requests: Read*, *Commit statuses: Read and write* |

SonarQube: mở SSH tunnel (`terraform output -raw ci_admin_tunnel_command`), vào `http://localhost:9000` (`admin/admin`, đổi mật khẩu) -> tạo token. *Manage Jenkins -> System -> SonarQube servers*: Name `sonar-server`, URL `http://localhost:9000`, token `Sonar-token`. Trong SonarQube tạo webhook `http://localhost:8080/sonarqube-webhook/`. Gán Quality Gate `Zomato-Gate` cho cả project `zomato` và `zomato-pr`.

### 4. Tạo job Multibranch

1. *New Item* -> `zomato-pipeline` -> **Multibranch Pipeline**.
2. *Branch Sources -> GitHub*: credential `github-token`, URL repo.
3. *Behaviors*: chỉ giữ *Discover branches* (Exclude branches that are also filed as PRs) và *Discover pull requests from origin*. Bỏ *pull requests from forks*, vì PR từ fork có thể sửa Jenkinsfile để lấy secret.
4. GitHub *Settings -> Webhooks*: `http://<IP_CI>:8080/github-webhook/`, chọn sự kiện *Pushes* và *Pull requests*.
5. Tắt job Pipeline cũ `zomato` để không phát hành hai lần.
6. Sau lần chạy PR đầu tiên: GitHub *Settings -> Rules* của `master` -> *Require status checks* -> chọn check `continuous-integration/jenkins/pr-merge`. Từ đây PR không đạt thì không merge được. **Không** đặt rule cho nhánh `gitops`, vì Jenkins cần push vào đó.

Build `master` đầu tiên sẽ tạo nhánh `gitops`. Lần đầu OWASP tải dữ liệu NVD mất 10-30 phút. Sau đó, sáng thứ Hai hằng tuần `master` được build lại để lấy bản vá mới; dev tự cập nhật, prod vẫn chờ SYNC.

### 5. Kiểm tra cụm và phát hành

```bash
terraform output -raw admin_tunnel_command      # chạy lệnh in ra, giữ cửa sổ mở
```

| Dịch vụ | Địa chỉ |
|---|---|
| App prod / dev | `http://<IP_K8S>:30080` / `http://<IP_K8S>:30081` |
| Jenkins (HTTPS) | `https://ci.<ip-ci-gạch-ngang>.sslip.io` (sau khi chạy `scripts/https-ci.sh`) |
| SonarQube | `http://localhost:9000` (qua `ci_admin_tunnel_command`) |
| Argo CD | `https://localhost:30443` (qua `admin_tunnel_command`) |
| Grafana | `http://localhost:30301` (qua `admin_tunnel_command`) |
| Prometheus / Alertmanager | `http://localhost:30909` / `http://localhost:30903` (qua `admin_tunnel_command`) |

Cách lấy mật khẩu, đưa bản mới lên prod và rollback: [k8s/README.md](k8s/README.md).

### 6. HTTPS (Zero-Trust cho cả 2 máy)

- **Máy Kubernetes:** `sudo bash /opt/zomato-devsecops/scripts/https.sh`. Caddy tự xin chứng chỉ cho `https://zomato.<ip-gạch-ngang>.sslip.io` (prod) và `https://dev.<ip-gạch-ngang>.sslip.io` (dev).
- **Máy CI:** `sudo bash /opt/zomato-devsecops/scripts/https-ci.sh`. Caddy bọc HTTPS cho Jenkins tại `https://ci.<ip-ci-gạch-ngang>.sslip.io`; cập nhật webhook GitHub sang `https://ci.<domain>/github-webhook/`. SonarQube (9000) chỉ xem qua SSH tunnel.
- Có tên miền riêng thì thêm tên miền làm tham số và trỏ bản ghi DNS `A` cho `@`, `*` về IP máy tương ứng.

> Nhớ cài GitHub App **Mend Renovate** cho repo để `renovate.json` tự động mở PR vá CVE hằng tuần.

> Nhớ **Stop cả 2 EC2** cuối ngày và `terraform destroy` khi kết thúc đồ án.

## Chuyển từ bản cũ (1 EC2)

1. Tạo credential `github-token` trên Jenkins và merge các thay đổi này vào `master`.
2. `terraform plan`. Phải thấy máy Kubernetes được **thêm mới** và Security Group cũ được **sửa tại chỗ**. Nếu `aws_instance.this` hiện *must be replaced* thì **dừng lại**: apply sẽ xóa Jenkins và SonarQube đang có.
3. `terraform apply`. Cổng 3000, 3001, 30080, 80, 443 trên máy CI đóng lại, app cũ không truy cập được nữa.
4. Khi app đã chạy trên máy mới, dọn máy CI để lấy lại RAM:
   ```bash
   docker rm -f zomato
   sudo /usr/local/bin/k3s-uninstall.sh              # xóa hẳn cụm k3s cũ
   sudo rm -rf /var/lib/jenkins/.kube /etc/systemd/system/jenkins.service.d/kubeconfig.conf
   sudo systemctl disable --now prometheus grafana-server caddy
   sudo systemctl daemon-reload && sudo systemctl restart jenkins
   ```
   Giữ lại `node_exporter`, Prometheus mới vẫn cần nó.

## Quy trình làm việc nhóm

1. `git checkout master && git pull`, rồi `git checkout -b feature/<ten-viec>`
2. Commit nhỏ, rõ ràng -> `git push -u origin feature/<ten-viec>`
3. Mở **Pull Request** vào `master`. Cần đạt đủ các cổng kiểm tra của Jenkins và ít nhất 1 người review.
4. Merge -> Jenkins phát hành -> dev tự cập nhật.
5. Kiểm tra dev -> mở Argo CD, xem APP DIFF của `zomato-prod` -> SYNC.

Không commit mật khẩu, token, file `.pem`, `terraform.tfstate`. Phân công: [phancongcongviec.md](phancongcongviec.md).

## Lỗi thường gặp

| Hiện tượng | Nguyên nhân và cách xử lý |
|---|---|
| Quality Gate treo | Sai URL webhook SonarQube hoặc chưa mở cổng 8080 |
| `permission denied /var/run/docker.sock` | `sudo usermod -aG docker jenkins && sudo systemctl restart jenkins` |
| Stage *Update GitOps* lỗi 403 | `github-token` thiếu quyền *Contents: write*, hoặc nhánh `gitops` bị ruleset chặn |
| Stage *Update GitOps* báo "Bỏ qua" | `master` đã có commit mới hơn, build sau sẽ phát hành. Không phải lỗi |
| *Trivy Image Scan* đỏ dù không sửa Dockerfile | CVE mới được công bố. Cập nhật base image, không tắt cổng quét |
| App `root` trên Argo CD báo lỗi `gitops` | Nhánh chưa có: chạy build `master` đầu tiên |
| Pod không được tạo, sự kiện nhắc `zomato-pod-security` | Kyverno chặn. Đọc thông báo để biết vi phạm gì |
| Cảnh báo `JenkinsDown` | Jenkins tắt, hoặc chưa cài plugin *Prometheus metrics* |
