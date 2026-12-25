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
- `roots/<version>.json` and its signature keep each retired version of
  `root.json`. The published site also has the current version there.
- `packages/<identifier with dots as slashes>/<version>.json` holds each
  format 5 registry entry. The entry pins the archive digest, size and
  package public key. It copies metadata from the signed manifest.
- `rotations/<identifier with dots as slashes>/<generation>.json` and its
  detached signature record an approved package key rotation.
- `withdrawals/<identifier with dots as slashes>/<version>.json` holds the
  reason of a withdrawn version. The site does not serve it: the signed index
  holds the reason (record 0014).
- `presentation/<identifier with dots as slashes>/<version>.json` holds the
  optional presentation document of a version: the README URL at the
  released commit, its size and SHA-256, and the desk icon. Catalogs, such
  as the website, show it. Devices never read it (record 0012).
- `stopped/<identifier>` stops the automatic merges of one package. See
  [Stolen package key](#stolen-package-key).
- `claims/dev.xila.json` describes the official namespace. Validation
  checks [the ownership proof](https://www.xila.dev/.well-known/xila-namespace.txt)
  at the canonical website host.
- `history/format-2/` holds the format 2 entries and developer keys.
  `history/format-4/` holds the format 4 entries. These files stay in Git
  for reference. The format 5 site serves active entries, rotations, the
  signed root and a signed format 3 index.

## Publishing a version

1. Generate a key for the package with the hybrid suite, then build and
   publish an archive that this key signs in the package's release.
   The root of the registry sets the package suite policy. A
   `hybrid-required` policy refuses a package key of another suite.

   ```sh
   xila-package key generate package.seed package.pub --suite ed25519+slh-dsa-sha2-128s
   ```

   Also publish the archive on an HTTPS host that sends CORS headers, so that
   web pages can download it. The `publish-pages` option of the
   [Package Manager packaging workflow](https://github.com/xila-project/package_manager/blob/main/documentation/reusable-wasm-package-workflow.md)
   commits it to the GitHub Pages site of the repository. The official
   packages use `https://xila-project.github.io/applications/packages/<identifier>/<version>/<file>`
   ([package_manager#141](https://github.com/xila-project/package_manager/issues/141)).
   The file name of the archive is `<identifier>-<version>.xpk`, or starts with
   `<identifier>-<version>-`. The registry also refuses a file name that another
   entry uses.
2. Open the [Submit a package form](https://github.com/xila-project/registry/issues/new?template=submit-package.yml).
   Give the HTTPS archive URL and the public key of the package as
   `<suite>:<base64 payload>`, the form that a registry entry and the
   Applications key pins use. For the hybrid suite the payload is the 64 bytes
   of the two public keys, without the suite byte of the key file. To print the
   text from the key file, run:

   ```sh
   printf 'ed25519+slh-dsa-sha2-128s:%s\n' "$(tail -c +2 package.pub | base64 -w0)"
   ```

   The workflow refuses a raw base64 key without a suite, an unknown suite, a
   payload of the wrong length and a text that is not canonical. The builder
   reads the key. You can also give the archive SHA-256 or the URL of its
   `.sha256` file.
3. Read the result on the issue. If validation refuses the submission,
   edit the description to correct it and start another run.

A maintainer reviews the first publication of every package. The submission
workflow checks the `dev.xila` domain proof or matches an
`io.github.<account>` namespace to the submitting GitHub account. Submit
other namespace claims and key rotations in a maintainer pull request.
For official packages, confirm that the submitted key text equals the
Applications release public key pin (`packaging/public-keys.json`) for that
identifier.

A later Wasm version can merge automatically if it uses the current package
key and the archive comes from a GitHub release or the GitHub Pages site of
the source repository named in the signed manifest. This repository must also
be the one that the latest published version names. Native executables,
releases from other sources and a change of the source repository require
review.

To generate an entry for manual submission, use the public key file and
archive from the release:

```sh
xila-package registry entry dev.xila.clock-0.5.1.xpk clock.pub https://example.com/dev.xila.clock-0.5.1.xpk packages/dev/xila/clock/0.5.1.json
xila-package registry check-owner packages/dev/xila/clock/0.5.1.json claims/dev.xila.json
```

The first entry uses key generation 1. For rotations, follow the
[Package Manager instructions](https://github.com/xila-project/package_manager/blob/main/documentation/registry-trust.md).
Published entries and rotations are immutable. Publish a new version for
any package change.

## Stolen package key

1. Stop the automatic merges of the package. With a pull request, add the
   file `stopped/<identifier>`, for example `stopped/dev.xila.clock`. Do not push
   it directly to `main`: a wrong name stops the publication of all packages. The
   name has no extension. The content is a message for the submitter: one line of at most
   300 ASCII characters. An empty file also stops the merges.

   ```sh
   echo "Key rotation in progress. Contact the maintainers." > stopped/dev.xila.clock
   ```

   Each new submission of this package then waits for a review, and the submitter
   gets the message. The workflow reads the file again immediately before a merge.
   It also does not merge when the package or its rotations changed on `main`
   after the validation.
   Validation refuses a name that is not the identifier of a published package.
2. Examine the open pull requests and the last versions of the package.
   [Withdraw](#withdraw-a-version) a version that the thief published, but read
   the warning there first.
3. Ask the owner for a key rotation that the stolen key signs. Check the owner
   of the namespace, because the thief can sign a rotation too. After the
   rotation, the registry refuses a new version with the old key.
4. Delete the file in `stopped/`.

An owner who lost the key cannot sign the rotation. The registry has no procedure
for this case. Keep the stop
([package_manager#212](https://github.com/xila-project/package_manager/issues/212)).

## Withdraw a version

Withdraw a version that has a security problem. Devices then refuse to install
it, and `package list` warns about an installed one. The entry and the archive
stay published.

> [!WARNING]
> Do not merge a withdrawal yet. An installer without
> [applications#722](https://github.com/xila-project/applications/pull/722) refuses
> the complete index of a registry that has one withdrawn version. The device can
> then install and upgrade no package from this registry. First, all devices in
> use need a firmware with this change. Platforms has it since
> [platforms#767](https://github.com/xila-project/platforms/pull/767).

1. Check that the request comes from the owner of the namespace, as for a
   first publication. A signature of the package key is not sufficient, because
   the key can be stolen.
2. Withdraw the version. The reason has 1 to 96 printable ASCII characters.
   Do not name a person. Use `--dry-run` first to check the change.

   ```sh
   xila-package registry withdraw . dev.xila.clock 0.5.1 --reason "unsafe parser"
   ```

3. Open a maintainer pull request. The publication after the merge signs the new
   index.

If a mistake was made, run `xila-package registry reinstate . dev.xila.clock 0.5.1`
and publish again.

A device that did not read the new index can accept an old one for up to 30
days.

## Publishing a presentation document

A presentation document lets catalogs show the README of a version. Make it
from the developer manifest of the release, with the source directory of the
package and the base URL of that directory at the full commit identifier of
the release:

```sh
xila-package presentation build packaging/clock.json executables/clock \
  https://raw.githubusercontent.com/xila-project/applications/<commit>/executables/clock/ \
  presentation/dev/xila/clock/0.5.1.json
```

Add it in a maintainer pull request, next to the registry entry of the same
version or later. The submission form does not take presentation documents
yet ([applications#555](https://github.com/xila-project/applications/issues/555)).
A published document is immutable, like an entry. Relative images in the
README resolve against the README URL, so they also come from the released
commit. The catalog does not verify images that the README loads from other
hosts.

## Validate and publish

`tools/xila-package.sh` downloads the pinned Linux builder release. It
checks the executable against the SHA-256 digest committed in the script
before use. It also checks a cached executable before use. To update the
pin, download the release from Package Manager, verify its archive against
the published checksum, then commit the release version and the SHA-256 of
the extracted executable.

`tools/validate.sh` checks the committed root (`tools/check_root.sh`: the
fingerprint of `root.pub` and the signature of `root.json`), checks the
namespace proof, downloads the active archives, and runs the builder's
archive and rotation checks. On a pull request that adds or changes a
presentation document, `tools/check_presentation.sh` downloads its README
and checks its size and SHA-256 with `xila-package presentation check`. It
requests the URL as written, without redirects. Publication and the weekly
re-signing do not download READMEs. On pull requests it also compares
entries and rotations with the approved revision and checks that the
archived format 2 and format 4 metadata remain intact. Validation rehearses
signing with test keys and builds an unsigned preview. The preview holds the
`catalog.json` of the rehearsal. For local validation,
set `XILA_PACKAGE` to an existing builder executable.

The publication job runs on approved main and weekly to renew the index.
The secret `XILA_REGISTRY_SIGNING_SEED_B64` holds the base64 of the tagged seed
file of the repository key (`xila-package key generate` writes it). The
validation rehearsal signs with throwaway keys of the hybrid suite and takes
the package suite policy of `root.json`.
It uses the repository key from the `github-pages` environment to sign the
entries and write a 30-day index. It verifies the signed site from the public
root key before deployment. The publication script requires at least one
entry for each of the twelve official packages before signing.
The builder also writes `catalog.json`, an unsigned summary of the entries
for the package list of the website. Devices never read it. The builder signs
each presentation document with the repository key under its own signature
domain, and the catalog gives its path and its icon.

## Format 5 cutover

The registry uses builder 0.11.0 and hybrid root and repository keys
([decision 0011](documentation/decisions/0011-registry-format-5-cutover.md)).
The first format 5 publication needs `root.pub`, `root.json` and
`root.json.sig` of the hybrid root key. It also needs the signing secret of
the matching repository key. Set both before the merge to `main`. The
publication job refuses a `root.json` of format 1 or 2, and the published site
then stays as it is.

The hybrid root key does not continue the Ed25519 root key. Devices pin the
new `root.pub` with a firmware update. Keep the older archives in their
existing releases for devices that still use them.

## Root key

The root key is kept offline and only signs `root.json`:

```sh
xila-package registry root root.seed root-2026 repository.pub repository-2026 <version> root.json --package-policy hybrid-required
```

The root seed and the repository seed are tagged seed files. The suite of
each key comes from `xila-package key generate --suite`. The package policy
of `root.json` names the suites that the repository key may authorize for
package keys: `ed25519`, `ed25519-or-hybrid` or `hybrid-required`.

Each new `root.json` has the next version number and the signature of a root key
of the previous one. It also lists the key that signs it. Before you write a new
one, move the current `root.json` and `root.json.sig` to `roots/<version>.json`
and `roots/<version>.json.sig`, without a change. Devices with an older root read
these files in order. The validation refuses a missing version. Commit the new
`root.json` and `root.json.sig`.

To replace the root key, sign two versions offline:

1. With the old key, sign a version that lists the two keys. Add
   `--next-root-public-key new-root.pub --next-root-id <name>` to the command.
2. With the new key, sign the version after it, without these options. Replace
   `root.pub` with the new public key and the fingerprint in
   `tools/check_root.sh` in the same pull request.

`root.pub` is what new firmware pins. A device in use follows the two versions
and then no longer trusts the old key. See
[decision 0013](documentation/decisions/0013-keep-every-root-version.md).

## Licensing

Refer to [LICENSE](LICENSE). Package authors are responsible for stating appropriate licenses for their own published applications.

<!-- xila:footer:start -->

---

Part of **[Xila](https://www.xila.dev/)** ·
[Repositories](https://github.com/xila-project) ·
[Community](https://matrix.to/#/#xila:anneraud.fr)

Special thanks to [Martin Legand](https://www.behance.net/martinlegand) for generously designing the Xila logo.

<!-- xila:footer:end -->
