#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

CONTEXT="${KUBE_CONTEXT:-minikube}"
KUBECTL="kubectl --context $CONTEXT"

helm repo add prometheus-community https://prometheus-community.github.io/helm-charts --force-update

helm upgrade --install prometheus prometheus-community/kube-prometheus-stack \
  --kube-context "$CONTEXT" \
  --version 97.3.1 \
  --namespace monitoring --create-namespace \
  --wait --timeout 10m

$KUBECTL apply -f manifests/monitoring

$KUBECTL create configmap todolist-dashboard -n monitoring \
  --from-file=todolist.json=resources/dashboard.json \
  --dry-run=client -o yaml | $KUBECTL apply -f -
$KUBECTL label configmap todolist-dashboard -n monitoring grafana_dashboard=1 --overwrite
