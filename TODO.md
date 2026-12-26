# TODO

## CNPG Backup for Postgres

Basic backups are not automatic unless explicitly configured. CNPG manages PostgreSQL, but a backup destination must also be configured.

## Migration to https will break on sameOrigin check in origin.go if there is tls termination on the load balancer

#### Background
nginx sets `X-Forwarded-Proto $scheme`. Behind a TLS-terminating ingress or load balancer, $scheme is http, so the backend sees `http` while the browser's Origin is `https://...`. The mismatch comes from nginx overwriting the header, not from the check.

#### Possible solutions

##### Explicit allowlist (most common for production)

Set `ALLOWED_ORIGINS=https://labs.example.com` per environment, and don't derive trust from request headers at all.
This is robust against any proxy chain. The code already supports it, because the exact-match fallback runs when sameOrigin fails.


##### Trust forwarded headers from your own proxies

Each hop passes the original `X-Forwarded-Proto` and `Host` through instead of overwriting them. The backend then derives the public origin from them. This is only safe if the backend is reachable solely through those proxies.
The ingress already sets `X-Forwarded-Proto: https` and preserves `Host`. The inner nginx should keep the incoming value and only fall back to $scheme when there is none:

```
map $http_x_forwarded_proto $fwd_proto {
    default $http_x_forwarded_proto;
    ""      $scheme;
}
# in the location block:
proxy_set_header X-Forwarded-Proto $fwd_proto;
```


Ports work out. A browser at https://labs.example.com sends Host: labs.example.com and Origin: https://labs.example.com. Both normalize to port 443, so the check matches.

#### use both?

 Keep the same-origin check with the nginx map fix, so dev and simple setups work with no config, and set ALLOWED_ORIGINS explicitly in production. The allowlist stays valid even if someone later changes the proxy chain.



## Dedicated page per lab (introduces client-side routing)

**Context:** Clicking a lab currently shows the instructions and terminal on the same page (`HomeComponent`), so no routing is needed. The unused `app.routes.ts` / `app.config.ts` scaffolding was removed for this reason.

**Planned change:** clicking a lab opens a dedicated page showing only that lab, e.g. `/labs/:id`. This is the use case for client-side routing:

- Re-add `provideRouter(routes)` in `main.ts` and a `<router-outlet>` in `AppComponent`.
- Routes: `''` for the lab list (`HomeComponent`), `'labs/:id'` for a new lab page with instructions and terminal. Load the lab with `LabService.getLab(id)`.
- nginx already falls back to `index.html` (`try_files ... /index.html`), so deep links and refreshes work. The dev server handles this by default.
- Update `app.component.spec.ts` for the router.

## CI: npm cache strategy inside Docker builds

**Status:** not yet implemented

**Context:** Currently `frontend/Dockerfile` and `backend/Dockerfile` run
`npm ci` / `go mod download` without an explicit build cache mount, so every
Docker build re-downloads dependencies from scratch. This is fine while
builds are fast, but will become a CI bottleneck as dependencies grow.

**Planned fix (when needed):**

Add a BuildKit cache mount to the Dockerfile so package manager caches
persist across builds on the same runner:

```dockerfile
# syntax=docker/dockerfile:1
FROM node:20-alpine AS build
WORKDIR /app
COPY package*.json ./
RUN --mount=type=cache,target=/root/.npm \
    npm ci
COPY . .
RUN npm run build
```

However, GitHub Actions runners are ephemeral — a fresh VM per run — so a
plain `--mount=type=cache` only helps within a single job, not across
separate workflow runs. To persist cache **across runs on different
runners**, the CI workflow already uses `docker/build-push-action` with the
GitHub Actions cache backend:

```yaml
cache-from: type=gha,scope=backend
cache-to: type=gha,mode=max,scope=backend
```

This uploads/downloads BuildKit cache layers via GitHub's cache storage
service between runs, independent of which physical runner executes the
job.

**Remaining work:** add the `--mount=type=cache` lines to both Dockerfiles
(with the `# syntax=docker/dockerfile:1` directive at the top) so the
`type=gha` cache actually has npm/go module cache contents to persist,
rather than just Docker layer cache.

