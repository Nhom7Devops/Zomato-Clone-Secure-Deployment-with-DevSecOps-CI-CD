#!/bin/bash
# Render mọi thư mục Kustomize và kiểm tra theo schema của Kubernetes,
# để lỗi cú pháp bị phát hiện ở Pull Request thay vì lúc Argo CD đồng bộ.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

CRDS='https://raw.githubusercontent.com/datreeio/CRDs-catalog/main/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json'

render() { docker run --rm -v "$PWD/k8s:/k8s:ro" registry.k8s.io/kustomize/kustomize:v5.7.1 build "/k8s/$1"; }
check() {
  docker run --rm -i ghcr.io/yannh/kubeconform:v0.8.0 -strict -summary -ignore-missing-schemas \
    -schema-location default -schema-location "$CRDS" -
}

for dir in overlays/dev overlays/prod platform/monitoring/config platform/logging/loki platform/tracing/tempo platform/secrets/config; do
  echo ">> k8s/$dir"
  render "$dir" | check
done

echo ">> Application của Argo CD và chính sách Kyverno"
for file in k8s/argocd/*.yaml k8s/bootstrap/*.yaml k8s/platform/kyverno/policies/*.yaml; do
  echo "---"
  cat "$file"
done | check
