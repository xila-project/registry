# 0014. Withdraw a version in a maintainer pull request

- Status: Proposed
- Date: 2026-12-25
- Source: Recorded (https://github.com/xila-project/package_manager/issues/169)
- Crates: all
- Review trigger: other publishers withdraw versions often, or the registry gets a form for this request

## Context

Published versions are immutable (record 0004). Package Manager defines a signed state that withdraws a version (its record 0035). The registry needs a source for this state and a rule for the person who can change it.

## Decision

- `withdrawals/<path>` withdraws the entry `packages/<path>`. `xila-package registry withdraw` writes the file, and `registry reinstate` removes it.
- Only a maintainer pull request changes this directory. The submission workflow adds one entry and nothing else, and a test covers this rule.
- The maintainer checks the owner of the namespace. A signature of the package key is not sufficient, because a withdrawal is most necessary when this key is stolen.
- The rehearsal of the signature refuses an index that does not have each withdrawal. A builder that does not know the directory ignores it without an error.

## Impact on the design priorities

- RAM and flash memory: see record 0035 of Package Manager.
- Security and stability: a pull request leaves a public history of each withdrawal and of its reason.
- Maintainability: one directory, and no new job or secret.

## Alternatives that were rejected

- An issue form with an automatic merge. The workflow cannot check the owner of each namespace.
- A withdrawal that the package key signs. A thief could withdraw the corrected version.

## Consequences

The pinned builder must know withdrawals before the first one: 0.11.0 is the first release that does. An installer without [applications#722](https://github.com/xila-project/applications/pull/722) refuses the complete index of a registry with a withdrawn version. A maintainer thus does the first withdrawal only when all devices in use have a firmware with this change.
