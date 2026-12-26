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
| KB13 | Tạo Pod dùng image chưa được Cosign ký (sau khi bật `Enforce`) | Kyverno `verifyImages` từ chối tạo Pod | |
| KB14 | Kiểm tra HTTP Security Headers & báo cáo OWASP ZAP DAST | Đủ `CSP`, `X-Frame-Options`, `X-Content-Type-Options`, `Referrer-Policy`, `Permissions-Policy`, `/healthz` trả `{"status":"ok"}`, artifact `zap-report.html` có sẵn | |
| KB15 | Chạy `kubectl exec` mở shell trong Pod `zomato-dev` | Falco (`modern_ebpf`) phát hiện và Falcosidekick gửi cảnh báo về Discord + Loki | |
| **C** | **Vận hành** | | |
| KB10 | Đổi số Pod dev bằng `kubectl scale` | Argo CD tự đưa về 1. Đo: thời gian | |
| KB11 | Cho prod về 0 Pod | Discord nhận cảnh báo, rồi nhận tin khắc phục. Đo: thời gian | |
| KB16 | Bắn tải vào `zomato-prod` bằng `scripts/load-test.sh` | HPA tự scale Pod từ 2 lên 5 khi CPU > 65%, Argo CD không kéo ngược lại | |
| KB17 | Đặt đơn full-stack (Register, Login, View Menu, Place Order) trên `zomato-prod` | Đơn lưu thật vào PostgreSQL, `GET /api/orders` trả về đơn, metric `zomato_orders_created_total` tăng | |
| KB18 | Sao lưu (`zomato-db-backup` CronJob) và khôi phục bằng `scripts/restore-db.sh` | Tạo file `.sql.gz`, khôi phục đủ số dòng `restaurants/users/orders` | |
| KB19 | Kiểm tra distributed trace trên Grafana Tempo | Gọi `GET /api/restaurants`, xem trace end-to-end từ `zomato-api` tới span PostgreSQL `SELECT` trên Tempo | |
| KB20 | Kiểm tra ESO đồng bộ AWS SSM Parameter Store và Terraform CI trên PR | Các `ExternalSecret` ở trạng thái `SecretSynced`; PR sửa `terraform/` tự chạy `fmt`, `validate`, `trivy config` | |

> PR thử nghiệm: đặt tên nhánh `test/kb<số>`, chụp kết quả rồi **đóng PR, không merge**.

## Lệnh cho từng kịch bản

KB2. Chạy trên máy cá nhân, rồi bấm SYNC. Dừng bằng Ctrl+C sau khi rollout xong.
```bash
while true; do curl -s -o /dev/null -m 3 -w '%{http_code}\n' http://<IP_K8S>:30080; sleep 0.2; done | tee kb2.txt
sort kb2.txt | uniq -c        # chỉ được có 200
```

KB4. Tự sinh chuỗi có dạng GitHub token nhưng không phải token thật:
```bash
echo "const token = \"ghp_$(openssl rand -hex 18)\";" > src/kb4.js
```
Xóa nhánh sau khi thử. Gitleaks quét cả lịch sử, nên nếu lỡ merge thì mọi build sau đều đỏ.

KB5. Trong Dockerfile, chỉ sửa giai đoạn thứ hai: đổi `FROM node:24-alpine` thành `FROM node:16-alpine` và xóa đoạn `apk upgrade --no-cache` cùng dấu `&&` theo sau, để lệnh bắt đầu bằng `RUN npm install -g serve`. Nếu giữ `apk upgrade` thì các gói Alpine được vá, npm lại bị xóa, nên Trivy có thể vẫn báo xanh. Lỗi mong đợi nằm ở `libcrypto3`, `libssl3`, `musl`.

KB6. Mức chặn phụ thuộc điều kiện của `Zomato-Gate`. Ví dụ thêm lại lỗi `color` khai báo hai lần trong `Footer.scss` mà nhóm từng gặp (bug mức Major).

