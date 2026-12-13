<h1>
<picture>
  <source media="(prefers-color-scheme: dark)" srcset=".github/brand/header-dark.svg">
  <img src=".github/brand/header-light.svg" alt="Xila Registry. Signed package metadata." width="1280">
</picture>
</h1>

[Documentation](https://www.xila.dev/docs/) ·
[Try Xila](https://platforms.xila.dev/) ·
[Community](https://matrix.to/#/#xila:anneraud.fr)

This repository holds the signed metadata for Xila packages. Each project
publishes its own `.xpk` archives. Devices fetch entries and the signed index
from [registry.xila.dev](https://registry.xila.dev/). See the
[registry architecture](documentation/architecture.md).

## Layout

- `root.pub`, `root.json` and `root.json.sig` identify the trusted keys.
- `packages/<identifier with dots as slashes>/<version>.json` holds each
  format 4 registry entry. The entry pins the archive digest, size and
  package public key. It copies metadata from the signed manifest.
- `rotations/<identifier with dots as slashes>/<generation>.json` and its
  detached signature record an approved package key rotation.
- `claims/dev.xila.json` describes the official namespace. Validation
  checks [the ownership proof](https://www.xila.dev/.well-known/xila-namespace.txt)
  at the canonical website host.
- `history/format-2/` holds the previous entries and developer keys.
  These files stay in Git for reference. The format 4 site serves active
  entries, rotations, the signed root and a signed format 2 index.

## Publishing a version

1. Build and publish a signed format 3 archive in the package's release.
   Also publish it on an HTTPS host that sends CORS headers, so that web
   pages can download it. The `publish-pages` option of the
   [Package Manager packaging workflow](https://github.com/xila-project/package_manager/blob/main/documentation/reusable-wasm-package-workflow.md)
   commits it to the GitHub Pages site of the repository. The official
   packages use `https://xila-project.github.io/applications/packages/<identifier>/<version>/<file>`
   ([package_manager#141](https://github.com/xila-project/package_manager/issues/141)).
2. Open the [Submit a package form](https://github.com/xila-project/registry/issues/new?template=submit-package.yml).
   Give the HTTPS archive URL and the base64 encoding of its raw 32-byte
   Ed25519 public key. You can also give the archive SHA-256 or the URL of
   its `.sha256` file.
3. Read the result on the issue. If validation refuses the submission,
   edit the description to correct it and start another run.

A maintainer reviews the first publication of every package. The submission
workflow checks the `dev.xila` domain proof or matches an
`io.github.<account>` namespace to the submitting GitHub account. Submit
other namespace claims and key rotations in a maintainer pull request.
For official packages, confirm that the submitted key matches the
Applications release public key pin for that identifier.

A later Wasm version can merge automatically if it uses the current package
key and the archive comes from a GitHub release or the GitHub Pages site of
the source repository named in the signed manifest. Native executables and releases from other
sources require review.

To generate an entry for manual submission, use the public key and archive
from the release:

```sh
xila-package registry entry clock.xpk clock.pub https://example.com/clock.xpk packages/dev/xila/clock/0.3.0.json
xila-package registry check-owner packages/dev/xila/clock/0.3.0.json claims/dev.xila.json
```

The first entry uses key generation 1. For rotations, follow the
[Package Manager instructions](https://github.com/xila-project/package_manager/blob/main/documentation/registry-trust.md).
Published entries and rotations are immutable. Publish a new version for
any package change.

## Validate and publish

`tools/xila-package.sh` downloads the pinned Linux builder release. It
checks the executable against the SHA-256 digest committed in the script
before use. It also checks a cached executable before use. To update the
pin, download the release from Package Manager, verify its archive against
the published checksum, then commit the release version and the SHA-256 of
the extracted executable.

`tools/validate.sh` checks the namespace proof, downloads the active
archives, and runs the builder's archive and rotation checks. On pull
requests it also compares entries and rotations with the approved revision
and checks that the archived format 2 metadata remains intact. Validation
rehearses signing with test keys and builds an unsigned preview. For local
validation, set `XILA_PACKAGE` to an existing builder executable.

The publication job runs on approved main and weekly to renew the index.
It uses the repository key from the `github-pages` environment to sign the
entries and write a 30-day index. It verifies the signed site from the public
root key before deployment. The publication script requires at least one
entry for each of the ten official packages before signing.
The builder also writes `catalog.json`, an unsigned summary of the entries
for the package list of the website. Devices never read it.

## Format 4 cutover

Publish the v0.5.0 builder and pin the executable digest. After Applications
publishes all ten signed format 3 archives, generate their
`packages/dev/xila/<name>/<version>.json` entries. Review the namespace
proof and the release public keys. Approve the ten entries together before
the first format 4 publication. Keep the old format 2 archives in their
existing releases for devices that still use them.

## Root key

The root key is kept offline and only signs `root.json`:

```sh
xila-package registry root root.seed root-2026 repository.pub repository-2026 <version> root.json
```

Each new `root.json` needs a higher version and a root key of the previous one. Commit `root.json` and `root.json.sig`; `root.pub` is what devices pin.

## Licensing

Refer to [LICENSE](LICENSE). Package authors are responsible for stating appropriate licenses for their own published applications.

<!-- xila:footer:start -->

---

Part of **[Xila](https://www.xila.dev/)** ·
[Repositories](https://github.com/xila-project) ·
[Community](https://matrix.to/#/#xila:anneraud.fr)

Special thanks to [Martin Legand](https://www.behance.net/martinlegand) for generously designing the Xila logo.

<!-- xila:footer:end -->
