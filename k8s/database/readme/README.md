## Migrations with golang-migrate

Migrations under `db/migrations` are the single source of truth, the schema and data definitons.

They are applied by K8s job in `k8s/database/migration-job.yaml`

### Use Kustomize to create ConfigMap and apply migrations

we use Kustomize here, because declarative K8s only allows inline content of all files.
We could use imperative approach with K8s like this:
```
kubectl create configmap my-config \
  --from-file=application.yaml
```

but then we would need to call it from somewhere and it is not ArgoCD friendly.
Besides, we are going to use Kustomize for different environments anyway

### Hashes in ConfigMap and Kustomize auto updates
Kustomize reads the file and generates a ConfigMap containing its contents.
We can then reference it in Deployment as volume.

```
volumes:
  - name: config
    configMap:
      name: labs-db-migrations
```

Kustomize also generates a content hash in the ConfigMap name and updates references when the file changes. This allows Kubernetes to roll out a new Deployment when configuration changes. So the name of ConfigMap is actually something like

```
labs-db-migrations-7m8b5h6d9f
```

We reference `labs-db-migrations`, not the generated name with the hash. Kustomize automatically updates the Deployment reference to the generated ConfigMap name when building the manifests  - when we run `kubectl apply -k`. 
So after that if we run `kubectl get deploy somedeploy -o yaml` - we will see the reference to the ConfigMap with the hash, while our manifest file in the repository will remain without any hashes. 

### When we integrate this into ArgoCD:

- ArgoCD monitors your Git repository.
- A configuration change triggers a new Kustomize build.
- Kustomize generates a new ConfigMap.
- The Deployment gets updated with the new ConfigMap reference.
- Kubernetes performs a rolling update.

### IMPORTANT: we are not going to change existing applied sql files
To make changes to the database, we are going to add new migrations, not modify existing ones.
So ArgoCD will detect not the changes in the existing files, but rather new migration files.
ArgoCD automatically detects kustomization.yaml and applies it. ConfigMap with new hash is then created and the references in other resources are updated

## Create ConfigMap with contents of migration files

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

