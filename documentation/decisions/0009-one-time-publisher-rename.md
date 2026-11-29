# 0009. Rename the publisher xila-project to xila in a one-time migration

- Status: Accepted
- Date: 2026-11-24
- Source: Recorded (https://github.com/xila-project/registry/issues/19, https://github.com/xila-project/registry/pull/20, https://github.com/xila-project/registry/pull/22)
- Crates: all
- Review trigger: another publisher rename is needed

## Context

The package catalog showed "Publisher: xila-project" for every application. The maintainer decided to rename the publisher identifier to `xila`. The GitHub organization `xila-project` does not change; only the identifier inside the registry changes.

## Decision

Rename `keys/developers/xila-project.json` to `keys/developers/xila.json` with `"id": "xila"`; the Ed25519 public key is unchanged, so every existing archive still verifies against it. The `publisher` field of the 15 published entries changes from `xila-project` to `xila` and nothing else; the archive URL, SHA-256 and size stay. `tools/check_immutable.sh` accepts exactly this change, only in pull request #20, in one function marked with issue #19: the entry must exist on `main` before the migration, be format 2, have `publisher: xila-project` before, and be equal as JSON after setting `publisher` to `xila`. The follow-up pull request #22 removes the exception immediately after, so the immutability check is strict again before any other pull request can change `main`. No archive, release or application change is needed, because the package manifest inside the `.xpk` has no publisher field and the repository key re-signs the key file and entries at the next publication.

## Impact on the design priorities

- RAM: no impact.
- Flash memory: no impact.
- CPU time: no impact.
- Security and stability: the exception is a one-time hole in the immutability rule, so it is removed in the next pull request; the same public key means no trust change.
- Maintainability: one publisher name in the catalog instead of two.

## Alternatives that were rejected

- Adding `xila` as a second key file with the same public key and keeping the old entries: rejected because the catalog would show two publishers until old versions are removed, and immutability prevents removing them.
- Releasing new application versions under `xila`: rejected as more work for the same visible result, and old entries would still show the old name.

## Consequences

Devices fetch `keys/developers/xila.json` after the publication and verify the same public key; older firmware is unaffected. The seeded images hold only the repository URL and root key, so they need no change.

## References

- `keys/developers/xila.json`
- https://github.com/xila-project/registry/issues/19
- https://github.com/xila-project/registry/pull/20
