#!/usr/bin/env bash
# Sign the validated registry into _site with the repository key.
#
# usage: XILA_REGISTRY_SIGNING_SEED_B64=… tools/sign.sh
#   The seed is the base64 of a tagged seed file (`xila-package key generate`
#   writes it) whose public key is a repository key of root.json. The production
#   repository key uses the suite ed25519+slh-dsa-sha2-128s. Run
#   tools/validate.sh first.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"

# Validation checks the entry format and that each entry matches its path.
# Keep the current site live until all official packages have an entry.
official=(calculator clock digits pixel-painter synth text-editor weather dashboard home-assistant shortcuts serpent tile-merge)
for package in "${official[@]}"; do
  directory="packages/dev/xila/$package"
  entry=
  if [[ -d "$directory" ]]; then
    entry="$(find "$directory" -maxdepth 1 -type f -name '*.json' -print -quit)"
  fi
  if [[ -z "$entry" ]]; then
    echo "Missing format 5 entry for dev.xila.$package. Publication stopped." >&2
    exit 1
  fi
done

builder="$(bash tools/xila-package.sh)"
: "${XILA_REGISTRY_SIGNING_SEED_B64:?repository signing seed is not set}"
secrets="$(mktemp -d)"
trap 'rm -rf "$secrets"' EXIT
chmod 700 "$secrets"
(umask 077 && printf '%s' "$XILA_REGISTRY_SIGNING_SEED_B64" | base64 --decode > "$secrets/repository.seed")

# Index valid for 30 days; publication re-signs it weekly.
rm -rf _site
"$builder" registry sign "$root" root.pub "$secrets/repository.seed" _site --expires-in-days 30
