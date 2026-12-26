# 📋 Phân công công việc – Zomato Clone DevSecOps CI/CD

> Repo: https://github.com/ssaw2705/Zomato-Clone-Secure-Deployment-with-DevSecOps-CI-CD
> Nguyên tắc: mỗi thành viên phụ trách **một mảng công nghệ**, làm trên nhánh riêng, merge vào `master` qua **Pull Request** (ít nhất 1 người review).

## 1. Tổng quan

| Thành viên | Họ tên | Vai trò | Công nghệ phụ trách |
|---|---|---|---|
| **TV1** | | Hạ tầng & Giám sát | AWS EC2, Terraform, Prometheus, Grafana, Loki |
| **TV2** | | CI | Jenkins, GitHub, nhánh `gitops` |
| **TV3** | | Bảo mật (DevSecOps) | Gitleaks, SonarQube, OWASP, Trivy, Kyverno |
| **TV4** | | Container & GitOps | Docker, k3s, Kustomize, Argo CD |

Giai đoạn 1 (Jenkins deploy trực tiếp trên 1 EC2) đã xong; chi tiết nằm trong lịch sử Git của file này. Bảng dưới là giai đoạn 2, chuyển sang GitOps trên 2 EC2.

---

## 2. Nhiệm vụ giai đoạn 2

### 👤 TV1 – Hạ tầng & Giám sát
- [ ] `terraform plan`, xác nhận máy cũ không bị thay, rồi `apply` máy Kubernetes
- [ ] Dọn máy CI theo mục *Chuyển từ bản cũ* trong README
- [ ] Cài webhook Discord cho Alertmanager, kiểm tra mọi target UP
- [ ] Chạy KB11, đo RAM hai máy lúc build

**Tệp:** `terraform/`, `monitoring/`, `k8s/platform/monitoring`, `k8s/platform/logging`

### 👤 TV2 – CI
- [ ] Tạo credential `github-token`, job Multibranch, tắt job cũ
- [ ] Bật *Require status checks* cho `master`
- [ ] Chạy KB1, KB3, KB7

**Tệp:** `Jenkinsfile`, `scripts/release-gitops.sh`

### 👤 TV3 – Bảo mật
- [ ] Gán `Zomato-Gate` cho project `zomato` và `zomato-pr`
- [ ] Chạy KB4, KB5, KB6, KB8, KB9
- [ ] Cập nhật `security-report.md` theo build mới
- [ ] Viết thêm test, nhất là `CTA.jsx`, `Header.jsx`, `Accordian.jsx`

**Tệp:** `.trivyignore.yaml`, `sonar-project.properties`, `k8s/platform/kyverno`

### 👤 TV4 – Container & GitOps
- [ ] Kiểm tra cây Application trên Argo CD, SYNC prod lần đầu
- [ ] Chạy KB2, KB10
- [ ] Bật HTTPS trên máy Kubernetes

**Tệp:** `Dockerfile`, `k8s/base`, `k8s/overlays`, `k8s/argocd`, `scripts/argocd.sh`

---

## 3. Thứ tự và phụ thuộc

1. TV2 tạo `github-token` → cả nhóm review và merge.
2. TV1 `apply` máy mới, đồng thời TV2 tạo job Multibranch.
3. Build `master` đầu tiên tạo nhánh `gitops` → TV4 kiểm tra Argo CD.
4. Cả nhóm chạy kiểm thử, điền [docs/KIEM_THU.md](docs/KIEM_THU.md), hoàn thiện báo cáo và quay video.

---

## 4. Quy trình làm việc chung

1. Cập nhật code mới nhất:
   ```bash
   git checkout master && git pull
   ```
2. Tạo nhánh theo phần việc:
   ```bash
   git checkout -b feature/<ten-viec>
   ```
3. Commit nhỏ, message rõ ràng, sau đó push:
   ```bash
   git push -u origin feature/<ten-viec>
   ```
4. Mở **Pull Request** vào `master`, gán 1 người review.
5. Merge xong → Jenkins tự phát hành, Argo CD cập nhật dev. Pipeline đỏ thì người merge chịu trách nhiệm sửa.

**Quy ước**
- Không commit mật khẩu, token, file `.pem`, `terraform.tfstate` lên repo.
- Mỗi người review ít nhất 1 PR của thành viên khác.
- Họp nhanh 15 phút mỗi tuần: đã làm gì, sẽ làm gì, đang vướng gì.

---

## 5. Báo cáo & thuyết trình

| Chương | Người viết |
|---|---|
| Giới thiệu, kiến trúc tổng thể | Cả nhóm |
| Hạ tầng Terraform & giám sát | TV1 |
| Pipeline CI | TV2 |
| Bảo mật & phân tích lỗ hổng | TV3 |
| Container & GitOps | TV4 |
| Kết luận, hướng phát triển | Cả nhóm |

Mỗi người chuẩn bị **2–3 slide** cho phần của mình và demo trực tiếp phần đó.
