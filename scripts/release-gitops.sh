#!/bin/bash
# Ghi phiên bản mới vào nhánh "gitops" để Argo CD triển khai.
#   - Chép thư mục k8s/ của commit đang phát hành sang nhánh gitops.
#   - Ghi cùng 1 tag + digest vào cả overlay dev và prod trong 1 commit,
#     nên prod chạy đúng image đã chạy ở dev.
# Biến cần có: IMAGE_TAG, IMAGE_DIGEST, SOURCE_COMMIT. Đăng nhập Git do Jenkins cấp.
set -euo pipefail

: "${IMAGE_TAG:?}" "${IMAGE_DIGEST:?}" "${SOURCE_COMMIT:?}"
SOURCE_BRANCH="${SOURCE_BRANCH:-master}"
GITOPS_BRANCH="${GITOPS_BRANCH:-gitops}"

[[ "$IMAGE_TAG" =~ ^[0-9]+-[0-9a-f]{7}$ ]] || { echo "Tag không hợp lệ: $IMAGE_TAG"; exit 1; }
[[ "$IMAGE_DIGEST" =~ ^sha256:[0-9a-f]{64}$ ]] || { echo "Digest không hợp lệ: $IMAGE_DIGEST"; exit 1; }

cd "$(dirname "${BASH_SOURCE[0]}")/.."
REPO_URL="${REPO_URL:-$(git remote get-url origin)}"

# master đã có commit mới hơn => build sau sẽ phát hành, không ghi đè bằng bản cũ
latest="$(git ls-remote "$REPO_URL" "refs/heads/$SOURCE_BRANCH" | cut -f1)"
if [ "$latest" != "$SOURCE_COMMIT" ]; then
  echo "Bỏ qua: $SOURCE_BRANCH đang ở ${latest:-?}, build này là $SOURCE_COMMIT."
  exit 0
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

if [ -n "$(git ls-remote "$REPO_URL" "refs/heads/$GITOPS_BRANCH")" ]; then
  git clone --quiet --single-branch --branch "$GITOPS_BRANCH" "$REPO_URL" "$work"
else
  echo "Tạo nhánh $GITOPS_BRANCH lần đầu"
  git init --quiet "$work"
  git -C "$work" checkout --quiet -b "$GITOPS_BRANCH"
  git -C "$work" remote add origin "$REPO_URL"
fi

rm -rf "$work/k8s"
cp -R k8s "$work/k8s"

for env in dev prod; do
  file="$work/k8s/overlays/$env/kustomization.yaml"
  sed -i -E \
    -e "s|^( +newTag: ).*|\1\"$IMAGE_TAG\"|" \
    -e "s|^( +digest: ).*|\1\"$IMAGE_DIGEST\"|" "$file"
  # sed không báo lỗi khi không khớp dòng nào nên phải kiểm tra lại
  grep -qF "newTag: \"$IMAGE_TAG\"" "$file" && grep -qF "digest: \"$IMAGE_DIGEST\"" "$file" \
    || { echo "Không ghi được tag vào overlay $env"; exit 1; }
done

cd "$work"
git config user.name "jenkins-ci"
git config user.email "jenkins-ci@users.noreply.github.com"
git add -A
if git diff --cached --quiet; then
  echo "Không có thay đổi."
  exit 0
fi
git commit --quiet -m "release: $IMAGE_TAG" -m "Source: $SOURCE_COMMIT"
git push origin "HEAD:refs/heads/$GITOPS_BRANCH"
echo "Đã ghi $IMAGE_TAG vào nhánh $GITOPS_BRANCH."
