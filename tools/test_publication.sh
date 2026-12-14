#!/usr/bin/env bash
# Check the cutover guard without a builder or a signing key.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT
mkdir "$work/tools"
cp "$root/tools/sign.sh" "$work/tools/"
cat > "$work/tools/xila-package.sh" <<'EOF'
echo "Builder setup reached" >&2
exit 79
EOF

sign_fixture() {
  env -u XILA_REGISTRY_SIGNING_SEED_B64 bash "$work/tools/sign.sh"
}

reject_missing() {
  local identifier="$1" output
  if output="$(sign_fixture 2>&1)"; then
    echo "Publication accepted a catalog missing $identifier" >&2
    return 1
  fi
  if [[ "$output" != *"Missing format 5 entry for $identifier"* || "$output" == *"Builder setup reached"* ]]; then
    printf 'Expected the publication guard to reject missing %s. Output:\n%s\n' "$identifier" "$output" >&2
    return 1
  fi
}

reject_missing dev.xila.calculator

official=(calculator clock digits pixel-painter synth text-editor weather dashboard home-assistant shortcuts serpent tile-merge)
for package in "${official[@]}"; do
  directory="$work/packages/dev/xila/$package"
  mkdir -p "$directory"
  touch "$directory/1.0.0.json"
done

status=0
output="$(sign_fixture 2>&1)" || status=$?
if [[ "$status" != 79 || "$output" != 'Builder setup reached' ]]; then
  printf 'Expected the complete catalog to reach builder setup. Output:\n%s\n' "$output" >&2
  exit 1
fi

for package in "${official[@]}"; do
  directory="$work/packages/dev/xila/$package"
  mv "$directory/1.0.0.json" "$directory/1.0.0.json.sig"
  mkdir -p "$directory/nested" "$work/packages/example/xila/$package"
  touch "$directory/nested/1.0.0.json" "$work/packages/example/xila/$package/1.0.0.json"
  reject_missing "dev.xila.$package"
  mv "$directory/1.0.0.json.sig" "$directory/1.0.0.json"
done

echo "Publication guard tests passed"
