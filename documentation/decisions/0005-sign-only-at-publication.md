# 0005. Sign only in the publication job and renew the index weekly

- Status: Accepted
- Date: 2026-11-04
- Source: Recorded (https://github.com/xila-project/registry/pull/9, https://github.com/xila-project/registry/issues/3, https://github.com/xila-project/registry/blob/main/README.md, https://github.com/xila-project/registry/blob/main/tools/sign.sh)
- Crates: all
- Review trigger: OpenBao becomes available, or root rotation publishes intermediate root.json versions

## Context

Registry metadata must be authenticated. The signing key must never run on pull-request code. Devices also need to reject stale metadata. The published index therefore needs an expiry.

## Decision

Only the `build` job of the **Publish package registry** workflow signs. It runs on `main` and on a weekly schedule. It names the `github-pages` environment. That environment admits `main` only. It reads the repository seed from the environment secret `XILA_REGISTRY_SIGNING_SEED_B64`. `tools/sign.sh` runs `xila-package registry sign`. It writes `_site/` with `root.json` and its signature, every key and entry with its `.sig`, and a signed `index.json` valid for 30 days. It then verifies the result from `root.pub` exactly as a device does. The weekly run renews the index before it expires. Pull request validation never names the environment and uses no secret. It only rehearses signing with throwaway keys. The root key stays offline. It only signs `root.json`. `root.pub` is what devices pin. The repository seed is temporary until a hardware security module (HSM, OpenBao) is available. Then it moves with new keys. The signing formats and domains are owned by package_manager (record 0011 there). The trust anchor a device pins is recorded in the workspace repository.

## Impact on the design priorities

- RAM: no device impact beyond the index check.
- Flash memory: 64 bytes per signed file plus the index.
- CPU time: signing runs weekly on continuous integration (CI), not on devices.
- Security and stability: the online key never runs on unreviewed code. The environment admits `main` only. The expiring index forces freshness. Rehearsal on every pull request catches format errors without secrets.
- Maintainability: one script, one environment, one weekly schedule.

## Alternatives that were rejected

- Signing in the pull request workflow with a secret: rejected. Pull-request code must never reach the signing key.
- A long-lived index without expiry: rejected. A stolen repository key could then freeze devices on old metadata forever. The 30-day expiry bounds that.

## Consequences

The `github-pages` environment holds the only copy of the repository seed. Any change to the signing flow must keep the environment restricted to `main`.

The format 4 catalog replaces the format 2 catalog as a whole. After validation,
`tools/sign.sh` requires one entry per official `dev.xila` package before it
accesses the repository seed. This also applies to scheduled runs. A partial
catalog leaves the published site in place, even if its entries merge separately.

## References

- `tools/sign.sh`, `.github/workflows/publish.yml`.
- https://github.com/xila-project/registry/pull/9.
- https://github.com/xila-project/package_manager/pull/49.
