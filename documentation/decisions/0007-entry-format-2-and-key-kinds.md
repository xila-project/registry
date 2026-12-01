# 0007. Move to registry entry format 2 and authorize key kinds at validation

- Status: Accepted
- Date: 2026-11-24
- Source: Recorded (https://github.com/xila-project/registry/pull/14, https://github.com/xila-project/registry/issues/13, https://github.com/xila-project/registry/issues/3)
- Crates: all
- Review trigger: the next entry format bump, or the first native package

## Context

The format 1 entries carried `minimum_xila_abi` (application binary interface). Package_manager replaced that field with the Xila version. The entries also identified packages with the two-component `xila.<name>` form. Native executables run fully trusted on microcontrollers without a memory protection unit (core#334: native code without a memory protection unit is trusted, and untrusted applications stay WebAssembly). A developer key that can publish WebAssembly (Wasm) must not silently publish native executables.

## Decision

The registry moves to entry format 2. The format defines `xila_version`, reverse-DNS (domain name system) identifiers with signed namespace files, and the catalog metadata. Package_manager defines the format. The six format 1 entries are deleted. The applications are republished as format 2 (0.2.1). No supported reader can read format 1. Keeping them would publish dead metadata. Immutability applies from this migration on, without rename detection. A deleted entry is always reported under its own path. A developer key now lists the package `kinds` it may publish. The kinds are `wasm` and/or `native`. A target starting with `wasm32-` or `wasm64-` is Wasm. Anything else is native. Without `kinds` a key may publish Wasm only. A native grant is therefore always an explicit, reviewed maintainer change. The rule is enforced by `xila-package registry check`, `registry verify-signed` and the device-side `publisher_key`. Signing is rehearsed with throwaway keys on every validation. That includes pull requests. It runs without secrets.

## Impact on the design priorities

- RAM: no device impact beyond the new checks.
- Flash memory: no impact.
- CPU time: no measurable cost.
- Security and stability: native executables need an explicit grant. That closes the silent-trust gap. Rehearsed signing on every pull request catches errors without secrets.
- Maintainability: all format and rule changes stay in package_manager. This repository only bumps the pin and the entries.

## Alternatives that were rejected

- Keeping format 1 entries beside format 2: rejected. No supported reader accepts them. The website catalog had to carry a temporary compatibility path (removed in website#173).
- Letting any key publish any kind: rejected because native code is fully trusted on devices without a memory protection unit.

## Consequences

Breaking format migrations are allowed before Xila 1.0. They are recorded here. The official namespace decision (`dev.xila`) and the per-package key design are tracked in issue #3 and in the workspace repository.

## References

- `tools/check_immutable.sh`, `tools/rehearse_signing.sh`.
- https://github.com/xila-project/registry/pull/14.
- https://github.com/xila-project/package_manager/pull/82.
- [Runtime-loadable native executables, versioned ABI, SDK and optional dynamic linking](https://github.com/xila-project/core/issues/334).

## Superseded for registry entry format 4

See [registry issue #3](https://github.com/xila-project/registry/issues/3)
and [Package Manager issue #95](https://github.com/xila-project/package_manager/issues/95).
Package Manager format 4 pins a key per package and accepts a rotation
signed by that package's previous key. The approved format 2 entries and
developer keys move byte for byte to `history/format-2/`. They are outside
the active catalog because the format 4 builder rejects the old layout.
Release archives remain available at their existing URLs. The submission
workflow always sends native executables and first publications for review.
