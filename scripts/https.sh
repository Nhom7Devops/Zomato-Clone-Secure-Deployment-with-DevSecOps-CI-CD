#!/bin/bash
# Cài Caddy làm reverse proxy HTTPS cho 2 môi trường của Zomato (prod và dev).
# Chạy trên EC2 Kubernetes. Argo CD, Grafana, Prometheus chỉ xem qua SSH tunnel.
# Caddy tự xin và tự gia hạn chứng chỉ Let's Encrypt (không cần certbot).
#
# Cách dùng (trên EC2 Kubernetes):  sudo bash scripts/https.sh <tên-miền-gốc>
#   vd: sudo bash scripts/https.sh 18-141-104-170.sslip.io
# Không truyền tham số => tự dùng <ip-public>.sslip.io (miễn phí, không cần đăng ký).
#
# Yêu cầu: Security Group mở cổng 80 và 443 (Let's Encrypt kiểm tra qua cổng 80).
set -euo pipefail

DOMAIN="${1:-}"
if [ -z "$DOMAIN" ]; then
  TOKEN=$(curl -s -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 60")
  IP=$(curl -s -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/public-ipv4)
  DOMAIN="${IP//./-}.sslip.io"
fi
echo ">> Tên miền gốc: $DOMAIN"

# 1. Cài Caddy từ repo chính thức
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

# 2. Mỗi bản web một subdomain, Caddy chuyển tiếp vào cổng nội bộ
cat > /etc/caddy/Caddyfile <<EOF
# Sinh bởi scripts/https.sh. Sửa xong chạy: sudo systemctl reload caddy

$DOMAIN, zomato.$DOMAIN {
    reverse_proxy localhost:30080
}

dev.$DOMAIN {
    reverse_proxy localhost:30081
}
EOF

caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile
systemctl enable caddy
systemctl restart caddy

echo ">> Xong. Các địa chỉ HTTPS:"
for s in zomato dev; do
  echo "   https://$s.$DOMAIN"
done
echo ">> Chứng chỉ được cấp ở lần truy cập đầu (vài giây). Log: sudo journalctl -u caddy -f"
