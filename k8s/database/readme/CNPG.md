
# CNPG 

```
CNPG Operator
     |
     v
CNPG Cluster resource
     |
     +-- PostgreSQL primary pod
     +-- PostgreSQL replica pod(s)
     +-- PVC(s) managed by CNPG
     +-- Primary, read, and replica Services
     +-- Generated credentials and connection secrets
     +-- Failover and health monitoring
```

## CNPG Components


###  CNPG operator

- Watches CNPG custom resources
- Creates and reconciles PostgreSQL pods
- Handles switching and failover
- Manages generated certificates and credentials
- Creates PostgreSQL Services and PVCs

### The Cluster custom resource

- Describes the desired PostgreSQL cluster
- Defines the PostgreSQL version, instances, storage, database, and backup settings
- Is the source of truth for cluster behavior

This manifest can be considered the PostgreSQL equivalent of a Kubernetes Deployment:

```
apiVersion: postgresql.cnpg.io/v1
kind: Cluster
metadata:
  name: labs-postgres
spec:
  instances: 1
```

Unlike a normal Deployment, CNPG understands PostgreSQL-specific behavior.

#### Postgres pods

`instances: 1` — one PostgreSQL pod, but CNPG will still monitor and manage it
`instances: 3` — one primary and two replicas, providing automatic failover

CNPG will create a pod approximately named:

labs-postgres-1
labs-postgres-2
labs-postgres-3

**CNPG creates one PVC per PostgreSQL instance**

## Install CNPG operator

The operator is cluster-wide infrastructure and should only be installed once.

```
helm repo add cnpg https://cloudnative-pg.github.io/charts
helm repo update

helm upgrade --install cnpg \
  cnpg/cloudnative-pg \
  --namespace cnpg-system \
  --create-namespace
```

### Operator, Cluster and PostGres pods  in different namespaces

**Operator**: one installation in *cnpg-system*
**Cluster**: one Cluster resource in the *labs* namespace
**PostgreSQL** pods: created by the operator in *labs*


## Storage classes

CNPG expects storage classes that dynamically provision volumes.

A typical cluster manifest becomes:

```
spec:
  storage:
    size: 10Gi
    storageClass: hcloud-volumes
```

If your cluster has a default storage class, the storageClass field can be omitted.


## Credentials

CNPG can bootstrap a database and application user.

Create a Secret:

```
apiVersion: v1
kind: Secret
metadata:
  name: labs-postgres-user
  namespace: labs
type: kubernetes.io/basic-auth
stringData:
  username: labs
  password: replace-me
```

Reference it from the cluster (**initdb runs once when the PostgreSQL cluster is first created**)

```
spec:
  bootstrap:
    initdb:
      database: labs
      owner: labs
      secret:
        name: labs-postgres-user
```

### Auto-generated password instead of Secret

Since we do not need an externally generated password, we can omit creating Secret with pwd.

```
bootstrap:
  initdb:
    database: labs
    owner: labs
```

CNPG conventionally creates application Secret


### CNPG generated application Secret (for example, for backend service to refer to when connecting to DB service)

CNPG also creates an application Secret, normally named: `labs-postgres-app`

It commonly contains: 

```
host
port
dbname
username
password
uri
jdbc-uri
```

The backend can use the generated uri key instead of storing its own database URL.

## How to initialize DB

The SQL can be included in the cluster bootstrap:
Schema migrations should therefore be handled separately, for example by a migration tool or Kubernetes Job, as the project grows.

```
spec:
  bootstrap:
    initdb:
      database: labs
      owner: labs
      secret:
        name: labs-postgres-user
      postInitApplicationSQL:
        - |
          CREATE TABLE IF NOT EXISTS labs (
            id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            description TEXT NOT NULL,
            instructions TEXT NOT NULL
          );
        - |
          INSERT INTO labs (
            id,
            title,
            description,
            instructions
          ) VALUES (
            'k8s-basics',
            'Kubernetes Basics',
            'Pods, Deployments, Services',
            'Create a Pod named nginx running the nginx image.'
          )
          ON CONFLICT (id) DO NOTHING;
```

## CNPG creates database Services

For a cluster named labs-postgres, CNPG creates Services such as:

```
labs-postgres-rw   -  points to the primary for reads and writes
labs-postgres-r    -  includes all cluster instances
labs-postgres-ro   -   points only to replicas
```

The backend should normally use:  labs-postgres-rw

The backend should not connect directly to a pod such as labs-postgres-1.

```
postgresql://labs:password@labs-postgres-rw:5432/labs
```

## Operations CNPG provides

- Kubernetes health checks
- Primary and replica monitoring
- Automated primary failoff
- Automated replica recreation
- Rolling PostgreSQL upgrades
- TLS certificate management
- Application credentials
- Status conditions and cluster events
- Physical and logical backup integrations
- Scheduled backups
- Point-in-time recovery, if configured with an object store

Basic backups are not automatic unless explicitly configured. CNPG manages PostgreSQL, but a backup destination must also be configured.

## Hetzner Storage

