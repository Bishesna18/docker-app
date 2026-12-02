# docker-app

A small Flask + MySQL message board. Users post messages; the app stores them in MySQL
and lists them on the home page. It exposes Prometheus metrics on `/metrics`.

This repo holds the **application code and its CI/CD pipeline**. Deployment config lives in
[gitops-repo](https://github.com/Bishesna18/gitops-repo) and the infrastructure/Helm charts in
[infra-repo](https://github.com/Bishesna18/infra-repo).

---

## Contents

```
app.py                       Flask app (routes /, /submit, /metrics)
templates/index.html         UI
requirements.txt             Python dependencies
Dockerfile                   python:3.9-slim image, listens on port 7000
.github/workflows/ci-cd.yml  build → push image → update gitops-repo
app/                         Helm chart (legacy copy; the deployed chart is infra-repo/helm/app)
k8s/                         plain Kubernetes manifests used for early local testing
```

## Endpoints

| Path | Method | Description |
|---|---|---|
| `/` | GET | Lists all messages (reads MySQL; also used as the readiness probe) |
| `/submit` | POST | Saves `new_message` from the form |
| `/metrics` | GET | Prometheus metrics (`flask_http_request_total`, `flask_http_request_duration_seconds`, `app_info`) |

## Configuration

Set through environment variables (in Kubernetes they come from the Helm chart):

| Variable | Meaning |
|---|---|
| `MYSQL_HOST` | MySQL host (`mysql` in the cluster) |
| `MYSQL_USER` | MySQL user |
| `MYSQL_PASSWORD` | MySQL password |
| `MYSQL_DB` | Database name |

## Run locally with Docker

```bash
docker network create msg-net
docker run -d --name mysql --network msg-net \
  -e MYSQL_ROOT_PASSWORD=admin -e MYSQL_DATABASE=mydb mysql:8
docker build -t message-app:local .
docker run -d --name message-app --network msg-net -p 7000:7000 \
  -e MYSQL_HOST=mysql -e MYSQL_USER=root -e MYSQL_PASSWORD=admin -e MYSQL_DB=mydb \
  message-app:local
```
Open http://localhost:7000 and http://localhost:7000/metrics.
Clean up: `docker rm -f message-app mysql && docker network rm msg-net`.

---

## CI/CD

The workflow `.github/workflows/ci-cd.yml` runs on every push to `develop` or `main`
(or manually from **Actions → CI/CD → Run workflow**).

| Branch | GitHub Environment | Updates | Namespace |
|---|---|---|---|
| `develop` | `staging` | `gitops-repo/envs/staging/values.yaml` | `message-app-staging` |
| `main` | `production` | `gitops-repo/envs/prod/values.yaml` | `message-app-prod` |

### Steps
1. Build the image and push `bishesna/message-app:<short-sha>` to Docker Hub.
2. Check out `gitops-repo` and set `app.image.tag` in the environment's values file (`yq`).
3. Commit `ci: deploy bishesna/message-app:<sha> to <env>` and push.
4. Argo CD notices the commit (≤ 3 min) and rolls out the new image.

### Secrets and variables
Both GitHub Environments use **the same names**; only the values differ.

| Name | Type | staging | production |
|---|---|---|---|
| `DOCKERHUB_USERNAME` | secret | Docker Hub user | same |
| `DOCKERHUB_TOKEN` | secret | Docker Hub token (Read & Write) | same |
| `GITOPS_TOKEN` | secret | GitHub fine-grained token, `gitops-repo` only, Contents: Read and write | same |
| `VALUES_FILE` | variable | `envs/staging/values.yaml` | `envs/prod/values.yaml` |

### Releasing
1. Commit to `develop` and push → staging is updated.
2. Open a pull request `develop` → `main` and merge → production is updated.

To make production wait for approval, add **Required reviewers** under
**Settings → Environments → production**.

---

## Troubleshooting

| Symptom | Fix |
|---|---|
| `Username and password required` at Docker login | Environment secrets missing or misnamed |
| 403 when pushing to gitops-repo | `GITOPS_TOKEN` expired or lacks Contents: write |
| New image built but pods not updated | Check the app in Argo CD; force a refresh with `kubectl -n argocd annotate application message-app-staging argocd.argoproj.io/refresh=hard --overwrite` |
| No app metrics in Grafana | `monitoring.metrics.enabled: true` missing in the gitops values file |

Full platform documentation: see the README in [infra-repo](https://github.com/Bishesna18/infra-repo).
