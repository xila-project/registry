# 0012. Sign presentation documents for catalogs, outside the device path

- Status: Accepted
- Date: 2026-12-20
- Source: Recorded (https://github.com/xila-project/package_manager/issues/154)
- Crates: all
- Review trigger: the on-device store needs the README or an image, or the submission form takes presentation documents

## Context

Catalogs, such as the package pages of the website, need a README and an icon for each package. Package Manager adds a presentation document for this (its record 0027). The document pins the README by HTTPS URL, size and SHA-256. The URL names the full commit identifier of the release. Relative images in the README resolve against that URL. The document also copies the desk icon of a shortcut: up to 8 characters and an RGB color.

A device must never download the README or the images to install or update a package. Devices read the index and the registry entries, and they require their canonical encoding. A new field in an entry therefore costs every device its decoder.

## Decision

- The registry holds the document at `presentation/<identifier with dots as slashes>/<version>.json`, next to the entry of the same version. The index does not list it.
- The publication job signs it with the repository key under the domain `XILA-REGISTRY-PRESENTATION-V1`. No other document uses this domain.
- `catalog.json` gives the path and the icon of the document of the newest version, if that version has one.
- A pull request that adds or changes a document downloads its README and checks its size and SHA-256 with `xila-package presentation check`. The download requests the URL as written, without glob expansion, dot-segment removal or redirects, and stops at 32 KiB. This repository keeps no validator of its own (record 0003).
- The publication job and the weekly re-signing do not download READMEs. A published document is immutable, so it needs no new check, and a README host that goes away cannot stop the index renewal.
- A published document is immutable (record 0004).
- A maintainer adds documents in a pull request until the submission form takes them (applications#555).

## Impact on the design priorities

- RAM and flash memory: none on devices. Devices do not read the document. The decoder exists only behind the `presentation` feature of Package Manager.
- CPU time: a pull request that adds a document downloads one README of at most 32 KiB.
- Security and stability: the README comes from a fixed commit, and the signature authenticates the pin. A catalog loads a README image only when the resolved URL starts with `https://<host>/<owner>/<repository>/<commit>/`, as a relative path below the README directory does, and refuses every other image. This guarantee holds for a host that serves files by commit at that path, such as `raw.githubusercontent.com`.
- Maintainability: one more directory with the same rules as the entries.

## Alternatives that were rejected

- README fields in the registry entry: rejected. Every device would decode them.
- A screenshot list with a digest for each image: rejected. The README can show images, so the list adds format, validation and storage without a measured need.
- Copies of the README in this repository: rejected. The registry holds metadata only (record 0001).

## Consequences

- A pull request that adds a document fails when the host of its README is not available. Publication does not depend on that host.
- A document cannot change after publication. A new README needs a new version.
- The submission workflow does not create documents yet.
