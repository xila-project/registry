#!/usr/bin/env bash
# Print the path of the digest-verified registry builder.
# Set XILA_PACKAGE for local tests with an existing binary.
set -euo pipefail

BUILDER_VERSION=0.5.0
# Set the SHA-256 of the extracted Linux executable when v0.5.0 is published.
XILA_PACKAGE_SHA256=unpublished
archive_name=xila-package-x86_64-unknown-linux-gnu.tar.gz

verify() {
  local file="$1" actual
  if [[ ! -f "$file" || -L "$file" || ! -x "$file" ]]; then
    echo "xila-package is not an executable regular file: $file" >&2
    return 1
  fi
  actual="$(sha256sum -- "$file" | cut -d ' ' -f 1)"
  if [[ "$actual" != "$XILA_PACKAGE_SHA256" ]]; then
    echo "xila-package digest mismatch for $file" >&2
    return 1
  fi
}

if [[ $# -eq 0 && -n "${XILA_PACKAGE:-}" ]]; then
  printf '%s\n' "$XILA_PACKAGE"
  exit 0
fi
if [[ ! "$XILA_PACKAGE_SHA256" =~ ^[0-9a-f]{64}$ ]]; then
  echo "Pin the published xila-package builder v$BUILDER_VERSION executable digest" >&2
  exit 1
fi
if [[ $# -eq 2 && "$1" == --verify ]]; then
  verify "$2"
  exit
fi
[[ $# -eq 0 ]] || { echo "usage: xila-package.sh [--verify <binary>]" >&2; exit 1; }

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tools="$root/.tools"
binary="$tools/xila-package"
if [[ ! -e "$binary" && ! -L "$binary" ]]; then
  work="$(mktemp -d)"
  trap 'rm -rf -- "$work"' EXIT
  url="https://github.com/xila-project/package_manager/releases/download/xila-package-builder-v$BUILDER_VERSION/$archive_name"
  curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' \
    --max-redirs 5 --max-filesize 16777216 --max-time 120 --output "$work/$archive_name" "$url"
  # Extract only the expected file and check it before writing to the cache.
  tar -xOzf "$work/$archive_name" xila-package > "$work/xila-package"
  chmod 755 "$work/xila-package"
  verify "$work/xila-package"
  mkdir -p "$tools"
  mv -T -- "$work/xila-package" "$binary"
fi
verify "$binary"
printf '%s\n' "$binary"
