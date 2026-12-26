# BÁO CÁO ĐỒ ÁN CUỐI KỲ

**Môn học:** NT548 – Công nghệ DevOps và ứng dụng
**Đề tài:** Xây dựng quy trình DevSecOps cho ứng dụng Zomato Clone theo mô hình GitOps với Jenkins và Argo CD
**Nhóm thực hiện:** [Họ tên – MSSV từng thành viên]
**Giảng viên hướng dẫn:** [Họ tên]

> Bản nháp. Chỗ trong ngoặc vuông `[...]` cần nhóm điền sau khi chạy thật. Xóa khối ghi chú này trước khi nộp.

---

## CHƯƠNG 1. MỞ ĐẦU

### 1.1. Lý do chọn đề tài

Ở phiên bản đầu của đồ án, nhóm dùng một máy EC2 cho mọi thứ. Jenkins build image, đẩy lên Docker Hub rồi chạy thẳng `kubectl apply` vào cụm k3s trên cùng máy. Cách này chạy được nhưng bộc lộ bốn vấn đề:

1. **Quyền tập trung ở Jenkins.** Jenkins giữ kubeconfig quản trị cụm. Ai chiếm được Jenkins thì chiếm luôn môi trường chạy thật.
2. **Quét nhưng không chặn.** Trivy chỉ xuất báo cáo, và image được quét sau khi đã đẩy lên Docker Hub.
3. **Không có bước kiểm tra trước prod.** Code merge xong là lên thẳng bản người dùng thấy.
4. **Tranh chấp tài nguyên.** Jenkins, SonarQube, k3s và giám sát dùng chung 8GB RAM.

Đề tài thiết kế lại quy trình để giải quyết bốn vấn đề này.

### 1.2. Mục tiêu

| Mã | Mục tiêu | Giải quyết vấn đề |
|---|---|---|
| MT1 | CI không có quyền truy cập cụm; triển khai theo GitOps | 1 |
| MT2 | Mọi cổng bảo mật đều chặn được, và chặn ngay từ Pull Request | 2 |
| MT3 | Có môi trường dev và prod, prod cần người duyệt | 3 |
| MT4 | Tách máy CI và máy Kubernetes, tạo bằng Terraform | 4 |
| MT5 | Giám sát metrics, log và cảnh báo tự động | – |

### 1.3. Phạm vi

Ứng dụng là web tĩnh viết bằng React, không có backend và cơ sở dữ liệu. Trọng tâm là quy trình, không phải ứng dụng. Hệ thống phục vụ học tập nên chưa có tính sẵn sàng cao: mỗi vai trò có một máy, dev và prod dùng chung một cụm.

---

## CHƯƠNG 2. CƠ SỞ LÝ THUYẾT

> Mỗi mục viết khoảng nửa trang bằng lời của nhóm, có trích dẫn. Gợi ý ý chính:

- **2.1. CI/CD và DevSecOps:** kiểm tra bảo mật sớm (shift-left); phân biệt SAST, SCA, quét secret, quét cấu hình, quét image và công cụ tương ứng trong đồ án.
- **2.2. GitOps:** bốn nguyên tắc của OpenGitOps; so sánh mô hình đẩy (bản cũ của nhóm) và mô hình kéo (bản mới).
- **2.3. Kubernetes, k3s, Kustomize:** vì sao k3s phù hợp cụm một node; base và overlay.
- **2.4. Hạ tầng dưới dạng mã:** Terraform, state, plan và apply.
- **2.5. Admission control:** Kyverno chặn ở thời điểm nào khi tạo Pod.
- **2.6. Khả năng quan sát:** metrics, log, trace; vì sao đồ án không dùng trace.

---

## CHƯƠNG 3. THIẾT KẾ HỆ THỐNG

### 3.1. Kiến trúc tổng thể

[Hình 3.1: vẽ lại sơ đồ trong README]