## Hetzner native K8s LoadBalancer via Hetzner CCM (K8s service of type LoadBalancer instead of manually configuring LB and attaching to NodePort service) 

1. Create a Hetzner API token

2. Create the Kubernetes Secret

For the official Hetzner CCM, the basic secret is:

apiVersion: v1
kind: Secret
metadata:
  name: hcloud
  namespace: kube-system
stringData:
  token: YOUR_HETZNER_API_TOKEN

3. Install the CCM (check compatible version)

kubectl apply -f \
https://raw.githubusercontent.com/hetznercloud/hcloud-cloud-controller-manager/v0.0.18/deploy/hcloud-cloud-controller-manager.yaml

Then check:

kubectl -n kube-system get pods

We should see a CCM pod running.

Also:

kubectl -n kube-system logs \
  -l app=hcloud-cloud-controller-manager
4. kubelets need --cloud-provider=external

Because you're using kubeadm rather than a managed Kubernetes service, you need to tell kubelet that an external cloud provider will initialize the node.

On each node:

sudo mkdir -p /etc/systemd/system/kubelet.service.d

Create: /etc/systemd/system/kubelet.service.d/20-external-cloud.conf

[Service]
Environment="KUBELET_EXTRA_ARGS=--cloud-provider=external"

Then:

sudo systemctl daemon-reload
sudo systemctl restart kubelet

Be careful with already existing nodes, check Hetzner docs

5. The Service becomes LoadBalancer

```
apiVersion: v1
kind: Service
metadata:
  name: labs-frontend
  annotations:
    load-balancer.hetzner.cloud/location: fsn1
spec:
  type: LoadBalancer

  selector:
    app: labs-frontend

  ports:
    - name: http
      port: 80
      targetPort: 80

```
Kubernetes will allocate a NodePort automatically, for example:

80:30105/TCP


And now:

```
kubectl get svc labs-frontend
```

should eventually look like:

```
NAME            TYPE           CLUSTER-IP       EXTERNAL-IP      PORT(S)
labs-frontend   LoadBalancer   10.104.119.111   1.2.3.4          80:30105/TCP
```

EXTERNAL-IP is now populated by the CCM. The CCM creates/configures the Hetzner LB and writes its address into the Service status.

## CI: Scheduled CVE expiration scanner with email notifications

**Status:** not yet implemented

**Context:** The `trivyignore.yaml` file in `.github/workflows/trivy/` contains ignored CVEs with RFC3339 `expired_at` dates. Over time, these expiration dates pass but the ignore entries may not be cleaned up or re-evaluated. This creates "zombie" ignores that allow stale CVE acceptances to linger unreviewed.

**Goal:** Create a scheduled GitHub Actions workflow that:

1. **Runs on schedule** (e.g., weekly via cron)
2. **Parses trivyignore.yaml** and checks each entry's `expired_at` timestamp
3. **Identifies expired entries** (where `expired_at < now()`)
4. **Sends email notification** listing all expired CVEs with:
   - CVE ID and expiration date
   - Package and statement (justification)
   - Link to the trivyignore.yaml file
   - Instructions to either:
     - Remove the entry if the issue is resolved
     - Extend expiration if the CVE is still acceptable
     - Escalate if the package should be upgraded
5. **Optional:** Create a GitHub issue as a fallback/archive if email fails

**Implementation approach:**

Create `.github/workflows/trivy-expiration-check.yaml` that:
- Uses `deno` to run a new script `trivy-expiration-check.ts` (similar to trivy-gate.ts)
- Reuses schema and parsing from existing trivy scripts
- Uses GitHub Actions secrets for email configuration (SMTP or GitHub Actions email)
- Outputs a summary to the workflow run and optionally creates an issue

## Certificate rotation

Need to build in continuous monitoring 

kubeadm certs check-expiration


## TLS Termination on LoadBalancer

as alternative to TLS termination at ingress controller

s. expose.md


## Add to Ansible configuration CNPG installation with Helm?

```
helm repo add cnpg https://cloudnative-pg.github.io/charts
helm repo update
helm search repo cnpg/cloudnative-pg --versions
```

Install the operator:

```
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

Validate:

```
kubectl get pods -n cnpg-system
kubectl get crd | grep postgresql.cnpg.io
```