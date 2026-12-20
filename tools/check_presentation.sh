#!/usr/bin/env bash
# Check that a presentation document pins the README that its URL serves now
# (package_manager decision record 0027, registry record 0012).
#
# usage: tools/check_presentation.sh <builder> <document> <work directory>
# tools/validate.sh runs it only for documents that a pull request adds or
# changes. Publication never downloads a README.
set -euo pipefail

builder="${1:?usage: check_presentation.sh <builder> <document> <work directory>}"
document="${2:?usage: check_presentation.sh <builder> <document> <work directory>}"
work="${3:?usage: check_presentation.sh <builder> <document> <work directory>}"

# Fail closed: invalid JSON or a README that is not an object stops here.
url="$(jq -er 'if .readme == null then "" else .readme.url end' "$document")" ||
  { echo "$document: cannot read the README URL" >&2; exit 1; }
if [[ -z "$url" ]]; then
  exit 0
fi
case "$url" in
  https://*) ;;
  *) echo "$document: README URL must be HTTPS" >&2; exit 1 ;;
esac

# Request the URL of the signed document as written: no glob expansion, no
# dot-segment removal and no redirect, at most the 32 KiB README limit.
readme="$work/$(printf '%s' "$document" | tr '/' '_').md"
status="$(curl --silent --show-error --globoff --path-as-is --proto '=https' \
  --max-redirs 0 --max-filesize 32768 --max-time 60 --retry 3 \
  --output "$readme" --write-out '%{http_code}' "$url")" ||
  { echo "$document: cannot download the README" >&2; exit 1; }
if [[ "$status" != 200 ]]; then
  echo "$document: README request returned HTTP $status" >&2
  exit 1
fi
"$builder" presentation check "$document" "$readme"