KB9. Chạy trên máy Kubernetes:
```bash
kubectl -n zomato-dev run kb9 --image=nginx:latest
# Mong đợi: "admission webhook ... denied the request", kèm lý do
kubectl -n zomato-dev get pod kb9     # NotFound
```

KB10.
```bash
kubectl -n zomato-dev scale deployment zomato --replicas=3
kubectl -n zomato-dev get deployment zomato -w
```

KB12. Chạy trên máy Kubernetes:
```bash
IP=$(kubectl -n zomato-prod get svc zomato -o jsonpath='{.spec.clusterIP}')
kubectl -n zomato-dev exec deploy/zomato -- wget -T 5 -qO- http://$IP:3000   # phải báo timeout
curl -s -o /dev/null -w '%{http_code}\n' http://localhost:30080              # phải là 200
```
Trên Prometheus, `probe_success{job="zomato-http"}` vẫn phải bằng 1.

KB11. Prod không tự đồng bộ nên Argo CD không tự sửa. Chờ hơn 2 phút để cảnh báo bật, sau đó bấm SYNC để khôi phục.
```bash
kubectl -n zomato-prod scale deployment zomato --replicas=0
```

KB13. Trước tiên thay `cosign.pub` thật và đổi `validationFailureAction: Enforce` trong `k8s/platform/kyverno/policies/zomato-image-signature.yaml`. Sau đó thử tạo Pod dùng tag của image cũ chưa ký (hoặc bản đẩy tay lên Docker Hub):
```bash
kubectl -n zomato-dev run kb13 --image=iamduy06/zomato:<tag-chua-ky>
# Mong đợi: Kyverno từ chối vì thiếu chữ ký Cosign hợp lệ
kubectl -n zomato-dev get pod kb13     # NotFound
```

KB14. Kiểm tra header thực tế trên dev/prod và mở artifact `zap-report.html` của build Jenkins gần nhất:
```bash
curl -sI http://<IP_K8S>:30081/
curl -s http://<IP_K8S>:30081/healthz   # {"status":"ok"}
```

KB15. Mở shell trong Pod `zomato-dev` để kích hoạt custom rule của Falco:
```bash
kubectl -n zomato-dev exec -it deploy/zomato -- /bin/sh -c "id; exit"
# Mong đợi: Discord nhận cảnh báo WARNING "Shell Spawned in Zomato Container"
# và truy vấn {namespace="falco"} trên Grafana Loki thấy log tương ứng
```

KB16. Bắn tải vào `zomato-prod` từ máy có Docker:
```bash
bash scripts/load-test.sh http://<IP_K8S>:30080 90s 40
# Terminal khác theo dõi HPA và số Pod:
kubectl -n zomato-prod get hpa,pods -w
```

KB17. Mở `http://<IP_K8S>:30080`, kéo tới mục *Order from live restaurants*, lọc thành phố, chọn *View Menu*, *Add*, *Register/Login* rồi *Place Order*. Kiểm tra metric `zomato_orders_created_total` trên Prometheus (`http://localhost:30909`).

KB18. Kích hoạt thủ công 1 job từ CronJob backup và diễn tập restore:
```bash
kubectl -n zomato-prod create job --from=cronjob/zomato-db-backup kb18-backup
kubectl -n zomato-prod wait --for=condition=complete job/kb18-backup --timeout=120s
# Sau đó khôi phục bằng scripts/restore-db.sh
```

KB19. Mở Grafana (`http://localhost:30301`), vào *Explore*, chọn datasource Tempo và service `zomato-api`, rồi chạy truy vấn để xem span `HTTP GET /api/restaurants` và `pg.query`.

KB20. Kiểm tra External Secrets Operator (đồng bộ từ AWS SSM Parameter Store Standard Tier) trên cụm và tạo PR thử sửa comment trong `terraform/`:
```bash
kubectl get clustersecretstore,externalsecret -A
# Mong đợi: STATUS = SecretSynced
```
