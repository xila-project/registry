#!/usr/bin/env python3
"""One-time migration of the official archive URLs to GitHub Pages.

Rewrite each entry under <tree>/packages whose archive URL is a release asset
of xila-project/applications to the GitHub Pages URL of the same file:
https://xila-project.github.io/applications/packages/<identifier>/<version>/<file name>
(package_manager#141). Only the URL changes. The SHA-256 and the size stay,
so the device still verifies the same bytes.

`tools/validate.sh` applies this rewrite to the approved tree of a pull
request before the immutability check, so the migration is the only change
that a published entry can get. Remove this script and its call in the next
pull request (decision 0004).
"""
from __future__ import annotations

import json
from pathlib import Path
import re
import sys

RELEASE = re.compile(
    r"^https://github\.com/xila-project/applications/releases/download/[^/]+/(?P<file>[^/]+\.xpk)$"
)
PAGES = "https://xila-project.github.io/applications/packages/{identifier}/{version}/{file}"


def migrate(path: Path) -> bool:
    text = path.read_text(encoding="utf-8")
    entry = json.loads(text)
    match = RELEASE.fullmatch(entry["archive"]["url"])
    if match is None:
        return False
    new = PAGES.format(identifier=entry["name"], version=entry["version"], file=match["file"])
    old = json.dumps(entry["archive"]["url"])
    if text.count(old) != 1:
        raise SystemExit(f"{path}: the archive URL is not unique in the entry")
    path.write_text(text.replace(old, json.dumps(new)), encoding="utf-8")
    return True


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("usage: migrate_archive_urls.py <registry tree>")
    changed = sum(migrate(path) for path in sorted(Path(sys.argv[1]).glob("packages/**/*.json")))
    print(f"Moved {changed} archive URLs to GitHub Pages")


if __name__ == "__main__":
    main()
