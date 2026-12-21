#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

set -a
source .env
set +a

KUBECTL="kubectl --context ${KUBE_CONTEXT:-minikube}"

$KUBECTL create secret generic postgres-credentials -n db \
  --from-literal=POSTGRES_DB="$DB_NAME" \
  --from-literal=POSTGRES_USER="$DB_USER" \
  --from-literal=POSTGRES_PASSWORD="$DB_PASSWORD" \
  --dry-run=client -o yaml | $KUBECTL apply -f -

$KUBECTL create secret generic backend-credentials -n todolist \
  --from-literal=DB_USER="$DB_USER" \
  --from-literal=DB_PASSWORD="$DB_PASSWORD" \
  --dry-run=client -o yaml | $KUBECTL apply -f -
