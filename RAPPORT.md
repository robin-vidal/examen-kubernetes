# Rapport: déploiement de l'application todolist sur Kubernetes

Application fullstack (React, FastAPI, PostgreSQL) déployée sur Minikube, avec monitoring, secrets dynamiques, HTTPS et centralisation des logs.

## 1. Architecture

```mermaid
flowchart LR
  U[Navigateur] -->|HTTPS app.localhost| I[Ingress nginx]
  CM[cert-manager] -->|Secret TLS| I
  subgraph todolist
    F[Frontend]
    B[Backend]
  end
  subgraph db
    P[(PostgreSQL + PVC)]
  end
  I -->|/| F
  I -->|/api| B
  F -->|/health, /ready, /version| B
  B --> P
  PR[Prometheus] -->|/metrics| B
  G[Grafana] --> PR
  V[Vault] -->|comptes temporaires| P
  FB[Fluent Bit] -->|logs todolist| O[OpenSearch]
  OD[OpenSearch Dashboards] --> O
```

| Namespace | Contenu |
|---|---|
| `todolist` | Frontend, backend, Ingress, certificat, ServiceMonitor, PrometheusRule |
| `db` | PostgreSQL et son volume |
| `monitoring` | Prometheus, Alertmanager, Grafana |
| `vault` | Vault en mode dev |
| `cert-manager` | cert-manager |
| `ingress-nginx` | Ingress Controller |
| `logging` | OpenSearch, OpenSearch Dashboards, Fluent Bit |

Procédure d'installation: voir [DEPLOY.md](DEPLOY.md).

## 2. Décisions techniques

| Domaine | Choix | Raison |
|---|---|---|
| Organisation | YAML bruts pour l'app, Helm pour les outils | App petite et lisible, outils trop volumineux à écrire à la main |
| Organisation | Versions des charts fixées | Déploiement reproductible |
| Application | Secrets créés depuis un `.env` hors git | Un Secret YAML n'est qu'en base64, donc lisible |
| Application | Token non monté dans le frontend | Il n'appelle pas l'API Kubernetes |
| Application | `imagePullPolicy: IfNotPresent` | Avec `latest`, Kubernetes chercherait l'image sur un registry |
| PostgreSQL | Stratégie `Recreate` | Jamais deux instances sur le même volume |
| PostgreSQL | `PGDATA` dans un sous-dossier | L'initialisation échoue si la racine du volume n'est pas vide |
| Monitoring | Label `release: prometheus` | Label sélectionné par défaut par Prometheus |
| Monitoring | Dashboard par ConfigMap | Conservé au redémarrage de Grafana |
| Vault | Ajout de `ALTER DEFAULT PRIVILEGES ... REVOKE` | Sans cette ligne, PostgreSQL refuse de supprimer les comptes expirés |
| Vault | Backend sur un compte statique | Le rôle `ro` ne peut pas écrire |
| Vault | `sslmode=disable` vers PostgreSQL | Base sans TLS, trafic interne. À activer en production |
| Logs | Format Uvicorn modifié par ConfigMap | Le parser attend une date, absente par défaut. Code inchangé |
| Logs | Parser `cri` dans Fluent Bit | containerd ajoute un préfixe à chaque ligne |
| Logs | Heap OpenSearch à 512 Mo (min et max) | OpenSearch ne démarre pas si les valeurs diffèrent |

## 3. CRD utilisés

| CRD | Fourni par | Rôle dans le projet |
|---|---|---|
| `Issuer` | cert-manager | Définit l'autorité qui signe, ici auto-signée |
| `Certificate` | cert-manager | Demande le certificat de `app.localhost` et génère le Secret `app-localhost-tls`, renouvelé automatiquement |
| `ServiceMonitor` | Prometheus Operator | Indique à Prometheus de lire `/metrics` sur le Service backend toutes les 15 s |
| `PrometheusRule` | Prometheus Operator | Déclare les 5 alertes du backend |

Le chart kube-prometheus-stack utilise aussi les CRD `Prometheus` et `Alertmanager` pour déployer ses propres instances.

## 4. Choix de la base de données

PostgreSQL plutôt que CockroachDB:

- l'application utilise déjà `psycopg2` et un schéma PostgreSQL
- l'image officielle est légère et simple à configurer
- Vault le prend en charge nativement
- CockroachDB apporte surtout la réplication entre noeuds, sans intérêt sur un cluster à un seul noeud

## 5. Limites

### Liées à Minikube

- Un seul noeud: pas de haute disponibilité. L'index OpenSearch reste en état `yellow`, sa réplique ne pouvant pas être placée.
- Le volume est stocké sur le noeud: supprimer le cluster supprime les données.
- L'accès à l'Ingress demande `minikube tunnel`.
- La mémoire limite la taille d'OpenSearch et de Prometheus.

### Liées aux choix de l'examen

- À remplacer en production: certificat auto-signé, Vault en mode dev (tout est perdu au redémarrage), OpenSearch sans authentification.
- L'alerte `HighErrorRate` du sujet affiche un pourcentage 100 fois trop grand: l'expression multiplie déjà par 100, puis `humanizePercentage` recommence. Le seuil de déclenchement reste correct, la règle a été gardée telle quelle.

## 6. Validation

### Application

![Application](captures/01-app-https.png)

Frontend, backend et base fonctionnent ensemble.

![Pod de test](captures/02-app-pod-de-test.png)

Le ServiceAccount a bien le droit de créer un pod.

`/ready` a aussi été testé sans base: il répond 503, puis 200 une fois PostgreSQL démarré. Les données sont conservées après suppression du pod PostgreSQL.

### Monitoring

![ServiceMonitor](captures/03-prometheus-servicemonitor.png)

La cible est découverte et `UP`, avec les labels `pod_name` et `namespace`.

![Alertes](captures/04-prometheus-alertes.png)

Les 5 règles sont chargées. `HighErrorRate` est en attente à cause d'erreurs 500 provoquées pour le test. `BackendDown` a été vérifiée en arrêtant le backend: elle passe à l'état `firing`.

![Métriques](captures/05-prometheus-metriques.png)

Requêtes par route, méthode et code de retour.

![Grafana](captures/06-grafana-dashboard.png)

Les 6 panneaux du dashboard affichent des données.

### Vault

![Moteurs](captures/08-vault-secrets-engines.png)

Le Database Secrets Engine est activé.

![Rôle](captures/09-vault-role-ro.png)

Le rôle `ro`, sa durée de vie et ses requêtes SQL.

![Identifiants](captures/10-vault-credentials-dynamiques.png)

Identifiants générés à la demande, valables 1 h.

![psql](captures/11-psql-lecture-seule.png)

Avec ces identifiants, la lecture fonctionne, `INSERT` et `DELETE` sont refusés.

### HTTPS

![HTTPS](captures/12-app-https-url.jpg)

Application ouverte sur `https://app.localhost`. La mention "Not Secure" vient du certificat auto-signé.

### Logs

![OpenSearch](captures/07-opensearch-logs.png)

Logs du backend et du frontend, avec méthode, chemin et code de retour extraits, filtrés sur le namespace `todolist`.
