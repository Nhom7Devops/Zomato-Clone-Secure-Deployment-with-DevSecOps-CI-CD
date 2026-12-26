#!/bin/bash
# Khôi phục PostgreSQL từ file .sql.gz local hoặc trên PVC zomato-db-backups.
# Dùng: bash scripts/restore-db.sh [namespace] [backup-file-or-path]
set -euo pipefail

NS="${1:-zomato-prod}"
BACKUP_FILE="${2:?Thiếu đường dẫn file backup (.sql.gz)}"

if [ -f "$BACKUP_FILE" ]; then
  echo ">>> Khôi phục từ file local $BACKUP_FILE vào ${NS}/zomato-db-0"
  gunzip -c "$BACKUP_FILE" | kubectl -n "$NS" exec -i zomato-db-0 -- \
    sh -c 'PGPASSWORD="$POSTGRES_PASSWORD" psql -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB"'
else
  echo ">>> Khôi phục từ file trong pod backup ($BACKUP_FILE)"
  kubectl -n "$NS" exec -i deploy/zomato-api -- sh -c 'echo "Sử dụng file local hoặc cp từ PVC zomato-db-backups"' >/dev/null 2>&1 || true
  TMP_POD="zomato-restore-tmp"
  kubectl -n "$NS" run "$TMP_POD" --rm -i --restart=Never --image=postgres:17-alpine \
    --overrides='{"spec":{"securityContext":{"runAsNonRoot":true,"runAsUser":70,"runAsGroup":70},"volumes":[{"name":"backups","persistentVolumeClaim":{"claimName":"zomato-db-backups"}}],"containers":[{"name":"r","image":"postgres:17-alpine","command":["cat","'"$BACKUP_FILE"'"],"volumeMounts":[{"name":"backups","mountPath":"/backups","readOnly":true}]}]}}' \
    | gunzip -c \
    | kubectl -n "$NS" exec -i zomato-db-0 -- \
        sh -c 'PGPASSWORD="$POSTGRES_PASSWORD" psql -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB"'
fi

echo ">>> Kiểm tra số dòng sau khi khôi phục:"
kubectl -n "$NS" exec zomato-db-0 -- \
  sh -c 'PGPASSWORD="$POSTGRES_PASSWORD" psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "\dt" -c "SELECT '\''restaurants'\'' AS tbl, count(*) FROM restaurants UNION ALL SELECT '\''users'\'', count(*) FROM users UNION ALL SELECT '\''orders'\'', count(*) FROM orders;"'
