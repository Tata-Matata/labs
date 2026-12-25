Merge queues are a GitHub feature designed to solve a problem that appears when several pull requests are waiting to be merged into the same branch.

## The problem merge queues solve

Imagine your main branch currently looks like this:

```
main: A --- B --- C
```

Two developers create PRs:

```
PR #1: feature-A
PR #2: feature-B
```

Both PRs are tested independently against the current main:

```
PR #1: A --- B --- C --- feature-A
PR #2: A --- B --- C --- feature-B
```

Both pass all checks.

Now imagine PR #1 gets merged first.

```
main: A --- B --- C --- feature-A
```

What happens when PR #2 is merged?

Its original test was against C, but the actual merge will now be against feature-A.

The resulting code is effectively:

```
main: A --- B --- C --- feature-A --- feature-B
```

There is no guarantee that PR #2 will still work after PR #1 is included.

For example:
- PR #1 changes a database schema.
- PR #2 changes code that uses that schema.
- Both work independently against the old schema.
- Their combination breaks.
This is the problem merge queues address.


## How a merge queue solves this

Instead of merging PR #1 immediately, GitHub puts it into a queue.

When PR #2 is also ready, GitHub can create a temporary merge group containing both PRs:

```
main: A --- B --- C
                  \
                   feature-A
                       \
                        feature-B
```

GitHub creates a new temporary commit representing the combined result.

It then runs CI against that result.

There are three possible outcomes:
- Both pass: GitHub merges them in the queue.
- Combination fails: GitHub identifies the problematic PR and adjusts the queue.
- Main changes while waiting: GitHub can rebuild the merge group and run checks again.


#### creating a PR does not put it into a merge queue

A merge queue is used only when someone explicitly asks GitHub to merge a PR that is ready.
A merge queue can contain just one PR.
When does GitHub actually create the queue? Only when someone requests merging a PR into a branch that has merge queues enabled.

#### what happens when we click Merge when ready
GitHub then:
1. Adds your PR to the merge queue.
2. Creates a temporary merge group containing main and your feature branch.
3. Sends the merge_group event with activity type checks_requested.
4. Waits for your CI to report the required checks.
5. Merges the PR if those checks pass.
So even with one PR, GitHub creates a merge group and requests checks.

These are existing CI tests, executed against a different commit.

For example, your image pipeline might run:
- Go unit tests.
- Angular tests and build.
- Docker image builds.
- Trivy scans.
- Integration tests, if included in your required CI.
- 
Which checks actually run depends on your workflow configuration. 
Which checks block merging depends on your branch protection configuration.


## Enable in GitHub Actions

```
on:
  pull_request:
    branches:
      - main

 merge_group:
    types: [checks_requested]
    branches: [main]
```

We need also to configure **status checks** for main branch in repo settings and activate **Require merge queue**
This is currently only possible for 

- Public repositories owned by an organization.
- Private repositories owned by organizations with GitHub Enterprise Cloud.

Status check will protect the branch also on PRs. But if we activate **Require merge queue** but do not configure  merge_group: in the workflow - the pipeline will time out because the workflow will not run for merge-group events.

If you have a merge queue enabled and your required checks are configured correctly, GitHub will wait for those checks. Since your workflow hasn't reported them:
- The required checks remain pending.
- The merge queue cannot merge the PR.
- Eventually, the queue may time out or fail according to its configuration.
So GitHub won't simply merge because it didn't receive a failure. Missing required checks are not equivalent to successful checks.