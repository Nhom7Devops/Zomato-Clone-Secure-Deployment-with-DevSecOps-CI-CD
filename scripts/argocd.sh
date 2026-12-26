#!/bin/bash
# Cài Argo CD và nạp Application gốc. Chạy lại nhiều lần vẫn an toàn.
#   sudo bash scripts/argocd.sh <IP-nội-bộ-của-EC2-CI>
set -euo pipefail
[ "$(id -u)" -eq 0 ] || exec sudo -E bash "$0" "$@"

CI_PRIVATE_IP="${1:?Thiếu IP nội bộ của EC2 CI (terraform output ci_private_ip)}"
ARGOCD_VERSION="${ARGOCD_VERSION:-v3.6.7}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
k() { k3s kubectl "$@"; }

for ns in argocd monitoring falco; do
  k create namespace "$ns" --dry-run=client -o yaml | k apply -f -
done

# Secret: tạo sẵn trong cụm khi chưa dùng ESO
if ! k -n monitoring get secret grafana-admin >/dev/null 2>&1; then
  k -n monitoring create secret generic grafana-admin \
    --from-literal=admin-user=admin --from-literal=admin-password="$(openssl rand -hex 12)"
fi
if ! k -n monitoring get secret alertmanager-discord >/dev/null 2>&1; then
  # Giá trị tạm để Alertmanager khởi động; ghi URL thật bằng scripts/platform-secrets.sh
  k -n monitoring create secret generic alertmanager-discord \
    --from-literal=webhook-url=https://discord.invalid/chua-cau-hinh
fi
if ! k -n falco get secret falco-discord >/dev/null 2>&1; then
  # Giá trị tạm để Falcosidekick khởi động; ghi URL thật bằng scripts/platform-secrets.sh
  k -n falco create secret generic falco-discord \
    --from-literal=webhook-url=https://discord.invalid/chua-cau-hinh
fi
# Secret ứng dụng tạm (ESO sẽ đồng bộ đè khi kết nối SSM Parameter Store)
for app_ns in zomato-dev zomato-prod; do
  k create namespace "$app_ns" --dry-run=client -o yaml | k apply -f -
  if ! k -n "$app_ns" get secret zomato-db-secrets >/dev/null 2>&1; then
    db_pass="$(openssl rand -hex 16)"
    k -n "$app_ns" create secret generic zomato-db-secrets \
      --from-literal=postgres-db=zomato \
      --from-literal=postgres-user=zomato \
      --from-literal=postgres-password="$db_pass"
    k -n "$app_ns" create secret generic zomato-api-secrets \
      --from-literal=database-url="postgres://zomato:${db_pass}@zomato-db:5432/zomato" \
      --from-literal=jwt-secret="$(openssl rand -hex 32)"
  fi
done

# Địa chỉ EC2 CI cho Prometheus (IP nội bộ giữ nguyên khi Stop/Start)
k apply -f - <<EOF
apiVersion: v1
kind: Service
metadata:
  name: ci-server
  namespace: monitoring
spec:
  ports:
    - { name: jenkins, port: 8080 }
    - { name: node, port: 9100 }
---
apiVersion: discovery.k8s.io/v1
kind: EndpointSlice
metadata:
  name: ci-server-1
  namespace: monitoring
  labels:
    kubernetes.io/service-name: ci-server
addressType: IPv4
endpoints:
  - addresses: ["$CI_PRIVATE_IP"]
ports:
  - { name: jenkins, port: 8080, protocol: TCP }
  - { name: node, port: 9100, protocol: TCP }
EOF

# Argo CD
k apply -n argocd --server-side --force-conflicts \
  -f "https://raw.githubusercontent.com/argoproj/argo-cd/${ARGOCD_VERSION}/manifests/install.yaml"

# Health check để wave sau chờ wave trước Healthy; hỏi Git mỗi 60 giây
patch="$(mktemp)"
trap 'rm -f "$patch"' EXIT
cat > "$patch" <<'EOF'
data:
  timeout.reconciliation: 60s
  timeout.reconciliation.jitter: 10s
  resource.compareoptions: |
    ignoreAggregatedRoles: true
  resource.customizations.health.argoproj.io_Application: |
    hs = {}
    hs.status = "Progressing"
    hs.message = ""
    if obj.status ~= nil and obj.status.health ~= nil then
      hs.status = obj.status.health.status
      if obj.status.health.message ~= nil then
        hs.message = obj.status.health.message
      end
    end
    return hs
EOF
k -n argocd patch configmap argocd-cm --type merge --patch-file "$patch"

# NodePort chỉ để xem qua SSH tunnel, Security Group không mở cổng này
k -n argocd patch service argocd-server --type strategic \
  -p '{"spec":{"type":"NodePort","ports":[{"port":443,"nodePort":30443}]}}'

# Không dùng SSO, ApplicationSet, notifications: tắt để tiết kiệm RAM
k -n argocd scale deployment argocd-dex-server argocd-applicationset-controller \
  argocd-notifications-controller --replicas=0

k -n argocd rollout restart deployment argocd-server argocd-repo-server
k -n argocd rollout restart statefulset argocd-application-controller
k -n argocd rollout status deployment argocd-server --timeout=300s
k -n argocd rollout status statefulset argocd-application-controller --timeout=300s

k apply -f "$ROOT/k8s/bootstrap/root-app.yaml"

cat <<'EOF'

Xong. Root app báo lỗi cho tới khi Jenkins tạo nhánh "gitops" (build master đầu tiên).
Mật khẩu Argo CD (user admin):
  kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo
Mật khẩu Grafana (user admin):
  kubectl -n monitoring get secret grafana-admin -o jsonpath='{.data.admin-password}' | base64 -d; echo
Webhook Discord cho cảnh báo:  sudo bash scripts/platform-secrets.sh
EOF
