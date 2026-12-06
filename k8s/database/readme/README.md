## Migrations with golang-migrate

Migrations under `db/migrations` are the single source of truth, the schema and data definitons.

They are applied by K8s job in `k8s/database/migration-job.yaml`

### Use Kustomize to create ConfigMap and apply migrations

```
kubectl apply -k db/migrations
```

this creates ConfigMap with the content of the files under `k8s/database/migration-job.yaml`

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
- Reads migration SQL from the labs-db-migrations ConfigMap.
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
kubectl apply -k k8s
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

