#!/usr/bin/env bash
# Test the registry validation rules against fixtures generated on the fly.
#
# usage: tools/test.sh
# Keys are generated only for these test fixtures and discarded.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
builder="$(bash "$root/tools/xila-package.sh")"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

failures=0
expect_success() {
  local name="$1"; shift
  if "$@" >"$work/output" 2>&1; then
    printf 'ok    %s\n' "$name"
  else
    printf 'FAIL  %s: expected success\n' "$name"; sed 's/^/        /' "$work/output"; failures=$((failures + 1))
  fi
}
expect_failure() {
  local name="$1" pattern="$2"; shift 2
  if "$@" >"$work/output" 2>&1; then
    printf 'FAIL  %s: expected a refusal\n' "$name"; failures=$((failures + 1))
  elif grep -q -- "$pattern" "$work/output"; then
    printf 'ok    %s\n' "$name"
  else
    printf 'FAIL  %s: refused without "%s"\n' "$name" "$pattern"; sed 's/^/        /' "$work/output"; failures=$((failures + 1))
  fi
}

# ---- Registry fixtures ---------------------------------------------------------

# Every fixture key uses the suite of the production keys. The throwaway key
# files are tagged: the first byte is the suite, the rest is the key payload.
suite=ed25519+slh-dsa-sha2-128s
key_text() { # <public key file>: the canonical <suite>:<base64 payload> text
  printf '%s:%s' "$suite" "$(tail -c +2 "$1" | base64 -w0)"
}
"$builder" key generate "$work/wasm.seed" "$work/wasm.pub" --suite "$suite" >/dev/null
"$builder" key generate "$work/native.seed" "$work/native.pub" --suite "$suite" >/dev/null
"$builder" key generate "$work/release.seed" "$work/release.pub" --suite "$suite" >/dev/null
public_key="$(key_text "$work/release.pub")"

registry="$work/registry"
archives="$work/archives"
mkdir -p "$archives"

