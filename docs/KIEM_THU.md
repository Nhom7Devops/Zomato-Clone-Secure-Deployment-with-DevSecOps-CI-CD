# Kịch bản kiểm thử

Mỗi cổng kiểm soát có một kịch bản chứng minh nó hoạt động. Cột **Kết quả thực tế** để trống cho tới khi nhóm chạy thật; ghi kèm số build, thời gian và tên ảnh chụp (lưu ở `docs/images/`).

| # | Kịch bản | Kết quả mong đợi | Kết quả thực tế |
|---|---|---|---|
| **A** | **Phát hành** | | |
| KB1 | Merge 1 PR vào `master` | `zomato-dev` chạy tag mới, không ai chạy lệnh tay. Đo: thời gian từ lúc merge đến khi dev Healthy | |
| KB2 | SYNC `zomato-prod` trong khi gọi app liên tục | Prod chạy đúng digest của dev, không request nào lỗi | |
| KB3 | `git revert` commit phát hành trên `gitops` | Dev về bản cũ. Đo: thời gian khôi phục | |
| **B** | **Cổng bảo mật** | | |
| KB4 | PR chứa token giả | *Secret Scan* đỏ, không merge được | |
| KB5 | PR dùng base image cũ `node:16-alpine`, không cập nhật gói | *Trivy Image Scan* đỏ, image không lên Docker Hub | |
| KB6 | PR thêm mã vi phạm Quality Gate | *Quality Gate* đỏ | |
| KB7 | PR làm hỏng test | *Lint & Test* đỏ | |
| KB8 | PR bỏ `securityContext` của Deployment | *Config Scan* đỏ | |
| KB9 | Tạo Pod vi phạm trong `zomato-dev` | Kyverno từ chối | |
| KB12 | Gọi app prod từ Pod dev | Bị NetworkPolicy chặn, trong khi người dùng và Blackbox vẫn truy cập được | |
| **C** | **Vận hành** | | |
| KB10 | Đổi số Pod dev bằng `kubectl scale` | Argo CD tự đưa về 1. Đo: thời gian | |
| KB11 | Cho prod về 0 Pod | Discord nhận cảnh báo, rồi nhận tin khắc phục. Đo: thời gian | |

> PR thử nghiệm: đặt tên nhánh `test/kb<số>`, chụp kết quả rồi **đóng PR, không merge**.

## Lệnh cho từng kịch bản

**KB2.** Chạy trên máy cá nhân, rồi bấm SYNC. Dừng bằng Ctrl+C sau khi rollout xong.
```bash
while true; do curl -s -o /dev/null -m 3 -w '%{http_code}\n' http://<IP_K8S>:30080; sleep 0.2; done | tee kb2.txt
sort kb2.txt | uniq -c        # chỉ được có 200
```

**KB4.** Tự sinh chuỗi có dạng GitHub token nhưng không phải token thật:
```bash
echo "const token = \"ghp_$(openssl rand -hex 18)\";" > src/kb4.js
```
Xóa nhánh sau khi thử. Gitleaks quét cả lịch sử, nên nếu lỡ merge thì mọi build sau đều đỏ.

**KB5.** Trong Dockerfile, **chỉ sửa giai đoạn thứ hai**: đổi `FROM node:24-alpine` thành `FROM node:16-alpine` và xóa đoạn `apk upgrade --no-cache` cùng dấu `&&` theo sau, để lệnh bắt đầu bằng `RUN npm install -g serve`. Nếu giữ `apk upgrade` thì các gói Alpine được vá, npm lại bị xóa, nên Trivy có thể vẫn báo xanh. Lỗi mong đợi nằm ở `libcrypto3`, `libssl3`, `musl`.

**KB6.** Mức chặn phụ thuộc điều kiện của `Zomato-Gate`. Ví dụ thêm lại lỗi `color` khai báo hai lần trong `Footer.scss` mà nhóm từng gặp (bug mức Major).

**KB9.** Chạy trên máy Kubernetes:
```bash
kubectl -n zomato-dev run kb9 --image=nginx:latest
# Mong đợi: "admission webhook ... denied the request", kèm lý do
kubectl -n zomato-dev get pod kb9     # NotFound
```

**KB10.**
```bash
kubectl -n zomato-dev scale deployment zomato --replicas=3
kubectl -n zomato-dev get deployment zomato -w
```

**KB12.** Chạy trên máy Kubernetes:
```bash
IP=$(kubectl -n zomato-prod get svc zomato -o jsonpath='{.spec.clusterIP}')
kubectl -n zomato-dev exec deploy/zomato -- wget -T 5 -qO- http://$IP:3000   # phải báo timeout
curl -s -o /dev/null -w '%{http_code}\n' http://localhost:30080              # phải là 200
```
Trên Prometheus, `probe_success{job="zomato-http"}` vẫn phải bằng 1.

**KB11.** Prod không tự đồng bộ nên Argo CD không tự sửa. Chờ hơn 2 phút để cảnh báo bật, sau đó bấm SYNC để khôi phục.
```bash
kubectl -n zomato-prod scale deployment zomato --replicas=0
```
