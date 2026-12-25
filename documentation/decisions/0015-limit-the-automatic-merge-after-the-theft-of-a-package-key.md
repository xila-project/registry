# 0015. Limit the automatic merge after the theft of a package key

- Status: Proposed
- Date: 2026-12-25
- Source: Recorded (https://github.com/xila-project/package_manager/issues/212)
- Crates: all
- Review trigger: the registry supports a rotation without the previous key, or a submission identifies its publisher

## Context

A later WebAssembly version merges without a person (record 0008). The archive must be a release of the source repository. The package key signs the name of this repository. A person with a stolen key could name a repository of their own, and the bad version reached the devices without a review.

## Decision

- The source repository must be the one of the latest published version. A change waits for a review.
- The file `stopped/<identifier>` stops the automatic merges of one package. Its content is a message for the submitter. An empty file is sufficient.
- The workflow reads the file when it prepares the submission, and again from the current `main` before each attempt to merge. It does not merge when it cannot read `main`.
- The workflow also does not merge when the entries or the rotations of the package changed on `main` after the validation. The decision could use an old key or an old source repository.
- A stopped submission waits for a review. It is not refused, so the owner can still publish with the help of a maintainer.
- Validation refuses a file name that is not the identifier of a published package. With a typing error, the file would stop nothing.

## Impact on the design priorities

- RAM, flash memory and CPU time: no change. A device does not read these rules.
- Security and stability: a thief with only the package key has no automatic merge. A thief who can also write releases in the source repository still has one until a maintainer adds the stop.
- Maintainability: one file for each stopped package, and one short script.

## Alternatives that were rejected

- A revoked key in the signed index. The index already lists each accepted entry, so a device gets no more protection.
- One list of stopped packages. Two urgent changes could conflict, and an error in its format would affect each package.
- A stop of all automatic merges. The other publishers would wait too.

## Consequences

A project that moves to another repository needs one review. Its next versions merge automatically again. Two versions of one package that are submitted at the same time can give one automatic merge and one review.

These limits stay:

- Some seconds are between the last check and the merge.
- The comparison uses only the name of the source repository. A person who has the key and registers the name of an abandoned account gets an automatic merge.
- A manual pull request never merges automatically, but it gets no message about a stop or a change of the source.
