# 0007. Move to registry entry format 2 and authorize key kinds at validation

- Status: Accepted
- Date: 2026-11-24
- Source: Recorded (https://github.com/xila-project/registry/pull/14, https://github.com/xila-project/registry/issues/13, https://github.com/xila-project/registry/issues/3)
- Crates: all
- Review trigger: the next entry format bump, or the first native package

## Context

The format 1 entries carried `minimum_xila_abi`, which package_manager replaced with the Xila version, and identified packages with the two-component `xila.<name>` form. Native executables run fully trusted on microcontrollers without a memory protection unit, so a developer key that can publish Wasm must not silently publish native executables.

## Decision

The registry moves to entry format 2: `xila_version`, reverse-DNS identifiers with signed namespace files and the catalog metadata, as defined by package_manager. The six format 1 entries are deleted and the applications republished as format 2 (0.2.1); no supported reader can read format 1, so keeping them would publish dead metadata. Immutability applies from this migration on, without rename detection, so a deleted entry is always reported under its own path. A developer key now lists the package `kinds` it may publish (`wasm` and/or `native`; a target starting with `wasm32-` or `wasm64-` is Wasm, anything else is native). Without `kinds` a key may publish Wasm only, so a native grant is always an explicit, reviewed maintainer change. The rule is enforced by `xila-package registry check`, `registry verify-signed` and the device-side `publisher_key`. Signing is rehearsed with throwaway keys on every validation, including pull requests, without secrets.

## Impact on the design priorities

- RAM: no device impact beyond the new checks.
- Flash memory: no impact.
- CPU time: no measurable cost.
- Security and stability: native executables need an explicit grant, which closes the silent-trust gap; rehearsed signing on every pull request catches errors without secrets.
- Maintainability: all format and rule changes stay in package_manager; this repository only bumps the pin and the entries.

## Alternatives that were rejected

- Keeping format 1 entries beside format 2: rejected because no supported reader accepts them and the website catalog had to carry a temporary compatibility path (removed in website#173).
- Letting any key publish any kind: rejected because native code is fully trusted on devices without a memory protection unit.

## Consequences

Breaking format migrations are allowed before Xila 1.0 and are recorded here. The official namespace decision (`dev.xila`) and the per-package key design are tracked in issue #3 and in the workspace repository.

## References

- `tools/check_immutable.sh`, `tools/rehearse_signing.sh`
- https://github.com/xila-project/registry/pull/14
- https://github.com/xila-project/package_manager/pull/82