| Máy | Thành phần | Mở ra Internet |
|---|---|---|
| CI | Jenkins, SonarQube, Docker, Trivy | 22, 8080, 9000 |
| Kubernetes | k3s, Argo CD, Kyverno, app, giám sát | 22, 80, 443, 30080, 30081 |

Hai máy chỉ liên hệ trực tiếp ở một chiều: Prometheus trong cụm đọc metrics của máy CI qua mạng nội bộ. Máy CI không có kết nối nào vào cụm.

### 3.2. Pipeline CI

| Cổng | Công cụ | Dừng khi | PR | master |
|---|---|---|---|---|
| Secret | Gitleaks, quét toàn bộ lịch sử | Phát hiện secret | ✔ | ✔ |
| Chất lượng | ESLint, Jest | Lỗi lint hoặc test | ✔ | ✔ |
| Mã nguồn | SonarQube | Quality Gate không đạt | ✔ | ✔ |
| Thư viện | Trivy | HIGH/CRITICAL đã có bản vá trong thư viện chạy thật | ✔ | ✔ |
| Cấu hình | Trivy, kubeconform | Cấu hình sai mức HIGH/CRITICAL, manifest sai schema | ✔ | ✔ |
| Thư viện (đối chiếu) | OWASP Dependency-Check | Chỉ báo cáo | – | ✔ |
| Image | Trivy, chạy trước khi push | HIGH/CRITICAL đã có bản vá | ✔ | ✔ |
| Phát hành | Docker Hub, nhánh `gitops` | – | – | ✔ |

**Về cổng thư viện.** Toàn bộ lỗ hổng còn lại của dự án đến từ công cụ build (`react-scripts` và các gói phụ thuộc). Chúng không có mặt trong image chạy thật, vì image chỉ chứa file tĩnh và `serve`. Nhóm chuyển các gói này sang `devDependencies` để phản ánh đúng vai trò. Cổng chặn chỉ xét thư viện chạy thật; báo cáo đầy đủ gồm cả công cụ build vẫn được lưu ở mỗi build. Rủi ro còn lại nằm ở máy build, và cách xử lý triệt để là thay `react-scripts`.

### 3.3. Triển khai với Argo CD

Pipeline ghi tag và digest vào nhánh `gitops`, trong một commit cho cả dev và prod. Dùng digest giúp cụm luôn chạy đúng image đã quét, kể cả khi tag trên Docker Hub bị ghi đè.

Nhóm chọn nhánh riêng thay vì repository riêng, vì chỉ có một ứng dụng và muốn manifest được review cùng mã nguồn. Đánh đổi là token của Jenkins có quyền ghi vào cả repository, không giới hạn được theo thư mục; nhánh `master` được bảo vệ bằng ruleset.

[Hình 3.2: luồng dev → duyệt → prod] [Bảng dev/prod và sync wave: lấy từ `k8s/README.md`]

### 3.4. Các lớp bảo mật

| Lớp | Biện pháp | Rủi ro được giảm |
|---|---|---|
| Mã nguồn | Gitleaks, SonarQube, review bắt buộc | Lộ secret, lỗi trong mã |
| Phụ thuộc, image | Trivy chặn, image cố định bằng digest | CVE đã biết, image bị thay |
| CI | Không có kubeconfig; PR từ fork không được chạy | Chiếm cụm qua Jenkins |
| Cụm | Kyverno chặn; AppProject giới hạn namespace; NetworkPolicy tách dev và prod | Pod nguy hiểm, triển khai sai chỗ, lây lan giữa hai môi trường |
| Container | Không chạy root, hệ thống file chỉ đọc, bỏ mọi capability | Leo thang đặc quyền |
| Truy cập quản trị | SSH tunnel, không mở cổng | Dò quét trang quản trị |
| Secret | Jenkins Credentials, Kubernetes Secret tạo ngoài Git | Secret trong Git |

### 3.5. Giám sát và cảnh báo

