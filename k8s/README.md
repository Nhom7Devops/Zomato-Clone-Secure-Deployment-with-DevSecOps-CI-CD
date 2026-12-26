# Kubernetes và GitOps

| Thư mục | Nội dung |
|---|---|
| `base/` | Deployment, StatefulSet, Service, NetworkPolicy 3 tầng dùng chung |
| `overlays/dev`, `overlays/prod` | Phần khác nhau giữa 2 môi trường |
| `argocd/` | Các Application và AppProject. Argo CD tự nạp cả thư mục này |
| `bootstrap/` | `root-app.yaml`, áp dụng tay 1 lần (đã có trong `scripts/argocd.sh`) |
| `platform/` | Kyverno, Falco, ESO, Tempo, kube-prometheus-stack, Loki, Alloy, luật cảnh báo, dashboard |

## Dev và prod

| | dev | prod |
|---|---|---|
| Namespace / cổng | `zomato-dev` / `30081` | `zomato-prod` / `30080` |
| Đồng bộ | Tự động (prune, selfHeal) | Thủ công: APP DIFF rồi SYNC |
| Số Pod | 1 | 2 (HPA scale 2-5 khi CPU > 65%), kèm PodDisruptionBudget |
| Image | cùng tag và digest | cùng tag và digest |

## Cơ chế phát hành

1. Jenkins chép `k8s/` từ commit của `master` sang nhánh `gitops`, ghi tag và digest (web và API) vào cả hai overlay trong một commit (`scripts/release-gitops.sh`).
2. Argo CD hỏi Git mỗi 60 giây, thấy commit mới thì tự đồng bộ `zomato-dev`.
3. `zomato-prod` hiện *OutOfSync* và chờ người duyệt.

`newTag: "0-placeholder"` trên `master` là cố ý. Không sửa tay và không `kubectl apply -k` trực tiếp từ `master`.

Lý do dùng nhánh `gitops` thay vì ghi thẳng vào `master`: nhánh `master` bắt buộc Pull Request, và commit của Jenkins vào `master` sẽ kích hoạt lại chính Jenkins tạo vòng lặp.

## Thứ tự triển khai (sync wave)

| Wave | Application |
|---|---|
| 0 | `kyverno`, `external-secrets` |
| 1 | `kyverno-policies`, `external-secrets-config` |
| 2 | `zomato-dev` |
| 3 | `monitoring` |
| 4 | `blackbox`, `monitoring-config`, `loki`, `tempo` |
| 5 | `alloy`, `falco` |
| 6 | `zomato-prod` |

App `root` ở trạng thái *Progressing* cho tới khi `zomato-prod` được SYNC lần đầu. Đây là hành vi bình thường.

## Thao tác thường dùng

```bash
# Mật khẩu Argo CD và Grafana (user: admin), chạy trên máy Kubernetes
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo
kubectl -n monitoring get secret grafana-admin -o jsonpath='{.data.admin-password}' | base64 -d; echo

# Trạng thái chung
kubectl -n argocd get applications
kubectl get pods -A
```

Đưa lên prod: kiểm tra app ở cổng `30081`, mở Argo CD chọn `zomato-prod`, xem *APP DIFF* đối chiếu tag rồi bấm *SYNC*.

Rollback:
```bash
git fetch origin && git switch gitops && git pull
git log --oneline                 # tìm commit "release: ..." bị lỗi
git revert --no-edit <commit> && git push
```
Dev tự về bản cũ; prod cần bấm SYNC. Sau đó sửa lỗi trên `master`, vì lần phát hành tiếp theo sẽ lấy lại nội dung từ `master`.

Kiểm tra manifest trước khi mở PR (cần Docker): `bash scripts/validate-manifests.sh`

## Chính sách Kyverno và bảo mật runtime

- `zomato-pod-security` chặn Pod trong `zomato-dev`, `zomato-prod` nếu image không thuộc `iamduy06/zomato`, `iamduy06/zomato-api` hoặc `postgres:17-alpine`, dùng tag `latest`, chạy privileged hoặc bằng root, hay thiếu `requests` CPU/RAM.
- `zomato-image-signature` xác thực chữ ký Cosign cho digest của image (`verifyImages`). Mặc định ở chế độ `Audit` cho tới khi nhóm sinh cặp key Cosign, nạp `cosign-key` / `cosign-password` lên Jenkins, dán `cosign.pub` thật vào policy và đổi sang `Enforce`.
- Falco (`modern_ebpf`) và Falcosidekick theo dõi hành vi runtime trong `zomato-dev`, `zomato-prod` (mở shell, đọc `/etc/passwd` hoặc `/etc/shadow`, chạy `curl`/`wget`/`nc` bất thường) rồi gửi cảnh báo về Loki và Discord.

`failurePolicy: Ignore`: khi Kyverno đang tắt thì Pod vẫn tạo được. Đây là đánh đổi để cụm 1 node không bị khóa khi khởi động lại.

## Tách mạng dev và prod

NetworkPolicy 3 tầng tách `web`, `api` và `db` theo từng namespace:
- `zomato` chỉ nhận traffic từ bên ngoài cụm (NodePort), gateway `cni0` (`10.42.0.1/32` cho Caddy và `localhost:30080` sau SNAT) và từ `monitoring` (Blackbox); egress chỉ tới `zomato-api:4000` và DNS.
- `zomato-api` chỉ nhận từ `zomato` và `monitoring`; egress chỉ tới `zomato-db:5432`, Tempo (`4318`) và DNS.
- `zomato-db` chỉ nhận từ `zomato-api` và `zomato-db-backup`; `egress: []`.

Dải `10.42.0.0/16` là dải IP Pod mặc định của k3s; đổi `--cluster-cidr` thì sửa theo.

## Cài lại bằng tay

```bash
sudo bash scripts/k3s.sh
sudo bash scripts/argocd.sh <IP nội bộ máy CI>    # terraform output ci_private_ip
sudo bash scripts/platform-secrets.sh             # webhook Discord cho cảnh báo
```

Repo private: thêm repo vào Argo CD (*Settings > Repositories*) bằng token chỉ có quyền đọc.
