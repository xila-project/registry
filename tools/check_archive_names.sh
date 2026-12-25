#!/usr/bin/env bash
# Refuse two entries whose archive URLs end with the same file name.
#
# usage: tools/check_archive_names.sh [packages-directory]
#   The validation and `xila-package registry check --archives` know each
#   downloaded archive by this name, so one archive would replace the other
#   (issue #63). Entries with the same URL are left to the archive check.
set -euo pipefail

packages="${1:-packages}"
declare -A entries urls
status=0
while IFS= read -r -d '' entry; do
  url="$(jq -er '.archive.url' "$entry")"
  name="${url##*/}"
  if [[ -n "${urls[$name]:-}" && "${urls[$name]}" != "$url" ]]; then
    printf '%s and %s: both archives have the file name %s; release each version under its own file name, with the package identifier and version\n' \
      "${entries[$name]}" "$entry" "$name" >&2
    status=1
  fi
  entries[$name]="$entry"
  urls[$name]="$url"
done < <(find "$packages" -name '*.json' -type f -print0 | sort -z)
exit "$status"
