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
  # The format 5 cutover moves the format 4 entries to history/format-4. The
  # builder cannot compare them with format 5 entries (decision 0011).
  if git cat-file -e "$base:history/format-4" 2>/dev/null; then
    git archive "$base" | tar -x -C "$previous"
  fi
fi

# Devices refuse a site whose root does not verify against their pinned key.
bash tools/check_root.sh

# Verify the official namespace claim at the website's canonical host.
bash tools/check_namespace_ownership.sh

# The downloads below are named after the URLs.
bash tools/check_archive_names.sh

bash tools/check_stopped.sh

find packages -name '*.json' -type f -print0 | sort -z | while IFS= read -r -d '' entry; do
  url="$(jq -er '.archive.url' "$entry")"
  case "$url" in https://*) ;; *) echo "$entry: archive URL must be HTTPS" >&2; exit 1 ;; esac
  # HTTPS only, including redirects, with bounded redirects, size and time.
  curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' \
    --max-redirs 5 --max-filesize 16777216 --max-time 120 --retry 3 \
    --output "$downloads/${url##*/}" "$url"
done
"$builder" registry check "$root" --archives "$downloads" "${previous_arguments[@]}"

# A pull request that adds or changes a presentation document must pin the
# README that its URL serves now. Publication and the weekly re-signing never
# download a README: a published document is immutable, and a README host that
# goes away must not stop the index renewal (record 0012). Registry check
# verifies the document format, its path, its entry and its immutability.
# The pathspec takes only the documents, so `.gitkeep` and signatures are
# ignored.
if [[ $# -ge 1 ]]; then
  readmes="$work/readmes"
  mkdir -p "$readmes"
  git diff --name-only --diff-filter=AM -z "$base" HEAD -- ':(glob)presentation/**/*.json' |
    while IFS= read -r -d '' document; do
      bash tools/check_presentation.sh "$builder" "$document" "$readmes"
    done
fi

# Rehearse publication without the repository seed.
XILA_CATALOG_PREVIEW="$work" bash tools/rehearse_signing.sh "$root"

rm -rf _site
mkdir _site
cp -R packages _site/
# The publication removes this preview before it signs the site.
cp "$work/catalog.json" _site/
if [[ -d "$work/catalog" ]]; then
  cp -R "$work/catalog" _site/
fi
for directory in rotations presentation; do
  if [[ -d "$directory" ]]; then
    cp -R "$directory" _site/
  fi
done
echo "Built _site with $(find _site/packages -name '*.json' | wc -l) registry entries"
