BuildKit is the modern build engine used by Docker to build container images. It is the backend that executes your Dockerfile instructions, manages build dependencies, caching, parallel execution and image output.

It is part of Docker's build infrastructure and is used by docker buildx.

```
- uses: docker/setup-buildx-action@v3
```

**Buildx**	is Docker CLI plugin/interface for using BuildKit

The traditional Docker builder executed Dockerfile instructions relatively straightforwardly.


BuildKit improves this in several ways:
- More efficient caching.
- Parallel execution of independent build steps.
- Better handling of build contexts.
- Multi-platform builds.
- Build secrets without embedding them into image layers.
- Cache export/import between CI runs.

When we run locally

```
docker build -t backend .
```

Modern Docker installations normally use BuildKit by default.

You can also explicitly use Buildx:

```
docker buildx build -t backend .
```

BuildKit stores its cache locally. Subsequent builds can reuse it.

### BuildKit caching

```
FROM golang:1.27 AS builder

WORKDIR /app

COPY go.mod go.sum ./
RUN go mod download

COPY . .
RUN go build -o server ./cmd/server

FROM debian:stable-slim
COPY --from=builder /app/server /server

CMD ["/server"]
```

Now you change one Go source file.


**Previous build**

Download Go dependencies - Cached
Copy source code  - Cached
Compile application - Executed
Create runtime image - Executed


**Next build after changing one Go file**

Download Go dependencies - Reused
Copy source code - Executed
Compile application - Executed
Create runtime image - Executed

BuildKit calculates cache keys based on the inputs to each build operation. If the inputs haven't changed, it can reuse the previous result.



### BuildKit cache in GitHub Actions

GitHub-hosted runners are generally ephemeral. You cannot assume that the Docker build cache survives between workflow executions. You can explicitly persist it using GitHub Actions cache:

```
- name: Build and push
  uses: docker/build-push-action@v6
  with:
    context: .
    push: true
    tags: ghcr.io/example/backend:${{ github.sha }}
    cache-from: type=gha
    cache-to: type=gha,mode=max
```

Here:
- cache-from retrieves previously stored build cache.
- cache-to exports the newly generated cache.
- mode=max includes intermediate build stages, not just the final image.


The cache is stored outside the ephemeral runner, in GitHub Actions cache storage.

### Caching through a container registry

Best suited for Shared CI builders

```
cache-from: type=registry,ref=ghcr.io/example/backend:buildcache
cache-to: type=registry,ref=ghcr.io/example/backend:buildcache,mode=max
```

It means:
- BuildKit cache is stored in GHCR.
- New ephemeral runners can retrieve it.
- Different workflows can reuse it, subject to access permissions.
- You don't need a persistent build server.

The cache image is not your deployable application image. It's build metadata and intermediate layers.

#### When is registry cache advantageous?

#### You build outside GitHub Actions

- GitHub Actions building images.
- A local Linux workstation building images.
- A Hetzner VM building images.
- Perhaps another CI system.
With registry cache, all these builders can use the same cache, provided they have registry access.
GitHub Actions cache is designed primarily around GitHub Actions workflows and their cache scopes/access rules.

##### You have multiple workflows

```
ci.yaml
release.yaml
feature-integration.yaml
```

All three build the same backend image. With registry cache, you can explicitly point them at the same cache reference.

With gha, cache sharing is subject to GitHub's cache scope and access rules. For example, PR workflows have restrictions when accessing caches created by other branches.

#### You want cache lifecycle independent of GitHub Actions

Registry cache remains in your registry until you manage or delete it. GitHub Actions caches have retention and eviction policies.

### Scopes

Using separate scopes for each image:

```
# Backend
scope=backend

# Frontend
scope=frontend

# Database
scope=database
```

This avoids different images overwriting each other's cache entries.

One caveat: a single cache scope can be overwritten by concurrent builds. For more complex workflows, consider branch-specific cache scopes and a fallback cache strategy.