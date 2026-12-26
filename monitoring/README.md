# Giám sát

Prometheus, Grafana, Loki, Tempo và Alertmanager chạy trong cụm Kubernetes do Argo CD quản lý. Cấu hình nằm ở `k8s/platform/`. Thư mục này chỉ giữ script cài Node Exporter cho máy CI.

```
Máy CI:   Jenkins :8080/prometheus, Node Exporter :9100 --+ (mạng nội bộ)
Cụm:      kube-state-metrics, Node Exporter, Argo CD -----+-> Prometheus -> Alertmanager -> Discord
          Blackbox gọi HTTP tới app dev/prod -------------+       |
          log của Pod (gồm Falco) -> Alloy -> Loki ---------------+-> Grafana
          OTLP Traces từ zomato-api -> Tempo ---------------------+
          Falco eBPF -> Falcosidekick -> Loki + Discord
```

Blackbox Exporter gọi app mỗi 30 giây để đo trạng thái HTTP và thời gian phản hồi. Backend `zomato-api` xuất `/metrics` cho Prometheus và gửi trace OTLP HTTP về Tempo.

## Cấu hình ban đầu

1. Cài plugin **Prometheus metrics** trên Jenkins.
2. Trên máy Kubernetes: `sudo bash scripts/platform-secrets.sh`, dán webhook Discord.
3. Mở SSH tunnel, vào `http://localhost:30909/targets`: các target phải **UP**. Target `zomato-prod` chỉ UP sau lần SYNC đầu tiên.

## Dashboard (Grafana, `http://localhost:30301`)

| Dashboard | Nội dung |
|---|---|
| Zomato Overview | Số Pod, HTTP, thời gian phản hồi, CPU/RAM, trạng thái Argo CD, log |
| Node Exporter Full (1860) | CPU, RAM, ổ đĩa của cả 2 máy |
| Jenkins (9964) | Số build, thời gian, executor |

Zomato Overview nằm trong Git (`k8s/platform/monitoring/config/zomato-overview.json`). Sửa trên giao diện sẽ mất; hãy xuất JSON và commit.

## Luật cảnh báo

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

## Xử lý lỗi

| Hiện tượng | Cách xử lý |
|---|---|
| Target `jenkins` hoặc `ci-node` DOWN | Kiểm tra IP: `kubectl -n monitoring get endpointslice ci-server-1`. Sai thì chạy lại `scripts/argocd.sh <IP>` |
| Cảnh báo có trên Alertmanager nhưng Discord không nhận | Chưa chạy `platform-secrets.sh` |
| Pod bị `OOMKilled` | Tăng `limits.memory` trong `k8s/platform/` qua Pull Request |
