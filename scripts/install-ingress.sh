#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

CONTEXT="${KUBE_CONTEXT:-minikube}"
KUBECTL="kubectl --context $CONTEXT"

minikube addons enable ingress -p "$CONTEXT"

helm repo add jetstack https://charts.jetstack.io --force-update

helm upgrade --install cert-manager jetstack/cert-manager \
  --kube-context "$CONTEXT" \
  --version v1.22.0 \
  --namespace cert-manager --create-namespace \
  --set crds.enabled=true \
  --wait --timeout 5m

$KUBECTL apply -f manifests/cert-manager
$KUBECTL wait certificate/app-localhost-tls -n todolist --for=condition=Ready --timeout=2m
$KUBECTL apply -f manifests/ingress
