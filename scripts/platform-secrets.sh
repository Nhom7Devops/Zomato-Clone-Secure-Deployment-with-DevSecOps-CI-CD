#!/bin/bash
# Ghi URL webhook Discord cho Alertmanager và Falcosidekick.
# Nhập từ bàn phím nên không lưu trong Git, Terraform state hay lịch sử lệnh.
#   sudo bash scripts/platform-secrets.sh
set -euo pipefail
[ "$(id -u)" -eq 0 ] || exec sudo -E bash "$0" "$@"

read -rsp "URL webhook Discord: " url; echo
[[ "$url" == https://discord.com/api/webhooks/* || "$url" == https://discordapp.com/api/webhooks/* ]] \
  || { echo "URL không đúng dạng https://discord.com/api/webhooks/..."; exit 1; }

for ns in monitoring falco; do
  k3s kubectl create namespace "$ns" --dry-run=client -o yaml | k3s kubectl apply -f -
done

printf '%s' "$url" | k3s kubectl -n monitoring create secret generic alertmanager-discord \
  --from-file=webhook-url=/dev/stdin --dry-run=client -o yaml | k3s kubectl apply -f -
printf '%s' "$url" | k3s kubectl -n falco create secret generic falco-discord \
  --from-file=webhook-url=/dev/stdin --dry-run=client -o yaml | k3s kubectl apply -f -
echo "Xong. Alertmanager và Falcosidekick sẽ nạp giá trị mới sau ít giây (Falcosidekick cần restart Pod nếu cần)."
