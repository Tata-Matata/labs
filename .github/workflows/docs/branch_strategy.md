# Feature branch without an open PR - Automatic 

- Trigger: push to feature branch.
- Test the actual feature branch commit.
- Run unit tests, linting, static analysis, security scans.
- Build images but only publish if want to test on demand on a cluster

# Feature branch with an open PR - Automatic 
- Trigger: pull_request.
- Test github.sha (the synthetic merge commit).
- Run the same validation suite.
- Report status to the PR.
- Always publish PR-specific images, might need for testing on cluster.


# Push to main - Automatic 

- Trigger: push to main.
- Test the actual main commit.
- Build and publish immutable images.
- Deploy to staging - automatic - we want to roll out a separate cluster for staging tests before rolling out into production



# Cluster rollout on demand for testing feature branch with or without PR - Manual 

When a feature is sufficiently mature.

- Trigger: workflow_dispatch.
- Select a feature branch.
- Build/publish images for its selected commit.
- Provision your dedicated Hetzner worker.
- Deploy the feature into an isolated namespace.
- Run integration/E2E tests.


# Release tag

- Publish versioned images.
- Preferably promote the already-tested image digests rather than rebuilding.
- Deploy to production