# 0009. Rename the publisher xila-project to xila in a one-time migration

- Status: Accepted
- Date: 2026-11-24
- Source: Recorded (https://github.com/xila-project/registry/issues/19, https://github.com/xila-project/registry/pull/20, https://github.com/xila-project/registry/pull/22)
- Crates: all
- Review trigger: another publisher rename is needed

## Context

The package catalog showed "Publisher: xila-project" for every application. The maintainer decided to rename the publisher identifier to `xila`. The GitHub organization `xila-project` does not change. Only the identifier inside the registry changes.

## Decision

Rename `keys/developers/xila-project.json` to `keys/developers/xila.json` with `"id": "xila"`. The Ed25519 public key is unchanged. Every existing archive still verifies against it. The `publisher` field of the 15 published entries changes from `xila-project` to `xila` and nothing else. The archive URL, SHA-256 and size stay. `tools/check_immutable.sh` accepts exactly this change. It accepts it only in pull request #20. The exception is one function marked with issue #19. The entry must exist on `main` before the migration. It must be format 2. It must have `publisher: xila-project` before. It must be equal as JSON after setting `publisher` to `xila`. The follow-up pull request #22 removes the exception immediately after. The immutability check is strict again before any other pull request can change `main`. No archive, release or application change is needed. The package manifest inside the `.xpk` has no publisher field. The repository key re-signs the key file and entries at the next publication.

## Impact on the design priorities

- RAM: no impact.
- Flash memory: no impact.
- CPU time: no impact.
- Security and stability: the exception is a one-time hole in the immutability rule. It is removed in the next pull request. The same public key means no trust change.
- Maintainability: one publisher name in the catalog instead of two.

## Alternatives that were rejected

- Adding `xila` as a second key file with the same public key and keeping the old entries: rejected. The catalog would show two publishers until old versions are removed. Immutability prevents removing them.
- Releasing new application versions under `xila`: rejected as more work for the same visible result. Old entries would still show the old name.

## Consequences

Devices fetch `keys/developers/xila.json` after the publication and verify the same public key. Older firmware is unaffected. The seeded images hold only the repository URL and root key. They need no change.

## References

- `keys/developers/xila.json`.
- https://github.com/xila-project/registry/issues/19.
- https://github.com/xila-project/registry/pull/20.