[Bảng luật cảnh báo và sơ đồ: lấy từ `monitoring/README.md`]

---

## CHƯƠNG 4. THỰC NGHIỆM VÀ ĐÁNH GIÁ

### 4.1. Môi trường

| Thành phần | Phiên bản |
|---|---|
| EC2 | 2 × [loại máy], Ubuntu 22.04, ap-southeast-1 |
| k3s | [kết quả `kubectl version`] |
| Argo CD | 3.6.7 |
| Kyverno (chart) | 3.10.0 |
| kube-prometheus-stack (chart) | 96.10.0 |
| Loki / Alloy (chart) | 3.7.11 / 1.17.0 |
| Jenkins, SonarQube, Trivy | [phiên bản trên máy CI] |

### 4.2. Các bước triển khai

[Tóm tắt từ README, kèm ảnh: `terraform apply`, Stage View, cây Application trên Argo CD, app dev và prod]

### 4.3. Kết quả kiểm thử

[Bảng kết quả 12 kịch bản từ `docs/KIEM_THU.md`, mỗi kịch bản một ảnh]

### 4.4. So sánh trước và sau

| Tiêu chí | Bản cũ | Bản mới |
|---|---|---|
| Jenkins có quyền vào cụm | Có | Không |
| Thời điểm quét image | Sau khi push | Trước khi push |
| Lỗ hổng image HIGH/CRITICAL | Chỉ báo cáo | Chặn |
| Kiểm tra ở Pull Request | Không | Có |
| Test tự động | Không có | 4 test, coverage [số trên SonarQube]% |
| Môi trường | 1 | dev và prod |
| Rollback | Chạy lại build cũ hoặc `kubectl` | `git revert`, [KB3] giây |
| Thời gian từ merge tới khi chạy | [đo từ lịch sử Jenkins cũ] | [KB1] |
| RAM lúc build | [ảnh Grafana cũ] | [máy CI] / [máy K8s] |
| Cảnh báo sự cố | Không có | [KB11] |

---

## CHƯƠNG 5. KẾT LUẬN

### 5.1. Mức độ đáp ứng mục tiêu

[Bảng MT1–MT5: Đạt / Một phần / Chưa, kèm kịch bản chứng minh]

### 5.2. Chi phí

[2 EC2 + 2 ổ gp3 + 2 IPv4, tính bằng AWS Pricing Calculator, so với bản 1 máy]

### 5.3. Hạn chế

- Mỗi vai trò chỉ có một máy; máy hỏng thì dịch vụ dừng. Dev và prod chung cụm, chỉ tách bằng namespace và NetworkPolicy.
- Hai trang Jenkins và SonarQube vẫn mở cổng HTTP để nhận webhook và demo.
- Token GitHub của Jenkins là loại dài hạn, có quyền ghi cả repository.
- Kyverno bỏ qua kiểm tra khi chính nó không hoạt động (`failurePolicy: Ignore`).
- Secret trong cụm được tạo bằng script, chưa có kho quản lý tập trung.
- Test giao diện còn ít; công cụ build `react-scripts` còn lỗ hổng.
- Terraform chạy từ máy cá nhân, state lưu cục bộ, chưa có bước duyệt plan.

### 5.4. Hướng phát triển

Thay `react-scripts` bằng Vite; ký image bằng Cosign và cho Kyverno kiểm tra chữ ký; dùng GitHub App thay token; đưa Terraform state lên S3 và duyệt plan trong pipeline; tách prod sang cụm riêng.

---

## TÀI LIỆU THAM KHẢO

[Tài liệu chính thức của Argo CD, OpenGitOps, Kyverno, Trivy, Gitleaks, k3s, Prometheus, Loki; OWASP Top 10 CI/CD Security Risks. Ghi ngày truy cập.]

## PHỤ LỤC. PHÂN CÔNG CÔNG VIỆC

[Lấy từ `phancongcongviec.md`]
