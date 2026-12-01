#!/usr/bin/env bash
# Check the archived format 2 metadata against the pull request base.
# Format 4 entry and rotation immutability is checked by xila-package.
set -euo pipefail

base="${1:?usage: check_immutable.sh <base-ref>}"
base="$(git merge-base "$base" HEAD)"
history=history/format-2

if git cat-file -e "$base:$history" 2>/dev/null; then
  git diff --exit-code "$base" HEAD -- "$history"
  exit
fi
# During the cutover, move each old tree without changing any bytes.
for directory in keys packages; do
  if [[ "$(git rev-parse "$base:$directory")" != "$(git rev-parse "HEAD:$history/$directory")" ]]; then
    echo "Archived format 2 $directory must match the published tree" >&2
    exit 1
  fi
done
