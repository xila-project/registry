#!/usr/bin/env python3
"""One-time migration of the official archive URLs to GitHub Pages.

Rewrite the archive URL of the ten official entries listed in MIGRATED from
their Applications release asset to the GitHub Pages URL of the same file
(package_manager#141). Only an entry whose name, version and URL match the
list exactly changes, and only its URL changes. The SHA-256 and the size stay,
so the device still verifies the same bytes.

`tools/validate.sh` applies this rewrite to the approved tree of a pull
request before the immutability check, so the migration is the only change
that a published entry can get. Remove this script and its call in the next
pull request (decision 0004).
"""
from __future__ import annotations

import json
from pathlib import Path
import sys

MIGRATED = (
    ("dev.xila.calculator", "0.3.0"),
    ("dev.xila.clock", "0.3.0"),
    ("dev.xila.dashboard", "0.2.0"),
    ("dev.xila.digits", "0.3.0"),
    ("dev.xila.home-assistant", "0.2.0"),
    ("dev.xila.pixel-painter", "0.3.0"),
    ("dev.xila.shortcuts", "0.2.0"),
    ("dev.xila.synth", "0.3.0"),
    ("dev.xila.text-editor", "0.3.0"),
    ("dev.xila.weather", "0.3.0"),
)
RELEASE = "https://github.com/xila-project/applications/releases/download/xila.{short}-v{version}/{file}"
PAGES = "https://xila-project.github.io/applications/packages/{name}/{version}/{file}"


def urls(name: str, version: str) -> tuple[str, str]:
    """Return the release URL and the Pages URL of one listed entry."""
    file = f"{name}-{version}-wasm32-wasip1.xpk"
    short = name.removeprefix("dev.xila.")
    return (
        RELEASE.format(short=short, version=version, file=file),
        PAGES.format(name=name, version=version, file=file),
    )


def migrate(path: Path) -> bool:
    text = path.read_text(encoding="utf-8")
    entry = json.loads(text)
    pair = (entry.get("name"), entry.get("version"))
    if pair not in MIGRATED:
        return False
    old, new = urls(*pair)
    if entry["archive"]["url"] != old:
        return False
    if text.count(json.dumps(old)) != 1:
        raise SystemExit(f"{path}: the archive URL is not unique in the entry")
    path.write_text(text.replace(json.dumps(old), json.dumps(new)), encoding="utf-8")
    return True


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("usage: migrate_archive_urls.py <registry tree>")
    changed = sum(migrate(path) for path in sorted(Path(sys.argv[1]).glob("packages/**/*.json")))
    print(f"Moved {changed} archive URLs to GitHub Pages")


if __name__ == "__main__":
    main()
