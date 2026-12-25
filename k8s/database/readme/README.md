## Migrations with golang-migrate

Migrations under `db/migrations` are the single source of truth, the schema and data definitons.

They are applied by K8s job in `k8s/database/migration-job.yaml`

### Package migrations in an image

CI builds `ghcr.io/tata-matata/labs-migrations` from `db/Dockerfile`.
The image uses `golang-migrate` as its base and copies `db/migrations` into
`/migrations`. The migration Job runs the `up` command against the CNPG
connection URI.

CI publishes immutable tags with the source branch and commit:

```
feature/add-categories -> feature-add-categories-a81f3d2
main                    -> main-b92e4e1
```

For example:

```
ghcr.io/tata-matata/labs-backend:feature-add-categories-a81f3d2
ghcr.io/tata-matata/labs-frontend:feature-add-categories-a81f3d2
ghcr.io/tata-matata/labs-migrations:feature-add-categories-a81f3d2
```

Branch names are normalized to Docker tags by replacing characters other than
letters, digits, `.`, `_`, and `-` with `-`. Release builds continue to use the
release tag, such as `v1.2.3`, and also publish a `sha-<short commit>` tag.

We prefer this approach to storing migration files in a ConfigMap, because its size is limited and eventually, with a growing number of migration files it may not fit any more. 

Every deployment uses an immutable, versioned image containing the exact SQL files
validated and built by CI.

The release workflow publishes the migration image with the same release tag as
the backend and frontend images. When preparing a release, update the migration,
backend, and frontend image tags together in the Kubernetes manifests.

Build the local migration image and apply the SQL with:

```
cd local-db
docker compose run --rm --build migrate
```

### IMPORTANT: we are not going to change existing applied sql files
To make changes to the database, we are going to add new migrations, not modify existing ones.
Argo CD will detect changes to manifest files. CI now has the responsibility of building and publishing the migration image with a new tag in GHCR. 


## Create CNPG Cluster first time

```
kubectl apply -f k8s/database/postgres.yaml

kubectl wait cluster/labs-postgres \
  --namespace labs \
  --for=condition=Ready \
  --timeout=300s
```

## Run migrations job

```
kubectl apply -f k8s/database/migration-job.yaml
```

Check

```
kubectl get jobs -n labs labs-db-migrate
kubectl logs -n labs job/labs-db-migrate
```

### The Job:

- Uses the generated labs-postgres-app Secret.
- Runs migrations already packaged in the `labs-migrations` image.
- Is defined as an Argo CD PostSync hook.
- Retries three times.
- Retains successful Jobs for 24 hours.
- Removes the previous hook Job before rerunning.


## Install CNPG

```
helm repo add cnpg https://cloudnative-pg.github.io/charts
helm repo update

helm upgrade --install cnpg \
  cnpg/cloudnative-pg \
  --namespace cnpg-system \
  --create-namespace \
  --wait
```


This deploys:

- The CNPG controller
- Webhook services
- CNPG Custom Resource Definitions
- Cluster-wide RBAC resources

Verify it:

```
kubectl get pods -n cnpg-system
kubectl get crd | grep postgresql.cnpg.io
```

The CNPG pod and webhook must be running before creating a PostgreSQL cluster.

## Set up CNPG in the cluster

```
kubectl apply -f k8s/database/postgres.yaml
```

#### Wait for CNPG:


```
kubectl get clusters.postgresql.cnpg.io -n labs
kubectl get pods -n labs
kubectl get pvc -n labs
kubectl get secret labs-postgres-app -n labs
kubectl get service -n labs | grep labs-postgres
```

We should see Services:

```
labs-postgres-rw
labs-postgres-r
labs-postgres-ro
```

#### Inspect the CNPG-generated credentials:

```
kubectl get secret labs-postgres-app -n labs
kubectl get secret labs-postgres-app -n labs \
  -o jsonpath='{.data.uri}' | base64 -d
echo
```


#### Delete old resources

```
kubectl delete deployment labs-postgres -n labs
kubectl delete service labs-postgres -n labs
kubectl delete pvc labs-postgres-data -n labs
kubectl delete pv labs-postgres-pv
kubectl delete configmap labs-postgres-init -n labs
kubectl delete secret labs-app-secrets -n labs
```


## Common checks

### Check the operator logs

```
kubectl logs -n cnpg-system \
  deployment/cnpg-controller-manager \
  --tail=100
```

### Cluster status

```
kubectl get cluster labs-postgres -n labs -o yaml
kubectl describe cluster labs-postgres -n labs
```

### Extract the generated backend DSN

```
kubectl get secret labs-postgres-app -n labs \
  -o jsonpath='{.data.uri}' | base64 -d
echo
```

This URI is the value that k8s/backend.yaml uses for DB_URL.

## CNPG upgrade and removal

```
helm upgrade cnpg cnpg/cloudnative-pg \
  --namespace cnpg-system \
  --wait
```

```
helm list -n cnpg-system
```

Removal:

```
helm uninstall cnpg --namespace cnpg-system
```

