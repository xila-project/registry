#!/usr/bin/env bash
# Validate the registry with the pinned xila-package and build the static site.
#
# usage: tools/validate.sh [base-ref]
#   base-ref: refuse changes to already published entries (pull requests).
# Also rehearses signing with throwaway keys (tools/rehearse_signing.sh).
# Set XILA_PACKAGE to an existing xila-package binary to skip installing one.
# Publication then signs _site with tools/sign.sh.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"
builder="$(bash tools/xila-package.sh)"

work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT
downloads="$work/downloads"
previous="$work/previous"
mkdir -p "$downloads" "$previous" packages
previous_arguments=()
if [[ $# -ge 1 ]]; then
  previous_arguments=(--previous "$previous")
  bash tools/check_immutable.sh "$1"
  base="$(git merge-base "$1" HEAD)"
  # The format 2 tree is archived separately and has no format 4 entries.
  if ! git cat-file -e "$base:keys" 2>/dev/null; then
    git archive "$base" | tar -x -C "$previous"
  fi
  # One-time exception (decision 0004): the approved entries get the same
  # archive URL migration to GitHub Pages (package_manager#141), so that it is
  # the only change allowed. Remove it in the next pull request.
  python3 tools/migrate_archive_urls.py "$previous" >/dev/null
fi

# Verify the official namespace claim at the website's canonical host.
bash tools/check_namespace_ownership.sh

find packages -name '*.json' -type f -print0 | sort -z | while IFS= read -r -d '' entry; do
  url="$(jq -er '.archive.url' "$entry")"
  case "$url" in https://*) ;; *) echo "$entry: archive URL must be HTTPS" >&2; exit 1 ;; esac
  # HTTPS only, including redirects, with bounded redirects, size and time.
  curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' \
    --max-redirs 5 --max-filesize 16777216 --max-time 120 --retry 3 \
    --output "$downloads/${url##*/}" "$url"
done
"$builder" registry check "$root" --archives "$downloads" "${previous_arguments[@]}"

# Rehearse publication without the repository seed.
bash tools/rehearse_signing.sh "$root"

rm -rf _site
mkdir _site
cp -R packages _site/
if [[ -d rotations ]]; then
  cp -R rotations _site/
fi
echo "Built _site with $(find _site/packages -name '*.json' | wc -l) registry entries"
