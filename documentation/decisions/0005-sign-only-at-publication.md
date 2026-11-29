# 0005. Sign only in the publication job and renew the index weekly

- Status: Accepted
- Date: 2026-11-04
- Source: Recorded (https://github.com/xila-project/registry/pull/9, https://github.com/xila-project/registry/issues/3, https://github.com/xila-project/registry/blob/main/README.md, https://github.com/xila-project/registry/blob/main/tools/sign.sh)
- Crates: all
- Review trigger: OpenBao becomes available, or root rotation publishes intermediate root.json versions

## Context

Registry metadata must be authenticated, and the signing key must never run on pull-request code. Devices also need to reject stale metadata, so the published index needs an expiry.

## Decision

Only the `build` job of the **Publish package registry** workflow signs. It runs on `main` and on a weekly schedule, names the `github-pages` environment (which admits `main` only), and reads the repository seed from the environment secret `XILA_REGISTRY_SIGNING_SEED_B64`. `tools/sign.sh` runs `xila-package registry sign`: it writes `_site/` with `root.json` and its signature, every key and entry with its `.sig`, and a signed `index.json` valid for 30 days, then verifies the result from `root.pub` exactly as a device does. The weekly run renews the index before it expires. Pull request validation never names the environment and uses no secret; it only rehearses signing with throwaway keys. The root key stays offline and only signs `root.json`; `root.pub` is what devices pin. The repository seed is temporary until an HSM (OpenBao) is available, then it moves with new keys. The signing formats and domains are owned by package_manager (record 0011 there); the trust anchor a device pins is recorded in the workspace repository.

## Impact on the design priorities

- RAM: no device impact beyond the index check.
- Flash memory: 64 bytes per signed file plus the index.
- CPU time: signing runs weekly on CI, not on devices.
- Security and stability: the online key never runs on unreviewed code; the environment admits `main` only; the expiring index forces freshness; rehearsal on every pull request catches format errors without secrets.
- Maintainability: one script, one environment, one weekly schedule.

## Alternatives that were rejected

- Signing in the pull request workflow with a secret: rejected; pull-request code must never reach the signing key.
- A long-lived index without expiry: rejected because a stolen repository key could then freeze devices on old metadata forever; the 30-day expiry bounds that.

## Consequences

The `github-pages` environment holds the only copy of the repository seed. Any change to the signing flow must keep the environment restricted to `main`.

## References

- `tools/sign.sh`, `.github/workflows/publish.yml`
- https://github.com/xila-project/registry/pull/9
- https://github.com/xila-project/package_manager/pull/49
