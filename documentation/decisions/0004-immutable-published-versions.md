# 0004. Keep published versions immutable

- Status: Accepted
- Date: 2026-11-02
- Source: Recorded (https://github.com/xila-project/registry/pull/7, https://github.com/xila-project/registry/blob/main/tools/check_immutable.sh, https://github.com/xila-project/registry/blob/main/README.md)
- Crates: all
- Review trigger: Xila 1.0 is released and all migration exceptions are gone

## Context

An entry pins an archive by URL, SHA-256 and size. If a pull request can change a published entry, an attacker or a mistake can repoint a published version at a different archive. The old URL can then serve malicious bytes. The archives themselves are immutable release assets. The entry that names them must be immutable too.

## Decision

A pull request may add entries but never modify or delete a published one. `tools/check_immutable.sh` refuses every change to an existing entry on a pull request. Release a new version instead. Breaking format migrations before Xila 1.0 are the only exception. Each exception is removed immediately after it is used (pull requests #14, #20 and #22). The move of the official archive URLs to GitHub Pages (package_manager#141) used the same kind of exception in pull request #46: a script changed only the URL of the ten listed entries, and the SHA-256 and size stayed. The next pull request removed it. Format 2 entries are always immutable.

## Impact on the design priorities

- RAM: no impact.
- Flash memory: no impact.
- CPU time: one diff check per pull request.
- Security and stability: a published version always resolves to the same archive digest. A device that installed 0.2.1 can prove it later.
- Maintainability: the rule is one script with tests. Exceptions are explicit and temporary.

## Alternatives that were rejected

- Allowing in-place fixes with review: rejected because a single bad merge repoints a published version and devices cannot detect it after the fact.
- A separate append-only log with tombstones: rejected as extra machinery. New versions already provide the correction path.

## Consequences

Corrections are new versions or, before 1.0, one-time migrations with an exception that is removed in the next pull request.

## References

- `tools/check_immutable.sh`, `tools/test.sh`.
- https://github.com/xila-project/registry/pull/7.
