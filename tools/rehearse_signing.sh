#!/usr/bin/env bash
# Prove that every entry and rotation of a registry can be signed and verified.
#
# usage: tools/rehearse_signing.sh [registry-directory]
#   Signs a copy of packages/, rotations/ and withdrawals/ with throwaway root and
#   repository keys generated here, then verifies the result from the throwaway root public key
#   the way a device does: every file listed in the index and signed by the
#   repository key, with the approved package key for each entry. The throwaway
#   root and repository keys use the hybrid suite of the production keys. The
#   throwaway root takes the package suite policy of the root.json of the
#   registry (hybrid-required when it names none), so an entry whose package key
#   the policy refuses fails here before it reaches publication. No real key or
#   secret is involved, so it runs on pull requests. Real signing is
#   tools/sign.sh, in the publication job only.
set -euo pipefail

root="$(cd "${1:-$(dirname "${BASH_SOURCE[0]}")/..}" && pwd)"
builder="$(bash "$(dirname "${BASH_SOURCE[0]}")/xila-package.sh")"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir "$work/registry"
for directory in rotations packages presentation withdrawals; do
  if [[ -d "$root/$directory" ]]; then
    cp -R "$root/$directory" "$work/registry/"
  fi
done
mkdir -p "$work/registry/packages"

suite=ed25519+slh-dsa-sha2-128s
policy=hybrid-required
if [[ -f "$root/root.json" ]]; then
  policy="$(jq -r '.package_policy // "hybrid-required"' "$root/root.json")"
fi
"$builder" key generate "$work/root.seed" "$work/root.pub" --suite "$suite" >/dev/null
"$builder" key generate "$work/repository.seed" "$work/repository.pub" --suite "$suite" >/dev/null
"$builder" registry root "$work/root.seed" test-root "$work/repository.pub" test-repository 1 \
  "$work/registry/root.json" --package-policy "$policy" >/dev/null
"$builder" registry sign "$work/registry" "$work/root.pub" "$work/repository.seed" "$work/site" \
  --expires-in-days 1 >/dev/null
"$builder" registry verify-signed "$work/site" "$work/root.pub"

# A builder that does not know withdrawals ignores their directory. The site
# would then offer a withdrawn version without a warning.
if [[ -d "$root/withdrawals" ]]; then
  expected="$(find "$root/withdrawals" -name '*.json' | wc -l)"
  signed="$(jq '[.files[] | select(.withdrawn)] | length' "$work/site/index.json")"
  if [[ "$signed" -ne "$expected" ]]; then
    echo "the signed index has $signed of $expected withdrawals; update the builder in tools/xila-package.sh" >&2
    exit 1
  fi
fi

# tools/validate.sh puts the unsigned catalog in its preview. A large registry
# splits the catalog into the pages of catalog/.
if [[ -n "${XILA_CATALOG_PREVIEW:-}" ]]; then
  cp "$work/site/catalog.json" "$XILA_CATALOG_PREVIEW/"
  if [[ -d "$work/site/catalog" ]]; then
    cp -R "$work/site/catalog" "$XILA_CATALOG_PREVIEW/"
  fi
fi
