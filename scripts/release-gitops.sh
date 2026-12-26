#!/bin/bash
# Ghi bản phát hành mới (web + API) vào nhánh gitops để Argo CD kéo về.
# Biến môi trường: IMAGE_TAG, IMAGE_DIGEST, API_IMAGE_DIGEST, SOURCE_COMMIT.
set -euo pipefail

: "${IMAGE_TAG:?}" "${IMAGE_DIGEST:?}" "${API_IMAGE_DIGEST:?}" "${SOURCE_COMMIT:?}"
SOURCE_BRANCH="${SOURCE_BRANCH:-master}"
GITOPS_BRANCH="${GITOPS_BRANCH:-gitops}"

[[ "$IMAGE_TAG" =~ ^[0-9]+-[0-9a-f]{7}$ ]] || { echo "Tag không hợp lệ: $IMAGE_TAG"; exit 1; }
[[ "$IMAGE_DIGEST" =~ ^sha256:[0-9a-f]{64}$ ]] || { echo "Digest web không hợp lệ: $IMAGE_DIGEST"; exit 1; }
[[ "$API_IMAGE_DIGEST" =~ ^sha256:[0-9a-f]{64}$ ]] || { echo "Digest API không hợp lệ: $API_IMAGE_DIGEST"; exit 1; }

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

update_image() {
  local file="$1" image_name="$2" tag="$3" digest="$4"
  awk -v img="$image_name" -v tag="$tag" -v dig="$digest" '
    $0 ~ "- name: " img "$" { in_block=1; print; next }
    in_block && /^ +newTag: / { sub(/: .*/, ": \"" tag "\""); print; next }
    in_block && /^ +digest: / { sub(/: .*/, ": \"" dig "\""); in_block=0; print; next }
    { print }
  ' "$file" > "${file}.tmp"
  mv "${file}.tmp" "$file"
  grep -qF "digest: \"$digest\"" "$file" \
    || { echo "Không ghi được digest của $image_name vào $file"; exit 1; }
}

for env in dev prod; do
  file="$work/k8s/overlays/$env/kustomization.yaml"
  update_image "$file" "iamduy06/zomato" "$IMAGE_TAG" "$IMAGE_DIGEST"
  update_image "$file" "iamduy06/zomato-api" "$IMAGE_TAG" "$API_IMAGE_DIGEST"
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
echo "Đã ghi $IMAGE_TAG (web + api) vào nhánh $GITOPS_BRANCH."
