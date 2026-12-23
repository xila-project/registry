#!/usr/bin/env bash
# Check the committed root: root.pub is the expected root key, and root.json
# with root.json.sig verify against it. Devices pin that key, so they refuse a
# site with another root.
#
# usage: tools/check_root.sh [registry-directory [root-key-fingerprint]]
set -euo pipefail

repository="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
registry="$(cd "${1:-$repository}" && pwd)"
# `xila-package registry fingerprint root.pub`. Change this value only with a
# change of the root key that devices pin.
expected="${2:-f43a eae1 24d3 19fd 6a4e 9bfd e519 b518}"
builder="$(bash "$repository/tools/xila-package.sh")"

fingerprint="$("$builder" registry fingerprint "$registry/root.pub")"
if [[ "$fingerprint" != "$expected" ]]; then
  echo "root.pub: fingerprint $fingerprint is not the expected $expected" >&2
  exit 1
fi

work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT
cp "$registry/root.json" "$registry/root.json.sig" "$work/"
# A published site holds every root version, the current one included.
mkdir "$work/roots"
if [[ -d "$registry/roots" ]]; then
  cp -R "$registry/roots/." "$work/roots/"
fi
version="$(jq -er .version "$registry/root.json")"
cp "$registry/root.json" "$work/roots/$version.json"
cp "$registry/root.json.sig" "$work/roots/$version.json.sig"
# The builder has no command for the root alone. It verifies the root before
# the index, so with an empty index a good root stops at index.json.
: > "$work/index.json"
: > "$work/index.json.sig"
if output="$("$builder" registry verify-signed "$work" "$registry/root.pub" --now 0 2>&1)"; then
  echo "root check: an empty index verified" >&2
  exit 1
fi
if [[ "$output" != "xila-package: index.json: "* ]]; then
  printf '%s\n' "$output" >&2
  exit 1
fi
