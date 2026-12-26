#!/bin/bash
# Cài Caddy làm reverse proxy HTTPS cho Jenkins (cổng 80/443).
# SonarQube (9000) xem qua SSH tunnel.
# Dùng: sudo bash scripts/https-ci.sh [domain]  (mặc định: <ip>.sslip.io)
set -euo pipefail
[ "$(id -u)" -eq 0 ] || exec sudo -E bash "$0" "$@"

DOMAIN="${1:-}"
if [ -z "$DOMAIN" ]; then
  TOKEN=$(curl -s -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 60")
  IP=$(curl -s -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/public-ipv4)
  DOMAIN="${IP//./-}.sslip.io"
fi
echo ">> Tên miền CI: ci.$DOMAIN"

if ! command -v caddy >/dev/null 2>&1; then
  apt-get update -y
  apt-get install -y debian-keyring debian-archive-keyring apt-transport-https curl gnupg
  curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/gpg.key' \
    | gpg --dearmor --yes -o /usr/share/keyrings/caddy-stable-archive-keyring.gpg
  curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/debian.deb.txt' \
    > /etc/apt/sources.list.d/caddy-stable.list
  apt-get update -y
  apt-get install -y caddy
fi

cat > /etc/caddy/Caddyfile <<EOF
# Sinh bởi scripts/https-ci.sh. Sửa xong chạy: sudo systemctl reload caddy

ci.$DOMAIN {
    header {
        X-Content-Type-Options "nosniff"
        X-Frame-Options "SAMEORIGIN"
        Referrer-Policy "strict-origin-when-cross-origin"
        -Server
    }
    reverse_proxy localhost:8080
}
EOF

caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile
systemctl enable caddy
systemctl restart caddy

echo ">> Xong. Jenkins HTTPS: https://ci.$DOMAIN"
echo ">> Nhớ cập nhật webhook GitHub sang https://ci.$DOMAIN/github-webhook/"
echo ">> và Jenkins URL trong Manage Jenkins -> System -> Jenkins Location."
echo ">> Log: sudo journalctl -u caddy -f"
