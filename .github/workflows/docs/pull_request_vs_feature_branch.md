### GitHub provides two important commit references for a pull_request event:

**github.event.pull_request.head.sha**

Actual latest commit on the feature branch

**github.sha**

Temporary merge commit created by GitHub, combining the PR head with the target branch


This configuration deliberately selects the **feature branch commit** for PRs.

```
git_ref: ${{ (github.event_name == 'pull_request' && github.event.pull_request.head.sha) || github.sha }}
```

It means the PR pipeline is validating the feature branch independently, not necessarily validating the resulting merge.

The distinction matters:
- Feature branch tests pass.
- main tests pass.
- But the combined result can still fail because of conflicting assumptions, incompatible API changes, dependency changes, etc.
That is exactly what merge validation is intended to catch.


### When a PR is opened, GitHub creates a temporary merge branch:

```
refs/pull/42/merge
```

Conceptually, it looks like this:

```
main:       A --- B --- C
                  \
feature:           D --- E

PR merge:    A --- B --- C
                          \
                           D --- E --- M
```

M is the **synthetic merge commit**. When the feature branch receives another commit, or the target branch changes, GitHub updates this merge result. By default, actions/checkout checks out this merge ref. Consequently, your tests run against the combined result, not just the feature branch. However, our pipeline explicitly overrides this behavior by passing:

```
git_ref: ${{ github.event.pull_request.head.sha }}
```

We should be using

```
git_ref: ${{ github.sha }}
```

For a pull_request event, github.sha is the synthetic merge commit. For a push event, it is the pushed commit. For a tag-triggered release, it resolves to the commit associated with the tag.