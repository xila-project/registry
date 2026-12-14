#!/usr/bin/env bash
# Check the archived format 2 and format 4 metadata against the pull request
# base. Format 5 entry and rotation immutability is checked by xila-package.
set -euo pipefail

base="${1:?usage: check_immutable.sh <base-ref>}"
base="$(git merge-base "$base" HEAD)"

git diff --exit-code "$base" HEAD -- history/format-2

if git cat-file -e "$base:history/format-4" 2>/dev/null; then
  git diff --exit-code "$base" HEAD -- history/format-4
  exit
fi
# During the format 5 cutover, move the entries without changing any bytes.
if [[ "$(git rev-parse "$base:packages")" != "$(git rev-parse "HEAD:history/format-4/packages")" ]]; then
  echo "Archived format 4 packages must match the published tree" >&2
  exit 1
fi
