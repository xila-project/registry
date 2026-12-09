# 0010. Submit package keys as suite-tagged text and let the builder read them

- Status: Accepted
- Date: 2026-12-09
- Source: Recorded (https://github.com/xila-project/package_manager/issues/123)
- Crates: all
- Review trigger: the builder gets a command that decodes the key text, or a suite other than `ed25519` and `ed25519+slh-dsa-sha2-128s` is allowed for package keys

## Context

The submission form took a raw 32-byte Ed25519 public key in Base64. The package trust chain now tags every key with a suite. The hybrid suite `ed25519+slh-dsa-sha2-128s` has a 64-byte payload and a 65-byte key file. A registry entry and the Applications key pins write the key as `<suite>:<base64 payload>`. Issue 123 says to use the shared decoder and not to extend the old regular expression.

## Decision

The form takes the key as `<suite>:<base64 payload>`, the same text as a registry entry. `tools/submit.sh` does not test the shape of the payload. It checks the length of the text and the suite name, and it writes a key file: the tag byte of the suite, then the decoded payload. `xila-package registry fingerprint` reads the file and refuses a wrong suite byte or a wrong length. `xila-package registry entry` writes the canonical text of the key in the entry. The script refuses the submission when this text differs from the submitted text. The script refuses a raw Base64 key with a message that names the accepted form.

The rehearsal of signing in `tools/rehearse_signing.sh` signs with throwaway root and repository keys of the hybrid suite. The throwaway root takes the package suite policy of `root.json`, and `hybrid-required` when `root.json` names none. An entry whose package key the policy refuses fails validation before publication.

## Impact on the design priorities

- RAM and flash memory: no device impact.
- CPU time: one more builder call for each submission.
- Security and stability: the builder decides what a valid key is. A second reader of the key format does not exist in the registry. The script has one table of two suite names and their tag bytes. A wrong entry in the table gives a key that the builder reads as another suite, and the canonical text comparison then refuses the submission.
- Maintainability: the table must change when a suite is added.

## Alternatives that were rejected

- A new regular expression for each suite: rejected. It duplicates the key format and fails on the next suite.
- The Base64 of the key file as the form value: rejected. The reviewer cannot compare it with the Applications key pins or with the entry without decoding it.
- A command of the builder that decodes the key text: preferred, but the builder does not have one at revision 2ae90bf. This record is the reason to add it and to remove the table.

## Consequences

- The script needs a builder release that contains the tagged suites (package_manager 125). The pinned builder 0.5.1 does not read a tagged key file, and it does not accept the entry format 5 that the new builder writes. The pin change, the new entries and this change land in the registry cutover.
- A package key of the classical suite is refused at publication when the root requires hybrid package keys.
