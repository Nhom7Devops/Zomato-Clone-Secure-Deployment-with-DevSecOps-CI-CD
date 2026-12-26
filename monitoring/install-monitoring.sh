#!/bin/bash
# Cài Node Exporter trên máy CI. Prometheus, Grafana, Loki, Alertmanager chạy trong
# cụm Kubernetes (k8s/platform) và lấy metrics của máy này qua mạng nội bộ.
# Chạy: sudo bash monitoring/install-monitoring.sh   (chạy lại nhiều lần vẫn an toàn)
set -euo pipefail

NODE_EXPORTER_VERSION="${NODE_EXPORTER_VERSION:-1.8.2}"

if [ "$(id -u)" -ne 0 ]; then
  exec sudo -E bash "$0" "$@"
fi

case "$(uname -m)" in
  x86_64)  ARCH=amd64 ;;
  aarch64) ARCH=arm64 ;;
  *) echo "Kiến trúc không hỗ trợ: $(uname -m)"; exit 1 ;;
esac

export DEBIAN_FRONTEND=noninteractive
apt-get update -y
apt-get install -y wget curl tar

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

create_user() {
  id "$1" &>/dev/null || useradd --system --no-create-home --shell /usr/sbin/nologin "$1"
}

# ---------------------------------------------------------------------------
# Node Exporter
# ---------------------------------------------------------------------------
echo ">>> Cài Node Exporter v${NODE_EXPORTER_VERSION}"
create_user node_exporter
NE="node_exporter-${NODE_EXPORTER_VERSION}.linux-${ARCH}"
wget -q -O "$TMP/ne.tar.gz" \
  "https://github.com/prometheus/node_exporter/releases/download/v${NODE_EXPORTER_VERSION}/${NE}.tar.gz"
tar -xzf "$TMP/ne.tar.gz" -C "$TMP"
install -m 0755 "$TMP/$NE/node_exporter" /usr/local/bin/node_exporter

cat > /etc/systemd/system/node_exporter.service <<'EOF'
[Unit]
Description=Prometheus Node Exporter
Wants=network-online.target
After=network-online.target

[Service]
User=node_exporter
Group=node_exporter
Type=simple
ExecStart=/usr/local/bin/node_exporter --web.listen-address=:9100 --collector.systemd
Restart=on-failure

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable node_exporter
systemctl restart node_exporter

sleep 2
curl -fs -o /dev/null http://localhost:9100/metrics && echo "Node Exporter OK"
echo "Nhớ cài plugin Jenkins 'Prometheus metrics' để có metrics của Jenkins."
