# 🎬 Kịch bản video demo

**Thời lượng:** 15–17 phút. **Ý tưởng:** đi theo một thay đổi code thật từ Pull Request tới prod, sau đó cho thấy hệ thống biết chặn lỗi và tự phục hồi.

Bản kịch bản cũ (Jenkins deploy trực tiếp) vẫn còn trong lịch sử Git.

## Chuẩn bị

- [ ] Start cả 2 EC2. `kubectl -n argocd get applications`: tất cả *Synced/Healthy*.
- [ ] Chạy trước ít nhất 2 bản phát hành, để có cache NVD, có dữ liệu Grafana và có bản cũ để rollback.
- [ ] Chạy hết [KIEM_THU.md](KIEM_THU.md) một lượt, ghi số đo để đọc trong video.
- [ ] Mở SSH tunnel (`terraform output -raw admin_tunnel_command`).
- [ ] Mở sẵn tab: GitHub PR, Jenkins, SonarQube, Docker Hub, Argo CD, app dev, app prod, Grafana, Discord.
- [ ] Mở sẵn PR `test/kb5` (base image `node:16-alpine`, làm đúng cách trong KIEM_THU.md) đã chạy đỏ.
- [ ] Không mở `terraform.tfvars`, `terraform.tfstate`, file `.pem`, trang Credentials của Jenkins. Che webhook và mật khẩu khi dựng.

## Các cảnh

### Cảnh 1 – Kiến trúc (cả nhóm, 1:30)
**Màn hình:** sơ đồ trong README.
> Nhóm em xây dựng quy trình DevSecOps cho ứng dụng Zomato Clone. Hệ thống gồm hai máy EC2. Máy thứ nhất chạy Jenkins và SonarQube, làm nhiệm vụ kiểm tra và đóng gói. Máy thứ hai chạy Kubernetes. Điểm quan trọng là Jenkins không có quyền vào cụm: nó chỉ ghi phiên bản mới vào Git, còn Argo CD ở trong cụm tự kéo về. Nếu Jenkins bị chiếm quyền thì kẻ tấn công cũng không có sẵn chìa khóa vào Kubernetes.

### Cảnh 2 – Hạ tầng (TV1, 1:30)
**Màn hình:** `terraform/main.tf`, `terraform/k8s.tf`, `terraform output`.
> Hai máy được tạo bằng Terraform. Máy Kubernetes tự cài k3s và Argo CD khi khởi động. Cổng của Argo CD, Grafana, Prometheus không mở ra Internet, muốn xem phải qua SSH tunnel.

### Cảnh 3 – Pull Request và các cổng kiểm tra (TV2, 2:00)
**Màn hình:** sửa dòng chữ trong `Header.jsx` → push → mở PR → check của Jenkins → review → merge.
> Khi mở Pull Request, Jenkins chạy toàn bộ cổng kiểm tra nhưng không phát hành. Chỉ khi các cổng đều xanh và có người duyệt thì mới merge được.

### Cảnh 4 – Bảo mật trong pipeline (TV3, 3:00)
**Màn hình:** Stage View → SonarQube → Artifacts → PR `test/kb5` màu đỏ.
> Pipeline quét secret bằng Gitleaks, quét mã nguồn bằng SonarQube, quét thư viện, cấu hình và image bằng Trivy. Trước đây Trivy chỉ báo cáo, bây giờ có lỗ hổng High hoặc Critical đã có bản vá thì pipeline dừng. Image được quét trước khi đẩy, nên image lỗi không bao giờ lên Docker Hub.
>
> Đây là một PR dùng base image cũ. Trivy phát hiện lỗ hổng và chặn lại.

### Cảnh 5 – GitOps: từ dev lên prod (TV4, 3:00)
**Màn hình:** commit `release: ...` trên nhánh `gitops` → Argo CD `zomato-dev` → app dev → APP DIFF của `zomato-prod` → SYNC → app prod.
> Jenkins ghi tag và digest vào nhánh gitops. Argo CD tự cập nhật dev. Prod đang báo OutOfSync và chờ người duyệt. Em mở phần so sánh, thấy đúng digest đã chạy ở dev, rồi bấm SYNC. Pod mới sẵn sàng rồi Pod cũ mới tắt nên người dùng không bị gián đoạn.

### Cảnh 6 – Chính sách và tự phục hồi (TV4, 1:30)
**Màn hình:** terminal, chạy KB9 rồi KB10.
> Em thử tạo một Pod dùng image lạ, Kyverno từ chối ngay. Tiếp theo em sửa tay số bản sao ở dev, Argo CD phát hiện lệch so với Git và đưa về như cũ.

### Cảnh 7 – Giám sát và cảnh báo (TV1, 2:00)
**Màn hình:** Zomato Overview → chạy KB11 → Discord → SYNC → Discord. Cắt đoạn chờ.
> Dashboard này gom số Pod, thời gian phản hồi, RAM và log vào một chỗ. Em cho prod về 0 Pod. Sau [số đo KB11], Discord nhận cảnh báo. Em đồng bộ lại từ Git và nhận tin đã khắc phục.

### Cảnh 8 – Rollback (TV2, 1:00)
**Màn hình:** `git revert` trên `gitops` → Argo CD.
> Quay lại bản cũ chỉ là một lệnh git revert, không cần build lại. Mọi thay đổi đều có lịch sử trong Git.

### Cảnh 9 – Kết luận (cả nhóm, 1:00)
> Nói ngắn: kết quả đạt được, số đo chính, hạn chế (mỗi máy chỉ có một, dev và prod chung cụm) và hướng phát triển.
