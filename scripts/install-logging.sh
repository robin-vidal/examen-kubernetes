#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

CONTEXT="${KUBE_CONTEXT:-minikube}"
KUBECTL="kubectl --context $CONTEXT"

helm repo add opensearch https://opensearch-project.github.io/helm-charts/ --force-update
helm repo add fluent https://fluent.github.io/helm-charts --force-update

helm upgrade --install opensearch opensearch/opensearch \
  --kube-context "$CONTEXT" \
  --version 3.11.0 \
  --namespace logging --create-namespace \
  -f manifests/logging/values-opensearch.yaml \
  --wait --timeout 15m

helm upgrade --install opensearch-dashboards opensearch/opensearch-dashboards \
  --kube-context "$CONTEXT" \
  --version 3.10.0 \
  --namespace logging \
  -f manifests/logging/values-opensearch-dashboards.yaml \
  --wait --timeout 10m

$KUBECTL apply -f manifests/logging/fluent-bit-parsers.yaml

helm upgrade --install fluent-bit fluent/fluent-bit \
  --kube-context "$CONTEXT" \
  --version 0.59.1 \
  --namespace logging \
  -f manifests/logging/values-fluentbit.yaml \
  --wait --timeout 5m
