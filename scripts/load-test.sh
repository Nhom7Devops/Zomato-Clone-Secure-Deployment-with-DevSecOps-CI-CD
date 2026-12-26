#!/bin/bash
# Bắn tải bằng container hey để kiểm tra HPA trên zomato-prod.
# Dùng: bash scripts/load-test.sh [URL] [DURATION] [CONCURRENCY]
set -euo pipefail

URL="${1:-http://localhost:30080}"
DURATION="${2:-90s}"
CONCURRENCY="${3:-40}"

echo ">>> Bắn tải tới ${URL} (duration=${DURATION}, concurrency=${CONCURRENCY})"
echo ">>> Mở terminal khác chạy: kubectl -n zomato-prod get hpa,pods -w"
docker run --rm --network host williamyeh/hey:latest -z "$DURATION" -c "$CONCURRENCY" "$URL"
