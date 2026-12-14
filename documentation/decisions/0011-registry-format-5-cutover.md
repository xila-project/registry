# 0011. Move to registry entry format 5 and hybrid trust in one cutover

- Status: Accepted
- Date: 2026-12-14
- Source: Recorded (https://github.com/xila-project/package_manager/issues/123, https://github.com/xila-project/registry/issues/48)
- Crates: all
- Review trigger: production keys replace the interim root and repository keys, or the next entry format change

## Context

Package Manager 0.6.0 adds a suite identifier to each key and signature (record 0022 of that repository). Its builder writes entry format 5, root format 2 and index format 3. It does not read entry format 4 or root format 1. The newest releases of the official packages use hybrid package keys, so the format 4 registry cannot hold them. Firmware from the current Platforms `main` reads only the new formats.

## Decision

The registry moves to format 5 in one change.

- Builder 0.6.0 replaces builder 0.5.1.
- The root key and the repository key use the suite `ed25519+slh-dsa-sha2-128s`. The package policy of `root.json` is `hybrid-required`. These two keys are interim keys until Xila 1.0.
- The catalog holds the newest hybrid release of each of the twelve official packages. Older releases are not added.
- Each package key starts at generation 1. No rotation record connects a format 4 key to a hybrid key. A maintainer reviews each new key: it equals the pin in `packaging/public-keys.json` of Applications, and the `dev.xila` domain proof applies.
- The format 4 entries move to `history/format-4/` without a change of bytes. `tools/check_immutable.sh` compares them with the approved tree. `tools/validate.sh` gives the builder no previous tree for this one change.
- The publication job requires an entry for each of the twelve packages. The list includes `serpent` and `tile-merge`.

This is the migration exception of record 0004. It applies only when the base revision has no `history/format-4/`.

## Impact on the design priorities

- RAM: a hybrid check needs more stack on the device. The measured main stack peak of an installation increases from 27,596 to 45,212 bytes on the WT32-SC01 (package_manager#123).
- Flash memory: the device needs the `slh-dsa-sha2-128s` verifier. A hybrid signature has 7,921 bytes.
- CPU time: a hybrid check takes about 119 ms longer for each signature on the WT32-SC01.
- Security and stability: both signatures must be correct. A classical package key cannot enter the registry.
- Maintainability: the registry has one active format.

## Alternatives that were rejected

- Keeping format 4 entries beside format 5 entries: rejected. The builder accepts one format.
- A rotation record from each format 4 key to its hybrid key: rejected. The chain needs a generation 1 entry with the previous key in format 5, and the `hybrid-required` policy refuses that key.

## Consequences

Firmware that reads format 4 cannot read the new registry. It needs a firmware update with the new root pin. Clients of the entry files, for example the package page of the website, must accept format 5 and suite-tagged keys.
