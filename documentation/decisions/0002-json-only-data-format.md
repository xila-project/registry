# 0002. Use JSON as the only data format

- Status: Accepted
- Date: 2026-11-02
- Source: Recorded (https://github.com/xila-project/registry/pull/5)
- Crates: all
- Review trigger: a non-JSON document kind is proposed

## Context

The first developer key file was TOML (`keys/developers/xila-project.toml`). Package manifests, shortcuts, registry entries and schemas are all JSON. A second data format in the registry would need a second parser and a later migration.

## Decision

JSON is the only data format in this repository. The developer key file is `keys/developers/<id>.json` with the same fields and values as the TOML version. The formats are defined by the JSON Schemas of `xila-project/package_manager`.

## Impact on the design priorities

- RAM: no device impact. Parsing happens on the host or with the bounded `no_std` decoder.
- Flash memory: one format to parse.
- CPU time: no impact.
- Security and stability: one canonical encoding (owned by `xila-package-manifest`) means signatures cover exactly one byte string.
- Maintainability: no format migration later. The TOML preview is removed in the same change.

## Alternatives that were rejected

- Keeping TOML for key files: rejected because every other registry document is JSON and Xila uses one data format.

## Consequences

All future registry documents (entries, keys, namespaces, index, root) are JSON with a schema in package_manager.

## References

- `keys/developers/xila.json`.
- https://github.com/xila-project/registry/pull/5.