name_source() { # <package directory> <source URL>
  jq --arg source "$2" '.metadata = {summary: "Test release.", license: "MIT", source: $source}' \
    "$1/xila-package.json" > "$work/manifest.json"
  cp "$work/manifest.json" "$1/xila-package.json"
}
# The builder checks the ELF header and the Xila version note of a native program.
native_program() { # an empty program for thumbv7em-none-eabi and Xila 0.1
  # ELF header: 32 bits, little-endian, position-independent, Arm, soft-float.
  printf '\x7fELF\x01\x01\x01\0\0\0\0\0\0\0\0\0\x03\0\x28\0\x01\0\0\0\0\0\0\0\x34\0\0\0\0\0\0\0'
  printf '\0\x02\0\x05\x34\0\x20\0\x01\0\0\0\0\0\0\0'
  # The only program header: a note of 24 bytes at offset 84.
  printf '\x04\0\0\0\x54\0\0\0\x54\0\0\0\x54\0\0\0\x18\0\0\0\x18\0\0\0\x04\0\0\0\x04\0\0\0'
  # The note: name size, version size, type 1, name, minor and major version.
  printf '\x05\0\0\0\x04\0\0\0\x01\0\0\0XILA\0\0\0\0\x01\0\0\0'
}
write_executable() { # <file> <text of a .wasm file>
  case "$1" in
    *.wasm) printf '%s' "$2" > "$1" ;;
    *) native_program > "$1" ;;
  esac
}
package() { # <identifier> <target> <executable path> <key name> [<source URL>]
  local identifier="$1" target="$2" executable="$3" key="$4"
  local source="$work/source-$identifier"
  local archive="$identifier-1.0.0-$target.xpk"
  local entry_directory="$registry/packages/${identifier//.//}"
  "$builder" bundle init "$source" "$identifier" 1.0.0 "$target" --xila-version 0.1 --standalone >/dev/null
  write_executable "$source/$executable" "test payload $identifier"
  if [[ $# -ge 5 ]]; then name_source "$source" "$5"; fi
  "$builder" bundle build "$source" "$source.app" --signing-key "$work/$key.seed" >/dev/null
  "$builder" bundle archive "$source.app" "$archives/$archive" >/dev/null
  mkdir -p "$entry_directory"
  "$builder" registry entry "$archives/$archive" "$work/$key.pub" \
    "https://example.com/releases/$archive" "$entry_directory/1.0.0.json" >/dev/null
}
package example.test.wasm wasm32-wasip1 executables/main.wasm wasm
package example.test.native thumbv7em-none-eabi executables/main.bin native
package example.test.release wasm32-wasip1 executables/main.wasm release https://github.com/Example/Release
check() { "$builder" registry check "$registry" --archives "$archives" "$@"; }

expect_success "format 5 packages verify with their own keys" check
expect_failure "a legacy two-component identifier is refused" "invalid authoring metadata" \
  "$builder" bundle init "$work/source-legacy" xila.test 1.0.0 wasm32-wasip1 --xila-version 0.1 --standalone

# ---- Archive file names --------------------------------------------------------

names="$work/names"
name_entry() { # <file> <identifier> <version> <archive file name>
  mkdir -p "$names"
  printf '{"name":"%s","version":"%s","archive":{"url":"https://example.com/%s/%s"}}' \
    "$2" "$3" "$1" "$4" > "$names/$1.json"
}
check_names() { bash "$root/tools/check_archive_names.sh" "$names"; }
name_entry first dev.xila.a 1.0.0 dev.xila.a-1.0.0.xpk
name_entry second dev.xila.a-1.0.0 2.0.0 dev.xila.a-1.0.0-2.0.0-wasm32-wasip1.xpk
expect_success "archive file names of their own entries are accepted" check_names
name_entry second dev.xila.a-1.0.0 2.0.0 dev.xila.a-1.0.0.xpk
expect_failure "the file name of another entry is refused" "name the archive dev.xila.a-1.0.0-2.0.0.xpk" check_names
name_entry first dev.xila.a 1.0.0 dev.xila.a-1.0.0-2.0.0.xpk
name_entry second dev.xila.a-1.0.0 2.0.0 dev.xila.a-1.0.0-2.0.0.xpk
expect_failure "one file name that fits two entries is refused" \
  "both archives have the file name dev.xila.a-1.0.0-2.0.0.xpk" check_names

# ---- Committed root ------------------------------------------------------------

rooted="$work/rooted-registry"
mkdir -p "$rooted"
"$builder" key generate "$work/pinned.seed" "$rooted/root.pub" --suite "$suite" >/dev/null
"$builder" registry root "$work/pinned.seed" test-root "$work/release.pub" test-repository 1 \
  "$rooted/root.json" >/dev/null
pinned="$("$builder" registry fingerprint "$rooted/root.pub")"
check_root() { bash "$root/tools/check_root.sh" "$rooted" "$pinned"; }

expect_success "a root signed by the expected key passes" check_root
expect_failure "another root key is refused" "is not the expected" \
  bash "$root/tools/check_root.sh" "$rooted"
cp "$rooted/root.json" "$work/root.json.good"
printf ' ' >> "$rooted/root.json"
expect_failure "a changed root is refused" "root.json:" check_root
cp "$work/root.json.good" "$rooted/root.json"
"$builder" key generate "$work/other.seed" "$work/other.pub" --suite "$suite" >/dev/null
rm "$rooted/root.json" "$rooted/root.json.sig"
"$builder" registry root "$work/other.seed" test-root "$work/release.pub" test-repository 1 \
  "$rooted/root.json" >/dev/null
expect_failure "a root signed by another key is refused" "root.json:" check_root

# ---- Package key suite policy --------------------------------------------------

# A package key of the classical suite verifies as an entry, but the policy of
# the root decides whether publication accepts it. The rehearsal takes the
# package policy of root.json, and hybrid-required when there is none.
classical="$work/classical-registry"
"$builder" key generate "$work/classical.seed" "$work/classical.pub" >/dev/null
"$builder" bundle init "$work/source-classical" example.test.classical 1.0.0 wasm32-wasip1 --xila-version 0.1 --standalone >/dev/null
printf 'test payload classical' > "$work/source-classical/executables/main.wasm"
"$builder" bundle build "$work/source-classical" "$work/source-classical.app" --signing-key "$work/classical.seed" >/dev/null
"$builder" bundle archive "$work/source-classical.app" "$work/classical.xpk" >/dev/null
mkdir -p "$classical/packages/example/test/classical"
"$builder" registry entry "$work/classical.xpk" "$work/classical.pub" https://example.com/classical.xpk \
  "$classical/packages/example/test/classical/1.0.0.json" >/dev/null
expect_failure "a classical package key is refused when the root requires hybrid package keys" "not authorized" \
  bash "$root/tools/rehearse_signing.sh" "$classical"
printf '{"package_policy":"ed25519-or-hybrid"}' > "$classical/root.json"
expect_success "a classical package key is accepted when the root allows both suites" \
  bash "$root/tools/rehearse_signing.sh" "$classical"

# ---- Immutable archives -------------------------------------------------------

wasm_archive="$archives/example.test.wasm-1.0.0-wasm32-wasip1.xpk"
cp "$wasm_archive" "$work/wasm-original.xpk"
size="$(stat -c %s "$wasm_archive")"
head -c $((size - 1024)) "$work/wasm-original.xpk" > "$wasm_archive"
expect_failure "a truncated archive is refused" "size or SHA-256 differs" check
cp "$work/wasm-original.xpk" "$wasm_archive"
printf '\x01' | dd of="$wasm_archive" bs=1 seek=$((size - 600)) conv=notrunc status=none
expect_failure "an altered archive of the same size is refused" "size or SHA-256 differs" check
cp "$work/wasm-original.xpk" "$wasm_archive"
expect_success "the restored archive is accepted again" check

# ---- Signed metadata ----------------------------------------------------------

expect_success "every entry signs and verifies from a root key" \
  bash "$root/tools/rehearse_signing.sh" "$registry"

withdrawn="$work/withdrawn"
cp -R "$registry" "$withdrawn"
expect_success "a published version is withdrawn with a reason" \
  "$builder" registry withdraw "$withdrawn" example.test.wasm 1.0.0 --reason "unsafe parser"
expect_success "a withdrawal changes no published file" \
  "$builder" registry check "$withdrawn" --previous "$registry"
expect_success "the rehearsal signs the withdrawal" \
  bash "$root/tools/rehearse_signing.sh" "$withdrawn"
# This wrapper hides the directory, as a builder without withdrawals does.
printf '#!/usr/bin/env bash\nif [[ "$2" == sign ]]; then rm -r "$3/withdrawals"; fi\nexec "%s" "$@"\n' "$builder" > "$work/old-builder"
chmod +x "$work/old-builder"
expect_failure "a builder that ignores withdrawals is refused" "0 of 1 withdrawals" \
  env XILA_PACKAGE="$work/old-builder" bash "$root/tools/rehearse_signing.sh" "$withdrawn"
expect_success "a withdrawn version is reinstated" \
  "$builder" registry reinstate "$withdrawn" example.test.wasm 1.0.0
expect_failure "a version that is not withdrawn is not reinstated" "not withdrawn" \
  "$builder" registry reinstate "$withdrawn" example.test.wasm 1.0.0
expect_success "the rehearsal signs the registry again without a withdrawal" \
  bash "$root/tools/rehearse_signing.sh" "$withdrawn"

"$builder" key generate "$work/root.seed" "$work/root.pub" --suite "$suite" >/dev/null
"$builder" key generate "$work/repository.seed" "$work/repository.pub" --suite "$suite" >/dev/null
"$builder" key generate "$work/rogue.seed" "$work/rogue.pub" --suite "$suite" >/dev/null
"$builder" registry root "$work/root.seed" test-root "$work/repository.pub" test-repository 1 \
  "$registry/root.json" >/dev/null
sign() { "$builder" registry sign "$registry" "$work/root.pub" "$1" "$2" --expires-in-days 1; }
expect_failure "signing needs a repository key listed in root.json" "not a repository key" sign "$work/rogue.seed" "$work/site-rogue"
expect_success "signing with the listed repository key" sign "$work/repository.seed" "$work/site"
verify() { "$builder" registry verify-signed "$work/site" "$work/root.pub"; }
expect_success "the signed registry verifies" verify

native_entry="$work/site/packages/example/test/native/1.0.0.json"
cp "$native_entry" "$work/entry-original.json"
sed -i 's/"size":\([0-9]*\)/"size":1\1/' "$native_entry"
expect_failure "an entry altered after signing is refused" "not listed\|hash\|digest" verify
cp "$work/entry-original.json" "$native_entry"
rm "$native_entry.sig"
expect_failure "an unsigned entry is refused" "No such file" verify
cp "$work/site/packages/example/test/wasm/1.0.0.json.sig" "$native_entry.sig"
expect_failure "an entry carrying another entry's signature is refused" "not made by a trusted key" verify
rm "$native_entry.sig"
cp "$work/entry-original.json" "$work/site/packages/example/test/native/extra.json"
expect_failure "an unlisted file is refused" "not listed" verify
rm "$work/site/packages/example/test/native/extra.json"
sign_other=$(mktemp -d)
"$builder" registry sign "$registry" "$work/root.pub" "$work/repository.seed" "$sign_other/site" --expires-in-days 1 >/dev/null
cp "$sign_other/site/packages/example/test/native/1.0.0.json.sig" "$native_entry.sig"
expect_success "the restored signature verifies again" verify
rm -rf "$sign_other"

# ---- Root versions -------------------------------------------------------------

# A device that knows an older root key reads each version from roots/. The
# published directory must always hold the whole chain.
expect_success "the current root is published at its own version" \
  cmp "$work/site/root.json" "$work/site/roots/1.json"
mv "$work/site/roots/1.json" "$work/saved-root.json"
expect_failure "a site without its root version is refused" "no signed document" verify
mv "$work/saved-root.json" "$work/site/roots/1.json"
expect_success "the restored root version verifies again" verify

rotated="$work/rotated"
approved="$work/approved"
cp -R "$registry" "$rotated"
cp -R "$registry" "$approved"
check_rotated() { "$builder" registry check "$rotated" --previous "$approved"; }
retire_root() { # <version>: keep the current root, unchanged, as a retired version
  mkdir -p "$rotated/roots"
  mv "$rotated/root.json" "$rotated/roots/$1.json"
  mv "$rotated/root.json.sig" "$rotated/roots/$1.json.sig"
}
"$builder" key generate "$work/next-root.seed" "$work/next-root.pub" --suite "$suite" >/dev/null
retire_root 1
"$builder" registry root "$work/root.seed" test-root "$work/repository.pub" test-repository 2 \
  "$rotated/root.json" --next-root-public-key "$work/next-root.pub" --next-root-id next-root >/dev/null
expect_success "the old root key announces the new one" check_rotated
mv "$rotated/roots" "$work/saved-roots"
expect_failure "a new root without the published one is refused" "roots/1.json" check_rotated
mv "$work/saved-roots" "$rotated/roots"
retire_root 2
"$builder" registry root "$work/next-root.seed" next-root "$work/repository.pub" test-repository 3 \
  "$rotated/root.json" >/dev/null
expect_success "the new root key signs the next version" check_rotated
cp "$work/next-root.pub" "$rotated/root.pub"
expect_success "the committed root check follows the root versions" \
  bash "$root/tools/check_root.sh" "$rotated" "$("$builder" registry fingerprint "$rotated/root.pub")"
expect_success "publication signs with the new root key" \
  "$builder" registry sign "$rotated" "$work/next-root.pub" "$work/repository.seed" "$work/site-rotated" --expires-in-days 1
expect_success "publication keeps every root version" \
  test -f "$work/site-rotated/roots/1.json" -a -f "$work/site-rotated/roots/2.json.sig" -a -f "$work/site-rotated/roots/3.json"
mkdir "$work/saved-version"
mv "$rotated/roots/2.json" "$rotated/roots/2.json.sig" "$work/saved-version/"
expect_failure "a gap in the root versions is refused" "must follow version" check_rotated

# ---- Published entries are immutable -------------------------------------------

previous="$work/previous"
cp -R "$registry" "$previous"
published="$registry/packages/example/test/wasm/1.0.0.json"
expect_success "an unchanged entry is accepted" check --previous "$previous"
mv "$published" "$work/saved-entry.json"
expect_failure "deleting a published version is refused" "No such file" check --previous "$previous"
mv "$work/saved-entry.json" "$published"
expect_success "the restored entry is accepted" check --previous "$previous"

# ---- Package submission (tools/submit.sh, tools/propose_submission.sh) -------

# A registry checkout with the submission tools. Its validate.sh checks the
# local archives instead of downloading every entry's archive.
submission="$work/submission"
mkdir -p "$submission/tools"
cp -R "$registry/packages" "$submission/"
cp "$root/tools/submit.sh" "$root/tools/propose_submission.sh" "$root/tools/report_submission.sh" "$submission/tools/"
cp -R "$root/claims" "$submission/"
printf '#!/usr/bin/env bash\nexit 0\n' > "$submission/tools/check_namespace_ownership.sh"
cat > "$submission/tools/validate.sh" <<'VALIDATE'
#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
previous="$(mktemp -d)"
trap 'rm -rf "$previous"' EXIT
git archive HEAD | tar -x -C "$previous"
"$XILA_PACKAGE" registry check . --previous "$previous" --archives "$SUBMISSION_TEST_ARCHIVES"
VALIDATE
# shellcheck disable=SC2016
printf '#!/usr/bin/env bash\necho "$XILA_PACKAGE"\n' > "$submission/tools/xila-package.sh"
git init -q --bare "$work/submission-origin.git"
git -C "$submission" init -q -b main
git -C "$submission" config user.name test
git -C "$submission" config user.email test@example.com
git -C "$submission" remote add origin "$work/submission-origin.git"
git -C "$submission" add -A
git -C "$submission" commit -q -m "registry"
git -C "$submission" push -q origin main

# A release of example.test.release whose signed manifest names its source
# repository, as a GitHub release would publish it.
release_source="$work/source-release-2"
"$builder" bundle init "$release_source" example.test.release 2.0.0 wasm32-wasip1 --xila-version 0.1 --standalone >/dev/null
printf 'test payload release' > "$release_source/executables/main.wasm"
name_source "$release_source" https://github.com/Example/Release
"$builder" bundle build "$release_source" "$work/release.app" --signing-key "$work/release.seed" >/dev/null
release_name="example.test.release-2.0.0-wasm32-wasip1.xpk"
mkdir -p "$work/submission-archives"
"$builder" bundle archive "$work/release.app" "$work/submission-archives/$release_name" >/dev/null
cp "$archives"/*.xpk "$work/submission-archives/"
release_archive="$work/submission-archives/$release_name"
release_url="https://github.com/example/release/releases/download/v2.0.0/$release_name"

submit() { # <archive URL> [<archive>] [NAME=value ...]
  local url="$1" archive="${2:-$release_archive}"
  shift 2 || shift $#
  git -C "$submission" reset -q --hard
  git -C "$submission" clean -q -fd
  env XILA_PACKAGE="$builder" SUBMISSION_TEST_ARCHIVES="$work/submission-archives" \
    SUBMISSION_ARCHIVE_URL="$url" SUBMISSION_ARCHIVE_SHA256= \
    SUBMISSION_PUBLIC_KEY="$public_key" SUBMISSION_SUBMITTER=submitter "$@" \
    bash "$submission/tools/submit.sh" "$work/submission-work" --archive "$archive"
}
outcome() { # <expected outcome> <command...>: the command writes result.json
  local expected="$1"; shift
  "$@" || true
  [[ "$(jq -r '.outcome' "$work/submission-work/result.json")" == "$expected" ]] \
    || { jq . "$work/submission-work/result.json"; return 1; }
}

expect_success "a new version signed with the current package key from its source repository is automatic" \
  outcome automatic submit "$release_url"
expect_success "the automatic submission adds the entry only" \
  test "$(jq -c '.files' "$work/submission-work/result.json")" = '["packages/example/test/release/2.0.0.json"]'
mkdir -p "$work/propose"
propose() {
  : > "$work/propose/output"
  (cd "$submission" && env GITHUB_REPOSITORY=example/registry SUBMISSION_DRY_RUN=true \
    XILA_PACKAGE="$builder" \
    bash tools/propose_submission.sh "$work/submission-work" "$work/propose/output")
}
propose_prepared() {
  git -C "$submission" reset -q --hard && git -C "$submission" clean -q -fd && propose \
    && grep -q "^state=dry-run" "$work/propose/output"
}
expect_success "the prepared submission commits on a dry run" propose_prepared
expect_success "the dry-run commit adds the entry only" \
  test "$(git -C "$submission" show --name-status --format= HEAD)" = "A	packages/example/test/release/2.0.0.json"
git -C "$submission" reset -q --hard HEAD~1
mkdir -p "$work/submission-work/files/keys/developers"
printf '{}' > "$work/submission-work/files/keys/developers/extra.json"
expect_failure "a submission with an unlisted file is not proposed" "differ from the listed files" propose
rm "$work/submission-work/files/keys/developers/extra.json"
jq '.files += ["keys/developers/extra.json"]' "$work/submission-work/result.json" > "$work/result.json"
cp "$work/result.json" "$work/submission-work/result.json"
printf '{}' > "$work/submission-work/files/keys/developers/extra.json"
expect_failure "a submission can add only the entry" "may add only its entry" propose
rm -r "$work/submission-work/files/keys"
mkdir -p "$work/submission-work/files/withdrawals/example/test/release"
printf '{"reason":"text"}' > "$work/submission-work/files/withdrawals/example/test/release/1.0.0.json"
jq '.files |= map(if startswith("keys/") then "withdrawals/example/test/release/1.0.0.json" else . end)' \
  "$work/result.json" > "$work/submission-work/result.json"
expect_failure "a submission cannot withdraw a version" "may add only its entry" propose

# The pinned xila-package binary is verified against its committed digest
# before it runs (issue #24).
expect_failure "a binary that is not the pinned one is refused" "digest mismatch" \
  bash "$root/tools/xila-package.sh" --verify /bin/true
ln -s /bin/true "$work/link"
expect_failure "a symlink is not accepted as the binary" "not an executable regular file" \
  bash "$root/tools/xila-package.sh" --verify "$work/link"
expect_success "a local XILA_PACKAGE override is printed without verification" \
  test "$(XILA_PACKAGE="$builder" bash "$root/tools/xila-package.sh")" = "$builder"

# The propose job validates the final tree offline (issue #24): an entry that
# does not sit at its own path is refused after the commit, before anything is
# pushed, recorded or merged.
outcome automatic submit "$release_url"
tampered="$work/submission-work/files/packages/example/test/release/2.0.0.json"
jq -c '.version = "9.9.9"' "$tampered" > "$work/changed.json" && cp "$work/changed.json" "$tampered"
git -C "$submission" reset -q --hard && git -C "$submission" clean -q -fd
expect_failure "the final tree is checked offline before it is proposed" 'expected .*path\|must be at\|not canonical' propose
git -C "$submission" reset -q --hard origin/main

# A stub gh for the supersede tests (issue #25): it logs every call and answers
# an open pull request on the submission branch, with the head commit read
# from the local origin. GH_STUB_MODE=fork answers a cross-repository pull
# request and GH_STUB_MODE=mismatch a pull request whose head moved; neither
# must be superseded.
mkdir -p "$work/bin"
cat > "$work/bin/gh" <<'STUB'
#!/usr/bin/env bash
echo "gh $*" >> "${GH_STUB_LOG:?GH_STUB_LOG is not set}"
case "$*" in
  *"pr list"*)
    branch=""
    previous=""
    for argument in "$@"; do
      if [[ "$previous" == "--head" ]]; then branch="$argument"; fi
      previous="$argument"
    done
    branch_sha="$(git ls-remote --heads origin "refs/heads/$branch" | cut -f1)"
    cross=false login="app/github-actions" is_bot=true head_oid="$branch_sha"
    case "${GH_STUB_MODE:-review}" in
      fork) cross=true login="someone" is_bot=false head_oid="0000" ;;
      mismatch) head_oid="deadbeef" ;;
    esac
    printf '[{"url":"https://example.test/pr/1","body":"<!-- package-submission-outcome: review -->\\nA maintainer must review it","isCrossRepository":%s,"author":{"login":"%s","is_bot":%s},"headRefOid":"%s"}]\n' \
      "$cross" "$login" "$is_bot" "$head_oid"
    ;;
  *"pr merge"*)
    # The first command merges, but its answer is lost.
    if [[ "${GH_STUB_MODE:-}" == lost-answer ]]; then
      if [[ "$(grep -c "pr merge" "$GH_STUB_LOG")" == 1 ]]; then /usr/bin/git push -q origin HEAD:main; fi
      exit 1
    fi
    ;;
  *"pr view"*)
    if [[ "${GH_STUB_MODE:-}" != lost-answer ]]; then
      printf 'OPEN\n'
    elif [[ "$(grep -c "pr view" "$GH_STUB_LOG")" == 1 ]]; then
      exit 1
    else
      printf 'MERGED\n'
    fi
    ;;
  *) printf 'https://example.test/pr/2\n' ;;
esac
STUB
chmod +x "$work/bin/gh"
# A logging git wrapper, so the tests can assert on the pushes (the branch
# delete uses --force-with-lease, not gh).
cat > "$work/bin/git" <<'STUB'
#!/usr/bin/env bash
echo "git $*" >> "${GH_STUB_LOG:?GH_STUB_LOG is not set}"
if [[ "${GH_STUB_MODE:-}" == stale-lease ]]; then
  for argument in "$@"; do
    if [[ "$argument" == --force-with-lease=* ]]; then
      reference="${argument#--force-with-lease=}"
      /usr/bin/git push --quiet --force origin "main:${reference%:*}" || exit
      break
    fi
  done
fi
exec /usr/bin/git "$@"
STUB
chmod +x "$work/bin/git"
propose_full() { # A real (non-dry) run against the local origin, with the stub gh.
  : > "$work/propose/output"
  : > "$work/gh.log"
  (cd "$submission" && env GITHUB_REPOSITORY=example/registry SUBMISSION_DRY_RUN=false GH_TOKEN=dummy \
    XILA_PACKAGE="$builder" PATH="$work/bin:$PATH" GH_STUB_LOG="$work/gh.log" GH_STUB_MODE="${GH_STUB_MODE:-review}" \
    bash tools/propose_submission.sh "$work/submission-work" "$work/propose/output")
}
absent() { # <pattern> <file>: succeeds when the pattern is not in the file
  ! grep -q -- "$1" "$2"
}

# An automatic submission finds the open review pull request on its branch,
# deletes the branch, comments, closes the pull request and continues to the merge.
# The branch first points at a diverging commit, so the delete must use the
# lease on the commit that was read, and the push must replace the branch.
outcome automatic submit "$release_url"
empty_tree="$(git -C "$submission" hash-object -t tree /dev/null)"
diverging="$(git -C "$submission" commit-tree "$empty_tree" -m diverging)"
git -C "$submission" push -q --force origin "$diverging:refs/heads/submission/example.test.release/2.0.0"
git -C "$submission" reset -q --hard origin/main && git -C "$submission" clean -q -fd
expect_success "an automatic submission supersedes the review pull request and merges" propose_full
expect_success "the superseded pull request is commented" \
  grep -q "pr comment https://example.test/pr/1" "$work/gh.log"
expect_success "the superseded pull request is closed" \
  grep -q "pr close https://example.test/pr/1" "$work/gh.log"
expect_success "the branch is deleted with a lease on the commit that was read" \
  grep -q -- "--force-with-lease=refs/heads/submission/example.test.release/2.0.0:$diverging" "$work/gh.log"
expect_success "the branch is deleted before the comment and the close follow" \
  test "$(sed -nE 's/^git .* --force-with-lease=.*$/delete/p; s/^gh pr (comment|close) https:\/\/example\.test\/pr\/1 .*$/\1/p' "$work/gh.log")" \
  = $'delete\ncomment\nclose'
expect_success "the diverging branch head is replaced by the new submission" \
  test "$(git -C "$submission" ls-remote --heads origin refs/heads/submission/example.test.release/2.0.0 | cut -f1)" = "$(git -C "$submission" rev-parse HEAD)"
expect_success "the automatic submission merges after the supersede" \
  grep -q '^state=merged' "$work/propose/output"
git -C "$submission" push -q origin --delete refs/heads/submission/example.test.release/2.0.0
git -C "$submission" reset -q --hard origin/main

# Move the branch after the pull request head check but before the leased delete.
outcome automatic submit "$release_url"
git -C "$submission" push -q origin "$diverging:refs/heads/submission/example.test.release/2.0.0"
git -C "$submission" reset -q --hard origin/main && git -C "$submission" clean -q -fd
GH_STUB_MODE=stale-lease expect_failure "a changed branch fails the deletion lease" "stale info" propose_full
expect_success "the changed branch still points at the replacement commit" \
  test "$(git -C "$submission" ls-remote --heads origin refs/heads/submission/example.test.release/2.0.0 | cut -f1)" = "$(git -C "$submission" rev-parse main)"
expect_success "a failed lease leaves the pull request open" absent "pr close" "$work/gh.log"
expect_success "a failed lease leaves the pull request uncommented" absent "pr comment" "$work/gh.log"
git -C "$submission" push -q origin --delete refs/heads/submission/example.test.release/2.0.0
git -C "$submission" reset -q --hard origin/main

# A pull request from a fork on the same branch name is not superseded.
outcome automatic submit "$release_url"
git -C "$submission" push -q origin main:refs/heads/submission/example.test.release/2.0.0
git -C "$submission" reset -q --hard origin/main && git -C "$submission" clean -q -fd
GH_STUB_MODE=fork expect_success "an automatic submission does not supersede a fork pull request" propose_full
expect_success "a fork pull request keeps the submission pending" \
  grep -q '^state=pending' "$work/propose/output"
expect_success "a fork pull request is not closed" absent "pr close" "$work/gh.log"
git -C "$submission" push -q origin --delete refs/heads/submission/example.test.release/2.0.0
git -C "$submission" reset -q --hard origin/main

# A pull request whose head no longer matches the branch commit is not
# superseded either.
outcome automatic submit "$release_url"
git -C "$submission" push -q origin main:refs/heads/submission/example.test.release/2.0.0
git -C "$submission" reset -q --hard origin/main && git -C "$submission" clean -q -fd
GH_STUB_MODE=mismatch expect_success "an automatic submission does not supersede a moved pull request head" propose_full
expect_success "a moved head keeps the submission pending" \
  grep -q '^state=pending' "$work/propose/output"
expect_success "a moved head is not closed" absent "pr close" "$work/gh.log"
expect_success "a moved head does not delete the branch" absent -- "--force-with-lease" "$work/gh.log"
git -C "$submission" push -q origin --delete refs/heads/submission/example.test.release/2.0.0
git -C "$submission" reset -q --hard origin/main

# A submission for review never closes or deletes anything: it stays pending.
outcome review submit "https://example.com/releases/$release_name"
git -C "$submission" push -q origin main:refs/heads/submission/example.test.release/2.0.0
git -C "$submission" reset -q --hard origin/main && git -C "$submission" clean -q -fd
expect_success "a review submission stays pending on an existing branch" propose_full
expect_success "the pending state is reported" grep -q '^state=pending' "$work/propose/output"
expect_success "a review submission does not close the pull request" absent "pr close" "$work/gh.log"
expect_success "a review submission does not delete the branch" absent -- "--force-with-lease" "$work/gh.log"
expect_success "a review submission does not push a branch deletion" absent -- ":refs/heads/" "$work/gh.log"
git -C "$submission" push -q origin --delete refs/heads/submission/example.test.release/2.0.0
git -C "$submission" reset -q --hard origin/main

expect_success "an archive outside the source repository waits for a review" \
  outcome review submit "https://example.com/releases/$release_name"
expect_success "the review names the reason" \
  grep -q "not a GitHub release asset" "$work/submission-work/result.json"
expect_success "a release of another repository waits for a review" \
  outcome review submit "https://github.com/someone/else/releases/download/v2.0.0/$release_name"

# ---- Source repository and stopped merges (package_manager#212) ----------------

# The package key signs the source, so the holder of a stolen key can name a
# repository of their own and release the archive there.
moved_source="$work/source-moved"
moved_name="example.test.release-3.0.0-wasm32-wasip1.xpk"
moved_url="https://github.com/someone/else/releases/download/v3.0.0/$moved_name"
"$builder" bundle init "$moved_source" example.test.release 3.0.0 wasm32-wasip1 --xila-version 0.1 --standalone >/dev/null
printf 'test payload moved' > "$moved_source/executables/main.wasm"
name_source "$moved_source" https://github.com/someone/else
"$builder" bundle build "$moved_source" "$work/moved.app" --signing-key "$work/release.seed" >/dev/null
"$builder" bundle archive "$work/moved.app" "$work/submission-archives/$moved_name" >/dev/null
reasons_are() { test "$(jq -r '.reasons[]' "$work/submission-work/result.json")" = "$1"; }
expect_success "a version that names another source repository waits for a review" \
  outcome review submit "$moved_url" "$work/submission-archives/$moved_name"
expect_success "the review names the change of the source as the only reason" \
  reasons_are "the source repository differs from the one of the latest version 1.0.0.json (https://github.com/Example/Release)"
# After the review, the latest version gives the source.
git -C "$submission" add -A
git -C "$submission" commit -q -m "reviewed change of the source"
expect_success "the latest version gives the expected source" outcome review submit "$release_url"
git -C "$submission" reset -q --hard origin/main

stop() { # <message>
  mkdir -p "$submission/stopped"
  printf '%s' "$1" > "$submission/stopped/example.test.release"
  git -C "$submission" add stopped
  git -C "$submission" commit -q -m "stop example.test.release"
}
stop $'Key rotation in progress.\nWrite to issue 1.\n'
expect_success "a stopped package waits for a review" outcome review submit "$release_url"
expect_success "the submitter gets the message of the stop" \
  reasons_are "the automatic merges of this package are stopped: Key rotation in progress. Write to issue 1. "
expect_success "the name of a stopped package is accepted" bash "$root/tools/check_stopped.sh" "$submission"
for wrong in example.test.release.txt example.test.unknown Example.test.release; do
  printf '' > "$submission/stopped/$wrong"
  expect_failure "stopped/$wrong is refused" "stops nothing" bash "$root/tools/check_stopped.sh" "$submission"
  rm "$submission/stopped/$wrong"
done
git -C "$submission" reset -q --hard origin/main
stop ""
expect_success "an empty file is sufficient to stop a package" outcome review submit "$release_url"
git -C "$submission" reset -q --hard origin/main

# The stop reaches main after the submission was prepared.
outcome automatic submit "$release_url"
git -C "$submission" reset -q --hard && git -C "$submission" clean -q -fd
stop "Key rotation in progress."
git -C "$submission" push -q origin HEAD:main
git -C "$submission" reset -q --hard HEAD~1
expect_success "a stop that arrives before the merge is read" propose_full
expect_success "the stopped submission is reported" grep -q '^state=stopped' "$work/propose/output"
expect_success "the stopped submission is not merged" absent "pr merge" "$work/gh.log"
expect_success "the pull request gets the message of the stop" \
  grep -q "pr comment https://example.test/pr/2 .*Key rotation in progress" "$work/gh.log"
restore_main() {
  git -C "$submission" reset -q --hard HEAD~1
  git -C "$submission" push -q --force origin HEAD:main
  git -C "$submission" push -q origin --delete refs/heads/submission/example.test.release/2.0.0
}
restore_main

change_main_after_validation() { # <new file>
  outcome automatic submit "$release_url"
  git -C "$submission" reset -q --hard && git -C "$submission" clean -q -fd
  mkdir -p "$submission/$(dirname "$1")"
  printf '{}' > "$submission/$1"
  git -C "$submission" add "$1"
  git -C "$submission" commit -q -m "change main"
  git -C "$submission" push -q origin HEAD:main
  git -C "$submission" reset -q --hard HEAD~1
}
for changed in rotations/example/test/release/2.json packages/example/test/release/1.5.0.json; do
  change_main_after_validation "$changed"
  expect_success "$changed on main after the validation is read" propose_full
  expect_success "the old decision is reported" grep -q '^state=stopped' "$work/propose/output"
  expect_success "the old decision is not merged" absent "pr merge" "$work/gh.log"
  expect_success "the pull request gets the reason" grep -q "changed on main after the validation" "$work/gh.log"
  restore_main
done
change_main_after_validation packages/example/test/wasm/1.5.0.json
expect_success "a change of another package is accepted" propose_full
expect_success "a change of another package does not stop the merge" grep -q '^state=merged' "$work/propose/output"
restore_main

# The first attempt merges, but both commands of gh fail.
outcome automatic submit "$release_url"
git -C "$submission" reset -q --hard && git -C "$submission" clean -q -fd
GH_STUB_MODE=lost-answer expect_success "a merge without an answer is tried again" propose_full
expect_success "a merge without an answer is reported as merged" grep -q '^state=merged' "$work/propose/output"
expect_success "the entry of the pull request on main gives no comment" absent "pr comment" "$work/gh.log"
restore_main

# The device installer treats every target except wasm32-* as native code.
for native_target in thumbv7em-none-eabi wasm64-unknown-unknown; do
  case "$native_target" in
    wasm64-*) native_executable=executables/main.wasm ;;
    *) native_executable=executables/main.bin ;;
  esac
  native_source="$work/source-$native_target"
  "$builder" bundle init "$native_source" example.test.release 2.0.0 "$native_target" --xila-version 0.1 --standalone >/dev/null
  write_executable "$native_source/$native_executable" "test payload native"
  name_source "$native_source" https://github.com/Example/Release
  "$builder" bundle build "$native_source" "$work/$native_target.app" --signing-key "$work/release.seed" >/dev/null
  native_name="example.test.release-2.0.0-$native_target.xpk"
  "$builder" bundle archive "$work/$native_target.app" "$work/submission-archives/$native_name" >/dev/null
  expect_success "a new version for $native_target waits for a review" \
    outcome review submit "https://github.com/example/release/releases/download/v2.0.0/$native_name" \
    "$work/submission-archives/$native_name"
  expect_success "the review of $native_target names native code as the only reason" \
    test "$(jq -c '.reasons' "$work/submission-work/result.json")" = '["a maintainer reviews native executables"]'
done
expect_success "an archive on the GitHub Pages site of the source repository is automatic" \
  outcome automatic submit "https://example.github.io/Release/packages/example.test.release/2.0.0/$release_name"
expect_success "the entry records the GitHub Pages URL" \
  test "$(jq -r '.archive.url' "$work/submission-work/files/packages/example/test/release/2.0.0.json")" \
  = "https://example.github.io/Release/packages/example.test.release/2.0.0/$release_name"
expect_success "an archive on the GitHub Pages site of another repository waits for a review" \
  outcome review submit "https://someone.github.io/else/packages/example.test.release/2.0.0/$release_name"
expect_success "a percent sign in a GitHub Pages path waits for a review" \
  outcome review submit "https://example.github.io/Release/packages/example.test.release/2.0.0%2f/$release_name"
expect_success "a percent sign in a release path waits for a review" \
  outcome review submit "https://github.com/example/release/releases/download/v2.0.0%2f/$release_name"
expect_success "a matching SHA-256 is accepted" \
  outcome automatic submit "$release_url" "$release_archive" \
  SUBMISSION_ARCHIVE_SHA256="$(sha256sum "$release_archive" | cut -d ' ' -f 1 | tr a-f A-F)"
expect_success "a different SHA-256 is refused" \
  outcome invalid submit "$release_url" "$release_archive" SUBMISSION_ARCHIVE_SHA256="$(printf '0%.0s' {1..64})"
expect_success "a published version is a duplicate" \
  outcome duplicate submit "https://example.com/releases/example.test.wasm-1.0.0-wasm32-wasip1.xpk" \
  "$archives/example.test.wasm-1.0.0-wasm32-wasip1.xpk" SUBMISSION_PUBLIC_KEY="$(key_text "$work/wasm.pub")"
expect_success "an archive signed with a different key is refused" \
  outcome invalid submit "$release_url" "$release_archive" SUBMISSION_PUBLIC_KEY="$(key_text "$work/native.pub")"
expect_success "a missing public key is refused" \
  outcome invalid submit "$release_url" "$release_archive" SUBMISSION_PUBLIC_KEY=

# First publications always need review, even with a matching release URL.
first_publication() { # <identifier>
  local identifier="$1" archive_name="$1-1.0.0-wasm32-wasip1.xpk"
  local source="$work/source-$identifier"
  "$builder" key generate "$source.seed" "$source.pub" --suite "$suite" >/dev/null
  "$builder" bundle init "$source" "$identifier" 1.0.0 wasm32-wasip1 --xila-version 0.1 --standalone >/dev/null
  printf 'test payload new' > "$source/executables/main.wasm"
  "$builder" bundle build "$source" "$source.app" --signing-key "$source.seed" >/dev/null
  "$builder" bundle archive "$source.app" "$work/submission-archives/$archive_name" >/dev/null
}
first_publication io.github.submitter.tool
new_name="io.github.submitter.tool-1.0.0-wasm32-wasip1.xpk"
new_url="https://github.com/submitter/tool/releases/download/v1.0.0/$new_name"
new_public_key="$(key_text "$work/source-io.github.submitter.tool.pub")"
expect_success "a first GitHub package waits for review" \
  outcome review submit "$new_url" "$work/submission-archives/$new_name" SUBMISSION_PUBLIC_KEY="$new_public_key"
expect_success "a first publication adds a single entry" \
  test "$(jq -c '.files' "$work/submission-work/result.json")" = '["packages/io/github/submitter/tool/1.0.0.json"]'
expect_success "an io.github namespace of another account is refused" \
  outcome invalid submit "$new_url" "$work/submission-archives/$new_name" \
  SUBMISSION_PUBLIC_KEY="$new_public_key" SUBMISSION_SUBMITTER=someone-else

first_publication dev.xila.test
official_name="dev.xila.test-1.0.0-wasm32-wasip1.xpk"
official_url="https://github.com/xila-project/applications/releases/download/xila.test-v1.0.0/$official_name"
expect_success "a first official package waits for review after the domain proof check" \
  outcome review submit "$official_url" "$work/submission-archives/$official_name" \
  SUBMISSION_PUBLIC_KEY="$(key_text "$work/source-dev.xila.test.pub")"

refused() { # <pattern> <NAME=value ...>: refused before any download
  local pattern="$1"; shift
  outcome invalid submit "$release_url" "$release_archive" "$@" \
    && grep -q -- "$pattern" "$work/submission-work/result.json"
}
for url in "http://github.com/a/b/releases/download/v1/a.xpk" "https://127.0.0.1/a.xpk" "https://localhost/a.xpk" \
  "https://0x7f.1/a.xpk" "https://0xa9.0xfe.0xa9.0xfe/a.xpk" "https://0251.254.169.254/a.xpk" "https://metadata.internal/a.xpk" \
  "https://example.com:8443/a.xpk" "https://user@example.com/a.xpk" "https://example.com/a.xpk?x=1" \
  "https://example.com/a/../b.xpk" "https://example.com/a.zip" "https://example.com/a.xpk
https://example.com/b.xpk" "https://example.com/\$(id).xpk"; do
  expect_success "the archive URL $(printf '%q' "$url") is refused" \
    refused "archive URL must be" SUBMISSION_ARCHIVE_URL="$url"
done
expect_success "an invalid SHA-256 is refused" refused "SHA-256 must be" SUBMISSION_ARCHIVE_SHA256=1234
# shellcheck disable=SC2016 # A literal command substitution, as untrusted input.
expect_success "an invalid public key is refused" refused "public key must be" SUBMISSION_PUBLIC_KEY='$(id)'

# The submitted key must be the canonical <suite>:<base64 payload> text. A
# padding bit that is not zero gives another text for the same key. The base64
# tool of the runner or the comparison with the entry refuses it.
alphabet=ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/
last_digit="${public_key:${#public_key}-3:1}"
before_last_digit="${alphabet%%"$last_digit"*}"
alias_key="${public_key::${#public_key}-3}${alphabet:${#before_last_digit}+1:1}=="
expect_success "a raw base64 key is refused" \
  refused "a raw base64 key is not accepted" SUBMISSION_PUBLIC_KEY="$(tail -c +2 "$work/release.pub" | head -c 32 | base64 -w0)"
expect_success "a key of an unsupported suite is refused" \
  refused "public key must be <suite>" SUBMISSION_PUBLIC_KEY="ml-dsa-44:${public_key#*:}"
expect_success "a key without a suite is refused" \
  refused "public key must be <suite>" SUBMISSION_PUBLIC_KEY="${public_key#*:}"
expect_success "a key with an empty suite is refused" \
  refused "public key must be <suite>" SUBMISSION_PUBLIC_KEY=":${public_key#*:}"
expect_success "a key with a payload that is not base64 is refused" \
  refused "not valid base64" SUBMISSION_PUBLIC_KEY="${public_key::${#public_key}-4}!!!="
expect_success "a key of the wrong length is refused" \
  refused "not a valid $suite key" SUBMISSION_PUBLIC_KEY="${public_key::${#public_key}-8}"
expect_success "a key with a different suite than its length is refused" \
  refused "not a valid ed25519 key" SUBMISSION_PUBLIC_KEY="ed25519:${public_key#*:}"
expect_success "a key whose base64 text is not canonical is refused" \
  refused "not valid base64\|not in canonical form" SUBMISSION_PUBLIC_KEY="$alias_key"

report_refused() {
  local status=0
  bash "$submission/tools/report_submission.sh" "$work/submission-work" "$work/report.md" >/dev/null || status=$?
  [[ $status -eq 1 ]] && grep -q "was refused" "$work/report.md" && ! grep -Fq '$(id)' "$work/report.md"
}
expect_success "a refused submission is reported without backticks from the input" report_refused

# ---- Presentation documents (tools/check_presentation.sh) ---------------------

# The first cases stop before the builder, so `false` stands in for it.
presentation="$work/presentation"
mkdir -p "$presentation/readmes"
check_presentation() { bash "$root/tools/check_presentation.sh" false "$presentation/$1" "$presentation/readmes"; }
printf '{"format_version":1,"name":"example.test.wasm","version":"1.0.0","readme":null,"icon":null}' > "$presentation/none.json"
expect_success "a document without a README downloads nothing" check_presentation none.json
printf '{"readme":' > "$presentation/broken.json"
expect_failure "a document that is not JSON is refused" "cannot read the README URL" check_presentation broken.json
printf '{"readme":"https://example.com/README.md"}' > "$presentation/string.json"
expect_failure "a README that is not an object is refused" "cannot read the README URL" check_presentation string.json
printf '{"readme":{"url":"http://example.com/o/r/%s/README.md","size":1,"sha256":"%s"}}' \
  "$(printf 'a%.0s' {1..40})" "$(printf 'a%.0s' {1..64})" > "$presentation/http.json"
expect_failure "a README URL that is not HTTPS is refused" "must be HTTPS" check_presentation http.json

# The next cases use the pinned builder. A stub `curl` serves a fixture file as
# the README, so the cases need no network. The stub ignores the URL and the
# download limits: the builder checks the content.
stub="$work/stub"
mkdir -p "$stub"
cat > "$stub/curl" <<'STUB'
#!/usr/bin/env bash
# Copy the fixture to the --output file and report HTTP status 200.
while [[ $# -gt 0 ]]; do
  if [[ "$1" == --output ]]; then output="$2"; shift; fi
  shift
done
cp -- "$STUB_README" "$output"
printf '200'
STUB
chmod 755 "$stub/curl"
readme_url="https://raw.githubusercontent.com/xila-project/applications/$(printf 'a%.0s' {1..40})/executables/calculator/README.md"
schema_url=https://raw.githubusercontent.com/xila-project/package_manager/main/schemas/package-presentation.schema.json
printf 'A calculator for Xila.\n' > "$presentation/pinned.md"
pinned_digest="$(sha256sum "$presentation/pinned.md" | cut -d ' ' -f 1)"
printf '{"$schema":"%s","format_version":1,"name":"dev.xila.calculator","version":"0.6.0","readme":{"url":"%s","size":%s,"sha256":"%s"},"icon":null}' \
  "$schema_url" "$readme_url" "$(stat -c %s "$presentation/pinned.md")" "$pinned_digest" > "$presentation/pinned.json"
check_served() { # <served README file>
  STUB_README="$presentation/$1" PATH="$stub:$PATH" \
    bash "$root/tools/check_presentation.sh" "$builder" "$presentation/pinned.json" "$presentation/readmes"
}
expect_success "a README that matches its document is accepted" check_served pinned.md
printf 'A calculator for Xila!\n' > "$presentation/changed.md"
expect_failure "a README that differs by one byte is refused" \
  "the README does not match the presentation document" check_served changed.md
head -c 32769 /dev/zero | tr '\0' a > "$presentation/large.md"
expect_failure "a README larger than 32 KiB is refused" "file exceeds its size limit" check_served large.md

if [[ $failures -ne 0 ]]; then
  printf '%s validation test(s) failed\n' "$failures" >&2
  exit 1
fi
echo "All validation tests passed"
