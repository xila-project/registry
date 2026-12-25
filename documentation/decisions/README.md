# Design decisions

This folder holds the decision records of this repository. Each record is one Markdown file named `NNNN-short-title.md`, where `NNNN` is a four-digit number in date order inside this repository. A record states one design decision, the context, the reasons, the impact on the design priorities (RAM, flash memory, CPU time, security and stability, maintainability), the rejected alternatives and the consequences. The header of a record gives its status, its date, its source, the crates or packages it concerns (`Crates:`), and the event or measurement that should make someone revisit it (`Review trigger:`). Records are written in ASD-STE100 Simplified Technical English: one idea per sentence, short active sentences, present tense, the same term for the same concept, no em or en dashes. A record has `Source: Recorded (link)` when a pull request, issue, commit or document states the decision, or `Source: Inferred` when the code and the history show a deliberate choice without a recorded decision. Never rewrite an accepted record: a change of decision is a new record that supersedes the old one, and the old one gets `Superseded by NNNN`. Read this folder before you change a design that a record covers, and add or supersede a record when you make a design choice.

| Number | Title | Status | Date |
| ------ | ----- | ------ | ---- |
| 0001 | Publish the registry as static signed metadata only | Accepted | 2026-10-26 |
| 0002 | Use JSON as the only data format | Accepted | 2026-11-02 |
| 0003 | Validate with the pinned xila-package and keep no validator of our own | Accepted | 2026-11-02 |
| 0004 | Keep published versions immutable | Accepted | 2026-11-02 |
| 0005 | Sign only in the publication job and renew the index weekly | Accepted | 2026-11-04 |
| 0006 | Deploy GitHub Pages from a separate job | Accepted | 2026-11-24 |
| 0007 | Move to registry entry format 2 and authorize key kinds at validation | Accepted | 2026-11-24 |
| 0008 | Accept submissions through an issue form with guarded automatic publication | Accepted | 2026-11-24 |
| 0009 | Rename the publisher xila-project to xila in a one-time migration | Accepted | 2026-11-24 |
| 0010 | Submit package keys as suite-tagged text and let the builder read them | Accepted | 2026-12-09 |
| 0011 | Move to registry entry format 5 and hybrid trust in one cutover | Accepted | 2026-12-14 |
| 0012 | Sign presentation documents for catalogs, outside the device path | Accepted | 2026-12-20 |
| 0013 | Keep every root version in the registry | Accepted | 2026-12-22 |
| 0014 | Withdraw a version in a maintainer pull request | Proposed | 2026-12-25 |
| 0015 | Limit the automatic merge after the theft of a package key | Proposed | 2026-12-25 |
