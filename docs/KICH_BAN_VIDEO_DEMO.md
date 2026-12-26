# Kịch bản video demo

Thời lượng dự kiến 18-22 phút. Nội dung đi theo một thay đổi code thật từ Pull Request tới `prod`, kèm các bước chứng minh hệ thống chặn lỗi, cảnh báo runtime, đặt đơn full-stack, truy vết Tempo, đồng bộ secret và tự phục hồi.

## Chuẩn bị

- Start cả 2 EC2. Chạy `kubectl -n argocd get applications`, đảm bảo mọi Application ở trạng thái *Synced/Healthy*.
- Đã chạy trước ít nhất 2 bản phát hành để có cache NVD, dữ liệu Grafana/Tempo và bản cũ để rollback.
- Chạy qua một lượt [KIEM_THU.md](KIEM_THU.md) và ghi sẵn số đo để đọc trong video.
- Mở hai SSH tunnel (`terraform output -raw admin_tunnel_command` cho máy Kubernetes và `terraform output -raw ci_admin_tunnel_command` cho máy CI).
- Mở sẵn các tab GitHub PR, Jenkins (HTTPS), SonarQube (`localhost:9000`), Docker Hub, Argo CD (`localhost:30443`), app `dev`/`prod`, Grafana (`localhost:30301`) và Discord.
- Chuẩn bị sẵn PR `test/kb5` (base image `node:16-alpine` theo hướng dẫn trong KIEM_THU.md) đã chạy đỏ.
- Che mật khẩu, webhook và không mở `terraform.tfvars`, `terraform.tfstate`, file `.pem` hay trang Jenkins Credentials khi quay.

## Các cảnh

### Cảnh 1. Kiến trúc (cả nhóm, 1:30)
Màn hình mở sơ đồ trong `README.md`.
> Nhóm xây dựng quy trình DevSecOps cho ứng dụng Zomato Clone full-stack (React, Express API và PostgreSQL) trên hai máy EC2. Máy thứ nhất chạy Jenkins (JCasC), SonarQube và Caddy HTTPS để kiểm tra và đóng gói. Máy thứ hai chạy k3s, Argo CD, Kyverno, Falco, ESO và hệ thống giám sát. Jenkins không giữ quyền vào cụm Kubernetes mà chỉ ghi tag và digest của cả web lẫn API vào nhánh `gitops` để Argo CD tự kéo về.

### Cảnh 2. Hạ tầng Terraform, khóa máy CI và secret (TV1, 2:00)
Màn hình mở `terraform/bootstrap/main.tf`, `terraform/secrets.tf`, `.github/workflows/terraform-ci.yml`, chạy `kubectl get clustersecretstore,externalsecret -A` (KB20).
> Hạ tầng được tạo bằng Terraform, lưu state trên S3 mã hóa `AES256` kèm khóa DynamoDB. Jenkins được bọc HTTPS bằng Caddy, còn cổng 9000 của SonarQube và các trang quản trị cụm đều xem qua SSH tunnel. Thay vì lưu secret trong Git hay AWS access key tĩnh, External Secrets Operator dùng EC2 Instance Profile để đồng bộ secret từ AWS SSM Parameter Store (Standard Tier, miễn phí); mọi PR sửa `terraform/` đều tự chạy `fmt`, `validate` và `trivy config`.

### Cảnh 3. Pull Request và các cổng kiểm tra (TV2, 2:00)
Màn hình sửa một dòng chữ trong `Header.jsx`, push, mở PR, chờ check Jenkins, review rồi merge.
> Khi mở Pull Request, Jenkins chạy toàn bộ cổng kiểm tra nhưng không phát hành. Chỉ khi mọi cổng xanh và có người duyệt thì PR mới được merge vào `master`.

### Cảnh 4. Bảo mật trong pipeline và chuỗi cung ứng (TV3, 3:00)
Màn hình mở Stage View, SonarQube, mục Build Artifacts (SBOM CycloneDX cho web và API, báo cáo OWASP ZAP HTML) và PR `test/kb5` màu đỏ.
> Pipeline quét secret bằng Gitleaks, chạy ESLint và Vitest cho cả frontend lẫn backend, phân tích tĩnh bằng SonarQube và quét thư viện, cấu hình, image bằng Trivy. Sau khi build `nginx/nginx-unprivileged` và `node:24-alpine`, pipeline xuất SBOM CycloneDX, quét DAST trên cả web và API bằng OWASP ZAP rồi mới push và ký digest bằng Cosign. Đây là PR dùng base image cũ, Trivy phát hiện lỗ hổng và chặn lại trước khi image lên Docker Hub.

