#!/bin/bash
# Cài Cosign trên máy CI để ký và xác thực chữ ký Docker image. Chạy lại nhiều lần vẫn an toàn.
#   sudo bash scripts/cosign.sh
set -euo pipefail

COSIGN_VERSION="${COSIGN_VERSION:-2.4.3}"

if [ "$(id -u)" -ne 0 ]; then
  exec sudo -E bash "$0" "$@"
fi

case "$(uname -m)" in
  x86_64)  ARCH=amd64 ;;
  aarch64) ARCH=arm64 ;;
  *) echo "Kiến trúc không hỗ trợ: $(uname -m)"; exit 1 ;;
esac

export DEBIAN_FRONTEND=noninteractive
if ! command -v curl >/dev/null 2>&1 || ! command -v sha256sum >/dev/null 2>&1; then
  apt-get update -y
  apt-get install -y curl coreutils
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

BASE_URL="https://github.com/sigstore/cosign/releases/download/v${COSIGN_VERSION}"
BIN="cosign-linux-${ARCH}"

echo ">>> Tải Cosign v${COSIGN_VERSION} (${ARCH})"
curl -fsSL -o "$TMP/${BIN}" "${BASE_URL}/${BIN}"
curl -fsSL -o "$TMP/cosign_checksums.txt" "${BASE_URL}/cosign_checksums.txt"

echo ">>> Kiểm tra checksum SHA256"
(
  cd "$TMP"
  grep -F "  ${BIN}" cosign_checksums.txt | sha256sum -c -
)

install -m 0755 "$TMP/${BIN}" /usr/local/bin/cosign
cosign version
