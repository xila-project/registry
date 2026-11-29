# 0008. Accept submissions through an issue form with guarded automatic publication

- Status: Accepted
- Date: 2026-11-24
- Source: Recorded (https://github.com/xila-project/registry/issues/21, https://github.com/xila-project/registry/pull/23, https://github.com/xila-project/registry/pull/34, https://github.com/xila-project/registry/pull/35, https://github.com/xila-project/registry/issues/24, https://github.com/xila-project/registry/issues/25, https://github.com/xila-project/registry/issues/26)
- Crates: all
- Review trigger: issue spam appears, or the release-tag trigger is added

## Context

Publishing a version used to require installing `xila-package`, forking this repository, adding the entry and opening a pull request. That is too much work for a routine release, and a fork is not needed because the entry is generated from the archive.

## Decision

Anyone with a GitHub account publishes a released `.xpk` through the **Submit a package** issue form, without a fork and without local tools. `package-submission.yml` (on `issues`, label `package-submission`) parses the form and calls the reusable `submit-package.yml`. The `prepare` job (read-only, no secret) validates the inputs, downloads the archive (HTTPS only, host name only, no query, `.xpk` suffix, at most 5 redirects, 16 MiB, 120 seconds), checks the SHA-256, generates the entry with the pinned `xila-package`, adds the developer key file (Wasm only) and, for `io.github.<account>` namespaces, the namespace file, then runs the full validation. The `propose` job (write token) re-runs an offline `registry check` on the exact tree it proposes before it records the `required` status or merges, and accepts only the expected paths. A submission merges automatically only when the publisher's key file already exists, the namespace and kind grants cover the package, the version is new, validation passes, and the archive URL is a GitHub release asset of the repository named by the signed `metadata.source` of the package (this last condition stops front-running with a copied archive). Otherwise the pull request waits for a maintainer. An automatic submission supersedes an open review pull request for the same version. The `xila-package` binary is a static musl build whose committed SHA-256 is verified before every run. An issue edit starts a run only when the body changed. The `publish` job calls the publication workflow after an automatic merge, and the `report` job comments on the issue. No `${{ }}` expression with untrusted input appears inside a `run:` step; form values reach the scripts only through environment variables and inputs. No code from the archive is built or executed.

## Impact on the design priorities

- RAM: no device impact.
- Flash memory: no impact.
- CPU time: bounded by the download limits and the body-change rule.
- Security and stability: least privilege per job (the write job never downloads or parses the archive); the final tree is re-validated in the job that holds the write token; the binary digest check removes the poisoned-cache path; automatic merge requires a signed archive of the declared source repository; the signing secret stays in the publication job only.
- Maintainability: one reusable `submit-package.yml` core with the archive URL as input, ready for a later release-tag trigger.

## Alternatives that were rejected

- A personal access token or GitHub App token so submission pull requests start the normal workflows: rejected; it puts a long-lived write secret in a workflow that handles untrusted input.
- A `workflow_dispatch` form: rejected; only people with write access can start it.
- Rebuilding the entry in the write job from the archive: rejected; the write job must not read the archive.

## Consequences

Known publishers publish without a maintainer; new publishers, new namespaces and native grants always wait for review. Spam limits beyond the body-change rule stay parked until there is evidence of abuse (issue #26).

## References

- `.github/ISSUE_TEMPLATE/submit-package.yml`, `.github/workflows/package-submission.yml`, `.github/workflows/submit-package.yml`
- `tools/submit.sh`, `tools/propose_submission.sh`
- https://github.com/xila-project/registry/issues/21
