#!/bin/bash
# Cài k3s trên EC2 Kubernetes. Chạy lại nhiều lần vẫn an toàn.
#   sudo bash scripts/k3s.sh
set -euo pipefail
[ "$(id -u)" -eq 0 ] || exec sudo -E bash "$0" "$@"

# Phiên bản phải nằm trong danh sách Argo CD hỗ trợ (3.6: Kubernetes 1.34 - 1.37)
K3S_CHANNEL="${K3S_CHANNEL:-v1.36}"

if ! grep -q '^/swapfile' /proc/swaps; then
  [ -f /swapfile ] || fallocate -l 2G /swapfile
  chmod 600 /swapfile
  mkswap /swapfile
  swapon /swapfile
  grep -q '^/swapfile' /etc/fstab || echo '/swapfile none swap sw 0 0' >> /etc/fstab
fi

# Tắt Traefik vì Caddy (scripts/https.sh) đã dùng cổng 80/443
curl -sfL https://get.k3s.io | INSTALL_K3S_CHANNEL="$K3S_CHANNEL" INSTALL_K3S_EXEC="--disable traefik" sh -

install -d -o ubuntu -g ubuntu -m 700 /home/ubuntu/.kube
install -o ubuntu -g ubuntu -m 600 /etc/rancher/k3s/k3s.yaml /home/ubuntu/.kube/config
grep -q 'KUBECONFIG=' /home/ubuntu/.bashrc \
  || echo 'export KUBECONFIG="$HOME/.kube/config"' >> /home/ubuntu/.bashrc

until [ -n "$(k3s kubectl get nodes -o name 2>/dev/null)" ]; do sleep 3; done
k3s kubectl wait --for=condition=Ready node --all --timeout=180s
k3s kubectl get nodes
