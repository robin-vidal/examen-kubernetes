# Déploiement

## Prérequis

Docker, Minikube, `kubectl`, `helm`. Prévoir environ 10 Go de RAM pour le cluster.

## Cluster et images

```bash
minikube start --driver=docker --cpus=6 --memory=10g

docker build -t exam-kubernetes-backend:latest ./backend
docker build -t exam-kubernetes-frontend:latest --build-arg VITE_API_BASE_URL="" ./frontend
minikube image load exam-kubernetes-backend:latest
minikube image load exam-kubernetes-frontend:latest
```

## Secrets

```bash
cp .env.example .env
```

Remplacer `DB_PASSWORD` dans `.env`. Garder `DB_NAME=tpkubernetes`, ce nom est aussi utilisé dans la ConfigMap du backend et dans les requêtes SQL de Vault.

## Application

```bash
kubectl config use-context minikube
kubectl apply -f manifests/namespaces.yaml
./scripts/create-secrets.sh
kubectl apply -f manifests/database
kubectl rollout status deployment/postgres -n db
kubectl apply -f manifests/backend -f manifests/frontend
kubectl rollout status deployment/backend -n todolist

POD=$(kubectl get pod -n todolist -l app=backend -o jsonpath='{.items[0].metadata.name}')
kubectl cp resources/init_db.py todolist/$POD:/tmp/init_db.py
kubectl exec -n todolist $POD -- python3 /tmp/init_db.py
```

## Composants

```bash
./scripts/install-monitoring.sh
./scripts/install-vault.sh
./scripts/install-ingress.sh
./scripts/install-logging.sh
```

Dans OpenSearch Dashboards, créer ensuite l'index pattern `todolist*` avec `@timestamp` comme champ de temps.

## Accès

| Interface | Commande | Adresse |
|---|---|---|
| Application | `sudo -E minikube tunnel` | https://app.localhost |
| Grafana | `kubectl port-forward svc/prometheus-grafana 3000:80 -n monitoring` | http://localhost:3000 |
| Prometheus | `kubectl port-forward svc/prometheus-kube-prometheus-prometheus 9090 -n monitoring` | http://localhost:9090 |
| Vault | `kubectl port-forward svc/vault 8200 -n vault` | http://localhost:8200 |
| OpenSearch Dashboards | `kubectl port-forward svc/opensearch-dashboards 5601 -n logging` | http://localhost:5601 |

Vault s'ouvre avec le token `root`. Le compte Grafana est `admin`, son mot de passe se lit ainsi:

```bash
kubectl get secret prometheus-grafana -n monitoring -o jsonpath="{.data.admin-password}" | base64 -d
```

Vault en mode dev perd sa configuration au redémarrage: relancer `./scripts/install-vault.sh`.
