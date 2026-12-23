# 0013. Keep every root version in the registry

- Status: Accepted
- Date: 2026-12-22
- Source: Recorded (https://github.com/xila-project/applications/issues/580)
- Crates: all
- Review trigger: the root format changes, or the number of versions makes the download of a device too slow

## Context

A root key of the previous `root.json` signs the next one. The registry published only the current one. A device that knows only an older root key could not authenticate it, so a change of the root key needed new firmware on each device.

Package Manager defines the paths, the rules and the checks (its record 0029).

## Decision

- `roots/<version>.json` and `roots/<version>.json.sig` hold each retired version of the root in this repository, with the bytes that were published.
- The builder adds the current version to `roots/` when it signs the site. This repository does not hold that copy.
- Validation refuses a gap in the versions, a version that the one before it did not authorize, a change to a published version, and a new root when the approved one is not in `roots/`.
- The first version in this chain is version 3, the first root of format 3. No device can authenticate an older format with the current system, so the older roots stay only in the Git history.

## Impact on the design priorities

- RAM and flash memory: none for the published files. The installer holds one more version in memory at a time when it follows a change.
- CPU time: one signature verification on the device for each version that it follows.
- Security and stability: a device can stop trusting a root key without new firmware.
- Maintainability: the builder makes all the checks (record 0003). This repository has no new script.

## Alternatives that were rejected

- A copy of the current version in the repository: rejected. The same document in two places can differ.
- Only new firmware for a new root key: rejected. A removed key stays trusted on each device that does not get the firmware.

## Consequences

- The maintainer moves the current root to `roots/` in the pull request that adds a new one.
- A root version that is published stays published.
