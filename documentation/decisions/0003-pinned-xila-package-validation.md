# 0003. Validate with the pinned xila-package and keep no validator of our own

- Status: Accepted
- Date: 2026-11-02
- Source: Recorded (https://github.com/xila-project/registry/pull/7, https://github.com/xila-project/registry/pull/10, https://github.com/xila-project/registry/blob/main/documentation/architecture.md, https://github.com/xila-project/registry/blob/main/tools/xila-package.sh)
- Crates: all
- Review trigger: the pinned package_manager revision changes the format

## Context

Pull requests add entries and key files. The repository must check them before merge. The checks cover placement, canonical form, namespace authorization and the archives they point to. Writing that validator here would duplicate the format authority in package_manager.

## Decision

`tools/validate.sh` installs the `xila-package` binary at the package_manager revision pinned in `tools/xila-package.sh`. The binary is cached in continuous integration (CI) and digest-checked in the submission workflows. The script runs `xila-package registry check --archives`. That command downloads every entry's archive. It checks its size, SHA-256, developer signature and copied fields. This repository keeps no validator of its own. The scripts only orchestrate the pinned binary. Validation runs on pull requests and on `main`. It runs with read-only permissions and no secrets. The signing of every file is also rehearsed with throwaway keys on every validation. It runs without secrets (pull request #14). Downloads are limited to HTTPS, at most 5 redirects, 16 MiB and 120 seconds. Neither workflow builds or executes application code. `xila-package` only parses and verifies archives.

## Impact on the design priorities

- RAM: validation runs on CI hosts, not on devices.
- Flash memory: no device impact.
- CPU time: one download and one verification per entry, bounded by the download limits.
- Security and stability: a single format authority in package_manager removes drift. The pinned revision makes CI reproducible. A replaced release asset is detected because the entry pins its digest.
- Maintainability: format changes land in package_manager and this repository only bumps the pin.

## Alternatives that were rejected

- The dependency-free Python validator of the bootstrap pull request #1: replaced in pull request #7. It duplicated the format and had no signatures.
- Validating only the JSON structure without downloading archives: rejected because an entry that pins a wrong or replaced archive must fail.

## Consequences

Bumping `PACKAGE_MANAGER_REVISION` is the only change needed here when the format changes. The binary digest check (pull request #34) also protects the CI cache that the publication job restores.

## References

- `tools/validate.sh`, `tools/xila-package.sh`.
- https://github.com/xila-project/registry/pull/7.
- https://github.com/xila-project/package_manager/pull/47.

## Update for registry entry format 4

The digest pin applies to the Linux executable from the Package Manager
builder release. Validation verifies the installed or cached executable
before use. Package Manager v0.5.0 validates format 4 entries and package
key rotations against the approved registry state.
