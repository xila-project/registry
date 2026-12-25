#!/usr/bin/env bash
# Refuse an archive file name that does not belong to its entry.
#
# usage: tools/check_archive_names.sh [packages-directory]
#   The name is <identifier>-<version>.xpk, or starts with
#   <identifier>-<version>- . The validation and
#   `xila-package registry check --archives` know each downloaded archive by
#   this name, so one archive would replace the other (issue #63).
#   The rule does not make each name unique: "dev.xila.a" 1.0.0 can take the
#   default name of "dev.xila.a-1.0.0" 2.0.0. The comparison refuses that.
#   Entries with the same URL are left to the archive check.
set -euo pipefail

packages="${1:-packages}"
declare -A entries urls
status=0
while IFS= read -r -d '' entry; do
  url="$(jq -er '.archive.url' "$entry")"
  name="${url##*/}"
  own="$(jq -er '"\(.name)-\(.version)"' "$entry")"
  if [[ "$name" != "$own.xpk" && "$name" != "$own-"* ]]; then
    printf 'name the archive %s.xpk, or start its name with %s- (%s has %s)\n' \
      "$own" "$own" "$entry" "$name" >&2
    status=1
  fi
  if [[ -n "${urls[$name]:-}" && "${urls[$name]}" != "$url" ]]; then
    printf '%s and %s: both archives have the file name %s; release one of them under another file name\n' \
      "${entries[$name]}" "$entry" "$name" >&2
    status=1
  fi
  entries[$name]="$entry"
  urls[$name]="$url"
done < <(find "$packages" -name '*.json' -type f -print0 | sort -z)
exit "$status"
