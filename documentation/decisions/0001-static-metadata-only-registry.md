# 0001. Publish the registry as static signed metadata only

- Status: Accepted
- Date: 2026-10-26
- Source: Recorded (https://github.com/xila-project/registry/pull/1, https://github.com/xila-project/registry/issues/3, https://github.com/xila-project/registry/blob/main/README.md, https://github.com/xila-project/registry/blob/main/documentation/architecture.md)
- Crates: all
- Review trigger: the registry needs a summary file or a search endpoint

## Context

Devices and developers need to find released packages and their archives. A running server with a database and a search endpoint costs hosting, attack surface and maintenance on a small project.

## Decision

The repository was renamed from `packages` to `registry` on 2026-11-02 (package_manager pull request #46, registry pull request #6). Earlier history uses the old name.

This repository is metadata only, like the `crates.io-index`. It holds one entry per released package version and the developer keys allowed to publish them. The `.xpk` archives stay in each project's own GitHub releases. The repository is served as static files at `registry.xila.dev`. A client fetches exactly the entry it needs. There is deliberately no search endpoint, no database and no running server. A search index can be added later without changing lookup.

The root holds `root.pub`, `root.json` and `root.json.sig`. Developer keys live at `keys/developers/<id>.json`. Entries live at `packages/<identifier, dots as />/<version>.json`. Publication adds `index.json` and a `.sig` next to every key and entry. Those files are not committed.

Entries pin each archive by SHA-256 and size. Any mirror or content delivery network (CDN) can therefore serve the archives without being trusted.

## Impact on the design priorities

- RAM: a device reads one entry, not a global catalog.
- Flash memory: no client code for a server protocol.
- CPU time: one static file fetch per lookup.
- Security and stability: the attack surface is a static file host. Authenticity comes from signatures (record 0005), not from the host.
- Maintainability: publication is a copy of validated files. There is no server to operate.

## Alternatives that were rejected

- A dynamic registry service with search: rejected. It needs a trusted host and server-side code for no functional gain at this scale.
- Storing the archives in this repository: rejected. Archives stay with their project releases. This repository stays small, reviewable and metadata-only.

## Consequences

Any static host works for a registry (GitHub repository, Pages, any HTTP server, an S3 bucket, or a directory on a device for offline use). The formats and trust rules are owned by `xila-project/package_manager` (record 0009 there).

## References

- `README.md`, `documentation/architecture.md`.
- https://github.com/xila-project/registry/issues/3.
- https://github.com/xila-project/package_manager/pull/46.
