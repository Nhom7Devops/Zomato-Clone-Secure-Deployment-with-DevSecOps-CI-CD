#!/bin/bash
# Ghi URL webhook Discord cho Alertmanager. Nhập từ bàn phím nên không lưu trong
# Git, Terraform state hay lịch sử lệnh.
#   sudo bash scripts/platform-secrets.sh
set -euo pipefail
[ "$(id -u)" -eq 0 ] || exec sudo -E bash "$0" "$@"

read -rsp "URL webhook Discord: " url; echo
[[ "$url" == https://discord.com/api/webhooks/* || "$url" == https://discordapp.com/api/webhooks/* ]] \
  || { echo "URL không đúng dạng https://discord.com/api/webhooks/..."; exit 1; }

printf '%s' "$url" | k3s kubectl -n monitoring create secret generic alertmanager-discord \
  --from-file=webhook-url=/dev/stdin --dry-run=client -o yaml | k3s kubectl apply -f -
echo "Xong. Alertmanager đọc giá trị mới sau khoảng 1 phút."
