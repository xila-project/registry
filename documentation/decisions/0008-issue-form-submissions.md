# 0008. Accept submissions through an issue form with guarded automatic publication

- Status: Accepted
- Date: 2026-11-24
- Source: Recorded (https://github.com/xila-project/registry/issues/21, https://github.com/xila-project/registry/pull/23, https://github.com/xila-project/registry/pull/34, https://github.com/xila-project/registry/pull/35, https://github.com/xila-project/registry/issues/24, https://github.com/xila-project/registry/issues/25, https://github.com/xila-project/registry/issues/26)
- Crates: all
- Review trigger: issue spam appears, or the release-tag trigger is added

## Context

Publishing a version used to require installing `xila-package`, forking this repository, adding the entry and opening a pull request. That is too much work for a routine release. A fork is not needed because the entry is generated from the archive.

## Decision

Anyone with a GitHub account publishes a released `.xpk` through the **Submit a package** issue form. No fork is needed. No local tools are needed. `package-submission.yml` (on `issues`, label `package-submission`) parses the form and calls the reusable `submit-package.yml`. The `prepare` job (read-only, no secret) validates the inputs. It downloads the archive (HTTPS only, host name only, no query, `.xpk` suffix, at most 5 redirects, 16 MiB, 120 seconds). It checks the SHA-256. It generates the entry with the pinned `xila-package`. It adds the developer key file (WebAssembly only). For `io.github.<account>` namespaces it also adds the namespace file. It then runs the full validation. The `propose` job (write token) re-runs an offline `registry check` on the exact tree it proposes. It does so before it records the `required` status or merges. It accepts only the expected paths. A submission merges automatically only when all these conditions hold. The publisher's key file already exists. The namespace and kind grants cover the package. The version is new. Validation passes. The archive URL is a GitHub release asset of the repository named by the signed `metadata.source` of the package. That last condition stops front-running with a copied archive. Otherwise the pull request waits for a maintainer. An automatic submission supersedes an open review pull request for the same version. The `xila-package` binary is a static musl build. Its committed SHA-256 is verified before every run. An issue edit starts a run only when the body changed. The `publish` job calls the publication workflow after an automatic merge. The `report` job comments on the issue. No `${{ }}` expression with untrusted input appears inside a `run:` step. Form values reach the scripts only through environment variables and inputs. No code from the archive is built or executed.

## Impact on the design priorities

- RAM: no device impact.
- Flash memory: no impact.
- CPU time: bounded by the download limits and the body-change rule.
- Security and stability: least privilege per job. The write job never downloads or parses the archive. The final tree is re-validated in the job that holds the write token. The binary digest check removes the poisoned-cache path. Automatic merge requires a signed archive of the declared source repository. The signing secret stays in the publication job only.
- Maintainability: one reusable `submit-package.yml` core with the archive URL as input, ready for a later release-tag trigger.

## Alternatives that were rejected

- A personal access token or GitHub App token so submission pull requests start the normal workflows: rejected. It puts a long-lived write secret in a workflow that handles untrusted input.
- A `workflow_dispatch` form: rejected. Only people with write access can start it.
- Rebuilding the entry in the write job from the archive: rejected. The write job must not read the archive.

## Consequences

Known publishers publish without a maintainer. New publishers, new namespaces and native grants always wait for review. Spam limits beyond the body-change rule stay parked until there is evidence of abuse (issue #26).

## References

- `.github/ISSUE_TEMPLATE/submit-package.yml`, `.github/workflows/package-submission.yml`, `.github/workflows/submit-package.yml`.
- `tools/submit.sh`, `tools/propose_submission.sh`.
- https://github.com/xila-project/registry/issues/21.