### Cảnh 5. GitOps từ dev lên prod (TV4, 2:00)
Màn hình mở commit `release: ...` trên nhánh `gitops`, Argo CD `zomato-dev`, app `dev`, APP DIFF của `zomato-prod`, bấm SYNC rồi kiểm tra app `prod`.
> Jenkins ghi tag và digest của web và API vào nhánh `gitops`. Argo CD tự cập nhật `dev`, còn `prod` báo *OutOfSync* chờ duyệt. Sau khi đối chiếu đúng digest đã chạy trên `dev`, mình bấm SYNC. Pod mới sẵn sàng rồi Pod cũ mới tắt nên không gián đoạn request.

### Cảnh 6. Đặt đơn full-stack, sao lưu DB và Tempo trace (TV4 và TV1, 3:00)
Màn hình mở `http://<IP_K8S>:30080` đặt đơn (KB17), chạy CronJob backup và `scripts/restore-db.sh` (KB18), sau đó mở Grafana Explore > Tempo (KB19).
> Giao diện kết nối trực tiếp tới Express API và PostgreSQL 17. Mình đăng ký, đăng nhập, chọn món và đặt đơn, sau đó kiểm tra metric `zomato_orders_created_total` trên Prometheus tăng lên. Tiếp theo mình kích hoạt thủ công job backup `.sql.gz` rồi diễn tập khôi phục dữ liệu. Trên Grafana Tempo, truy vết từ `zomato-api` hiện đầy đủ span HTTP và câu lệnh SQL `pg.query`.

### Cảnh 7. Chính sách Kyverno, NetworkPolicy và tự phục hồi (TV4, 2:00)
Màn hình terminal chạy KB9, KB10, KB12 và kiểm tra security headers (KB14).
> Mình thử tạo Pod dùng `nginx:latest`, Kyverno từ chối ngay. Nếu đổi tay số replica ở `dev`, Argo CD tự đưa về 1. NetworkPolicy 3 tầng chặn gọi chéo từ Pod `dev` sang `prod` và khóa hoàn toàn egress của PostgreSQL. Phản hồi HTTP có đủ 7 security headers và `/healthz` trả `{"status":"ok"}`. Khi thay `cosign.pub` thật và bật `Enforce`, Pod dùng image chưa ký cũng bị chặn (KB13).

### Cảnh 8. Bảo mật runtime Falco và HPA (TV3 và TV4, 2:00)
Màn hình terminal chạy KB15 (`kubectl exec` mở shell trong `zomato-dev`), chuyển sang Discord/Loki, sau đó chạy `scripts/load-test.sh` (KB16).
> Mở shell bất thường trong container sẽ kích hoạt custom rule của Falco (`modern_ebpf`); Falcosidekick đẩy cảnh báo về kênh Discord và Loki. Khi bắn tải vào `zomato-prod`, HPA tự tăng số Pod từ 2 lên 5 mà Argo CD không kéo ngược lại.

### Cảnh 9. Giám sát, cảnh báo và rollback (TV1 và TV2, 2:30)
Màn hình mở dashboard Zomato Overview, chạy KB11 (scale `prod` về 0), chờ cảnh báo Discord, bấm SYNC khôi phục rồi chạy `git revert` trên nhánh `gitops` (KB3).
> Dashboard gom số Pod, HTTP, độ trễ, RAM và log về một chỗ. Khi `prod` về 0 Pod, Discord nhận cảnh báo sau [số đo KB11] và nhận tin khắc phục sau khi đồng bộ lại. Muốn quay lại bản cũ chỉ cần `git revert` trên nhánh `gitops`, không cần build lại image.

### Cảnh 10. Kết luận (cả nhóm, 1:00)
> Tóm tắt kết quả đạt được, số đo chính, các hạn chế hiện tại (một máy mỗi vai trò, `dev` và `prod` chung cụm, key Cosign mặc định `Audit`, VPC mặc định) và hướng mở rộng.
