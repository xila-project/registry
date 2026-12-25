# Registry architecture and trust boundaries

The registry hosts metadata. Applications and other package repositories
publish immutable archives. Package Manager defines the formats and provides
the builder that validates entries, rotations and archives.

An entry pins an archive by HTTPS URL, SHA-256 and size. It also pins the
package signing key for the version. The builder checks that the entry
matches the signed manifest. The manifest authenticates the payload files.

## Trust

Devices pin the root public key. The offline root key signs `root.json`,
which lists the online repository keys. The site keeps each version of the root
in `roots/`, so a device can follow a change of the root key from the last
version that it accepted. The repository key signs each entry
and the expiring index. The package key signs its archive manifest. It also
signs the record that authorizes the next key generation.

The first publication requires evidence that the publisher controls the
exact reverse-DNS namespace. The approved generation 1 entry establishes the
package key. For example, `dev.xila.clock` is in the `dev.xila` namespace.
Its version 0.5.1 entry is `packages/dev/xila/clock/0.5.1.json`. The registry
checks the official domain proof and a maintainer reviews the public key.
See the [Package Manager trust model](https://github.com/xila-project/package_manager/blob/main/documentation/registry-trust.md).

## Submission and publication

The submission job reads the form, checks the released archive, and generates
a single entry. It has read-only access and no signing secret. The proposal
job checks the expected file and validates the final tree with the
digest-verified builder before proposing or merging it. A maintainer
reviews first publications and native executables. The existing package
key and matching source repository are required for an automatic merge of
a later Wasm version. A maintainer can stop the automatic merges of one package
with a file. See
[decision 0015](decisions/0015-limit-the-automatic-merge-after-the-theft-of-a-package-key.md).

The publication job signs the approved tree and publishes it as static
files. It verifies the signed site from the root public key before
deployment. It uses no application code from an archive. The repository seed
is available only to the publication job on main.

## Withdrawals

A maintainer can withdraw a published version with a reason. The file in
`withdrawals/` is the source. The builder copies the reason to the signed index,
which is the only place where a device reads it. The submission workflow cannot
add or remove a withdrawal. See
[decision 0014](decisions/0014-withdraw-a-version-in-a-maintainer-pull-request.md).

## Presentation documents

A presentation document pins the README of a version by HTTPS URL, size and
SHA-256, and gives a desk icon. The repository key signs it under a signature
domain that no other document uses, so a signature of an entry or of the
index cannot pass for it. The index does not list it, and devices never
download it. Only catalogs read it. The URL names the full 40-digit commit
identifier of the release, so the README bytes cannot change after
publication. A relative image path below the README directory also names a
file of that commit. A reference with `..` or a leading `/`, or an absolute
URL to another host, can leave the commit. Catalogs therefore load a README
image only when its resolved URL starts with
`https://<host>/<owner>/<repository>/<commit>/`, and refuse every other
image. This guarantee depends on how the host serves URLs: it holds for a host
that serves files by commit at that path, such as
`raw.githubusercontent.com`. See
[package_manager#154](https://github.com/xila-project/package_manager/issues/154).
