#!/usr/bin/env bash
# Refuse a file in stopped/ that stops nothing, for example after a typing error.
#
# usage: tools/check_stopped.sh [registry-directory]
#   stopped/<identifier> stops the automatic merges of one package. The name
#   must be the identifier of a published package, without an extension.
set -euo pipefail

root="${1:-.}"
shopt -s nullglob dotglob
status=0
for file in "$root"/stopped/*; do
  identifier="${file##*/}"
  entries=("$root/packages/${identifier//.//}"/*.json)
  if [[ ! -f "$file" || -L "$file" || ! "$identifier" =~ ^[a-z0-9_-]+(\.[a-z0-9_-]+){2,}$ || ${#entries[@]} -eq 0 ]]; then
    echo "stopped/$identifier stops nothing: name the file as the identifier of a published package, for example stopped/dev.xila.clock" >&2
    status=1
  fi
done
exit "$status"
