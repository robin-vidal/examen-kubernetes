#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

set -a
source .env
set +a

CONTEXT="${KUBE_CONTEXT:-minikube}"
KUBECTL="kubectl --context $CONTEXT"

helm repo add hashicorp https://helm.releases.hashicorp.com --force-update

helm upgrade --install vault hashicorp/vault \
  --kube-context "$CONTEXT" \
  --version 0.35.0 \
  --namespace vault --create-namespace \
  --set server.dev.enabled=true \
  --set injector.enabled=false \
  --wait --timeout 5m

$KUBECTL wait pod/vault-0 -n vault --for=condition=Ready --timeout=5m

vault() {
  $KUBECTL exec -i -n vault vault-0 -- env VAULT_TOKEN=root vault "$@"
}

vault secrets list -format=json < /dev/null | grep -q '"database/"' \
  || vault secrets enable database < /dev/null

printf '%s' "$DB_PASSWORD" | vault write database/config/postgresql \
  plugin_name=postgresql-database-plugin \
  allowed_roles=ro \
  connection_url="postgresql://{{username}}:{{password}}@postgres.db.svc.cluster.local:5432/${DB_NAME}?sslmode=disable" \
  username="$DB_USER" \
  password=-

vault write database/roles/ro \
  db_name=postgresql \
  default_ttl=1h \
  max_ttl=24h \
  creation_statements="$(cat manifests/vault/creation.sql)" \
  revocation_statements="$(cat manifests/vault/revocation.sql)" \
  rollback_statements="$(cat manifests/vault/rollback.sql)" < /dev/null
