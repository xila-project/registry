# 0006. Deploy GitHub Pages from a separate job

- Status: Accepted
- Date: 2026-11-24
- Source: Recorded (https://github.com/xila-project/registry/issues/16, https://github.com/xila-project/registry/pull/17)
- Crates: all
- Review trigger: actions/deploy-pages gains a retry or lists artifacts synchronously

## Context

Since 2026-11-23 the **Publish package registry** workflow failed at `Publish | Deploy Pages` with `Found 0 artifact(s)`, and `registry.xila.dev` kept serving the index of 2026-11-16. Measurements with a probe workflow showed that `actions/deploy-pages` lists the run's artifacts once, about 0.4 seconds after the upload step ends, and the artifact service lists a new artifact after a delay of 84 ms to 5049 ms. In a separate downstream job the artifact was listed at the first poll in all 16 trials (105 to 389 ms).

## Decision

The deployment runs in its own `deploy` job that `needs` the `build` job, the pattern of the GitHub Pages documentation. Only the `deploy` job gets `pages: write` and `id-token: write`; the `build` job keeps `contents: read` and the `github-pages` environment, because that environment holds the signing secret. `actions/configure-pages` is removed (no step reads its outputs), and `upload-pages-artifact` and `deploy-pages` move to v5.

## Impact on the design priorities

- RAM: no impact.
- Flash memory: no impact.
- CPU time: no impact.
- Security and stability: the job start adds the delay the artifact service needs, so the deployment no longer fails intermittently; the write permissions stay on one job only.
- Maintainability: the documented GitHub pattern instead of a retry loop.

## Alternatives that were rejected

- Rerunning the failed workflow: rejected because the failure depends on a timing delay and can happen again.
- Updating the actions only: rejected; v4.0.5 and v5.0.1 have the same lookup code, so the version is not the cause.
- A retry around `actions/deploy-pages`: not needed after the measurements; it stays available if a future run fails.

## Consequences

The `deploy` job has no retry; if the artifact service is ever slower than the job start, a rerun of the workflow fixes it. The weekly schedule still renews the index.

## References

- https://github.com/xila-project/registry/issues/16
- https://github.com/xila-project/registry/pull/17
