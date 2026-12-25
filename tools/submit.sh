#!/usr/bin/env bash
# Prepare the registry change for one released package archive.
#
# usage: tools/submit.sh <work-directory> [--archive <file>]
#   Reads the submission from environment variables. Their values are
#   untrusted (they come from an issue form): this script only compares them
#   with fixed patterns and passes them as arguments, never as code.
#
#   SUBMISSION_ARCHIVE_URL     HTTPS URL of the released .xpk (required)
#   SUBMISSION_ARCHIVE_SHA256  SHA-256 of the archive, or HTTPS URL of its
#                              .sha256 file (optional)
#   SUBMISSION_PUBLIC_KEY      suite-tagged package public key (required), as
#                              written in registry entries and in the
#                              Applications key pins: <suite>:<base64 payload>,
#                              for example ed25519+slh-dsa-sha2-128s:<base64>
#   SUBMISSION_SUBMITTER       GitHub account that submitted (from GitHub,
#                              not from the form; used for io.github.<account>)
#
#   --archive <file> uses a local copy of the archive instead of downloading
#   it (tests). The entry still records SUBMISSION_ARCHIVE_URL.
#
# The registry checkout must be clean. On success the new files are in the
# checkout (not committed) and copied to <work-directory>/files/. The script
# writes <work-directory>/result.json in every case where it reaches a
# decision:
#   outcome     automatic | review | duplicate | invalid
#   message     one-line explanation
#   identifier, version, entry, files[], reasons[] (when known)
# Outcome "automatic" means that the conditions for an automatic merge hold
# (issue #21); "review" means that a maintainer must review the pull request.
# Exit status: 0 for automatic or review, 1 for duplicate or invalid. Other
# failures (for example no network to install xila-package) exit without
# result.json.
#
# The archive is only parsed and verified by xila-package; nothing from it is
# built or executed.
set -euo pipefail

work="${1:?usage: submit.sh <work-directory> [--archive <file>]}"
shift
local_archive=""
if [[ $# -ge 2 && "$1" == "--archive" ]]; then
  local_archive="$2"
fi

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"
mkdir -p "$work"
work="$(cd "$work" && pwd)"
rm -rf "$work/files" "$work/download" "$work/result.json" "$work/entry.json" "$work/entry.error" \
  "$work/package.pub" "$work/validate.log"
mkdir -p "$work/files" "$work/download"

url="${SUBMISSION_ARCHIVE_URL:-}"
digest="${SUBMISSION_ARCHIVE_SHA256:-}"
public_key="${SUBMISSION_PUBLIC_KEY:-}"
submitter="${SUBMISSION_SUBMITTER:-}"

identifier="" version="" entry=""
added=()
reasons=()

# finish <outcome> <message>: write result.json and exit.
finish() {
  local files_json reasons_json
  files_json="$(printf '%s\n' "${added[@]+"${added[@]}"}" | jq -R . | jq -s 'map(select(length > 0))')"
  reasons_json="$(printf '%s\n' "${reasons[@]+"${reasons[@]}"}" | jq -R . | jq -s 'map(select(length > 0))')"
  jq -n --arg outcome "$1" --arg message "$2" --arg identifier "$identifier" --arg version "$version" \
    --arg entry "$entry" --argjson files "$files_json" --argjson reasons "$reasons_json" \
    '{outcome: $outcome, message: $message, identifier: $identifier, version: $version, entry: $entry, files: $files, reasons: $reasons}' > "$work/result.json"
  printf '%s: %s\n' "$1" "$2" >&2
  case "$1" in automatic | review) exit 0 ;; *) exit 1 ;; esac
}
refuse() { finish invalid "$1"; }

# ---- Input rules --------------------------------------------------------------

# check_url <value> <suffix>: HTTPS URL with a host name, no user information,
# port, query, fragment, "." or ".." segment, ending with <suffix>.
check_url() {
  local value="$1" suffix="$2" host path
  [[ ${#value} -le 256 ]] || return 1
  [[ "$value" =~ ^https://([a-z0-9.-]+)(/[A-Za-z0-9._~%+/-]*)$ ]] || return 1
  host="${BASH_REMATCH[1]}" path="${BASH_REMATCH[2]}"
  [[ "$host" == *.* && "$host" != *..* && "$host" != .* && "$host" != *. ]] || return 1
  # No IP address and no local name. The last label must start with a letter:
  # the resolver reads a host such as 0x7f.1 or 0251.254.169.254 as an IPv4
  # address (loopback or link-local), which a digit-only test does not catch.
  [[ "$host" =~ \.[a-z][a-z0-9-]*$ ]] || return 1
  [[ "$host" != localhost && "$host" != *.localhost && "$host" != *.local && "$host" != *.internal ]] || return 1
  [[ "/$path/" != */./* && "/$path/" != */../* && "$path" != *//* ]] || return 1
  [[ "$path" == *"$suffix" && ${#path} -gt $((${#suffix} + 1)) ]] || return 1
}

[[ "$(git status --porcelain)" == "" ]] || { echo "the registry checkout has uncommitted changes" >&2; exit 2; }

check_url "$url" .xpk \
  || refuse "the archive URL must be an HTTPS URL of at most 256 characters with a host name, no port, query or fragment, ending with .xpk"
expected_digest=""
if [[ -n "$digest" ]]; then
  if [[ "$digest" =~ ^[0-9A-Fa-f]{64}$ ]]; then
    expected_digest="${digest,,}"
  elif ! check_url "$digest" .sha256; then
    refuse "the SHA-256 must be 64 hexadecimal digits or an HTTPS URL that ends with .sha256"
  fi
fi
# The key has the form <suite>:<base64 payload>. The builder owns the format.
# This script only maps a suite name to its tag byte and writes the key file.
# The builder then checks the file, and the canonical text that it writes in
# the entry must equal the submitted text.
suite_tag() { # <suite name>: print the tag byte of a supported suite
  case "$1" in
    ed25519) echo 1 ;;
    ed25519+slh-dsa-sha2-128s) echo 5 ;;
    *) return 1 ;;
  esac
}
public_key_suite="${public_key%%:*}"
if [[ ${#public_key} -gt 256 || "$public_key" != *:* ]] || ! public_key_tag="$(suite_tag "$public_key_suite")"; then
  refuse "the public key must be <suite>:<base64 payload> with the suite ed25519 or ed25519+slh-dsa-sha2-128s, as in a registry entry (for example ed25519+slh-dsa-sha2-128s:<base64 of the 64 key bytes>); a raw base64 key is not accepted"
fi
if [[ -n "$submitter" && ! "$submitter" =~ ^[A-Za-z0-9-]{1,39}$ ]]; then
  refuse "the submitter is not a GitHub account name"
fi

# ---- Download -------------------------------------------------------------------

# HTTPS only, including redirects, with bounded redirects, size and time, as
# tools/validate.sh.
download() { # <url> <output> <maximum bytes>
  curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' \
    --max-redirs 5 --max-filesize "$3" --max-time 120 --retry 3 --output "$2" "$1"
}
archive="$work/download/archive.xpk"
if [[ -n "$local_archive" ]]; then
  cp "$local_archive" "$archive"
elif ! download "$url" "$archive" 16777216 2>"$work/download/error"; then
  refuse "the archive download failed (HTTPS only, at most 16 MiB and 120 seconds): $(head -c 300 "$work/download/error" | tr -d '\r\n')"
fi
[[ "$(stat -c %s "$archive")" -le 16777216 ]] || refuse "the archive is larger than 16 MiB"
actual_digest="$(sha256sum "$archive" | cut -d ' ' -f 1)"
if [[ -n "$digest" && -z "$expected_digest" ]]; then
  download "$digest" "$work/download/archive.sha256" 4096 2>"$work/download/error" \
    || refuse "the .sha256 download failed: $(head -c 300 "$work/download/error" | tr -d '\r\n')"
  expected_digest="$(head -c 4096 "$work/download/archive.sha256" | tr -d '\r' | head -n 1 | cut -d ' ' -f 1)"
  [[ "$expected_digest" =~ ^[0-9A-Fa-f]{64}$ ]] || refuse "the .sha256 file does not start with a SHA-256 digest"
  expected_digest="${expected_digest,,}"
fi
if [[ -n "$expected_digest" && "$expected_digest" != "$actual_digest" ]]; then
  refuse "the archive SHA-256 is $actual_digest, not the given $expected_digest"
fi

# ---- Entry --------------------------------------------------------------------------

builder="$(bash tools/xila-package.sh)"
{
  printf '%b' "\\x$(printf '%02x' "$public_key_tag")"
  printf '%s' "${public_key#*:}" | base64 --decode
} > "$work/package.pub" 2>/dev/null \
  || refuse "the public key payload is not valid base64"
# The builder checks the suite byte and the exact length of the key.
if ! "$builder" registry fingerprint "$work/package.pub" >/dev/null 2>"$work/entry.error"; then
  refuse "the public key is not a valid $public_key_suite key: $(head -c 300 "$work/entry.error" | tr '\r\n' ' ')"
fi
generate_entry() {
  if ! "$builder" registry entry "$archive" "$work/package.pub" "$url" "$work/entry.json" "$@" \
    2>"$work/entry.error"; then
    refuse "xila-package could not generate the entry: $(head -c 500 "$work/entry.error" | tr '\r\n' ' ')"
  fi
}
generate_entry
# The entry holds the canonical text of the key. A submitted text that decodes
# to the same bytes but differs (for example, other padding bits) is refused.
[[ "$(jq -r '.package_key.public_key' "$work/entry.json")" == "$public_key" ]] \
  || refuse "the public key is not in canonical form; copy it from a registry entry or from the pin of the package"
identifier="$(jq -r '.name' "$work/entry.json")"
version="$(jq -r '.version' "$work/entry.json")"
# xila-package enforces the schemas; check again before building a path.
[[ "$identifier" =~ ^[a-z0-9_-]+(\.[a-z0-9_-]+){2,}$ && ${#identifier} -le 96 ]] || { identifier=""; version=""; refuse "unexpected package identifier"; }
[[ "$version" =~ ^[A-Za-z0-9+-]+(\.[A-Za-z0-9+-]+)*$ && ${#version} -le 64 ]] || { version=""; refuse "unexpected package version"; }
entry="packages/${identifier//.//}/$version.json"
if git cat-file -e "HEAD:$entry" 2>/dev/null; then
  finish duplicate "$identifier $version is already in the registry ($entry); published versions are immutable, release a new version instead"
fi
shopt -s nullglob
directory="$(dirname "$entry")"
published=("$directory"/*.json)
latest=""
if [[ ${#published[@]} -eq 0 ]]; then
  namespace="${identifier%.*}"
  account="${submitter,,}"
  claim="$work/claim.json"
  if [[ "$namespace" == dev.xila ]]; then
    bash tools/check_namespace_ownership.sh
    claim=claims/dev.xila.json
  elif [[ -n "$account" && "$namespace" == "io.github.$account" ]]; then
    jq -n --arg namespace "$namespace" --arg account "$account" \
      '{format_version: 2, namespace: $namespace, owner: {kind: "github", name: $account}}' > "$claim"
  else
    refuse "first publication of $identifier needs verified namespace ownership in a maintainer pull request"
  fi
  "$builder" registry check-owner "$work/entry.json" "$claim" \
    || refuse "the first entry does not match the namespace claim"
  reasons+=("first package version: a maintainer verifies ownership and the package public key")
else
  # "~" sorts before the end of a name, so a prerelease is older than its release.
  latest="$directory/$(printf '%s\n' "${published[@]##*/}" | sed 's/\.json$//; s/-/~/' | sort -V | tail -n 1 | sed 's/~/-/').json"
  rotations=("rotations/${identifier//.//}"/*.json)
  if [[ ${#rotations[@]} -gt 0 ]]; then
    generation="$(printf '%s\n' "${rotations[@]##*/}" | sort -V | tail -n 1)"
    rm -- "$work/entry.json"
    generate_entry --generation "${generation%.json}"
  fi
fi
mkdir -p "$directory"
cp "$work/entry.json" "$entry"
added+=("$entry")

# ---- Validation -------------------------------------------------------------------

for file in "${added[@]}"; do
  mkdir -p "$work/files/$(dirname "$file")"
  cp "$file" "$work/files/$file"
done
if ! bash tools/validate.sh HEAD >"$work/validate.log" 2>&1; then
  tail -n 40 "$work/validate.log" >&2
  refuse "registry validation failed: $(grep -v '^ok\|^Built' "$work/validate.log" | tail -n 3 | tr -d '\r' | tr '\n' ' ' | head -c 600)"
fi

# ---- Automatic merge conditions (issue #21) ------------------------------------------
target="$(jq -er '.target' "$work/entry.json")"
# The device installer treats every other target as native code, also wasm64-*.
if [[ "$target" != wasm32-* ]]; then
  reasons+=("a maintainer reviews native executables")
fi

# A maintainer stops the merges here, for example after the theft of a package
# key. tools/propose_submission.sh reads the file again before the merge.
if [[ -f "stopped/$identifier" ]]; then
  message="$(head -c 300 "stopped/$identifier" | LC_ALL=C tr -c '[:print:]' ' ')"
  reasons+=("the automatic merges of this package are stopped: ${message:-no message}")
fi

source_url="$(jq -r '.metadata.source // ""' "$entry")"
# A release asset or the GitHub Pages site of the source repository
# (package_manager#141). Pages sends CORS headers, so web pages can download
# the archive.
repository=""
# A percent sign could encode a slash or a dot segment: such URLs wait for a review.
if [[ "$url" =~ ^https://github\.com/([A-Za-z0-9_.-]+)/([A-Za-z0-9_.-]+)/releases/download/[^/%]+/[^/%]+$ ]]; then
  repository="${BASH_REMATCH[1],,}/${BASH_REMATCH[2],,}"
elif [[ "$url" =~ ^https://([A-Za-z0-9-]+)\.github\.io/([A-Za-z0-9_.-]+)/packages/[^/%]+/[^/%]+/[^/%]+\.xpk$ ]]; then
  repository="${BASH_REMATCH[1],,}/${BASH_REMATCH[2],,}"
fi
in_repository() { # <source URL>: whether it names $repository
  local source="${1,,}"
  source="${source%.git}"
  [[ "$source" == "https://github.com/$repository" || "$source" == "https://github.com/$repository/"* ]]
}
if [[ -n "$repository" ]]; then
  if ! in_repository "$source_url"; then
    reasons+=("the archive is not a release asset or a GitHub Pages file of the source repository that the package names (${source_url:-none})")
  elif [[ -n "$latest" ]]; then
    # The package key signs the source, so a stolen key could name another
    # repository (package_manager#212).
    latest_source="$(jq -r '.metadata.source // ""' "$latest")"
    if ! in_repository "$latest_source"; then
      reasons+=("the source repository differs from the one of the latest version ${latest##*/} (${latest_source:-none})")
    fi
  fi
else
  reasons+=("the archive URL is not a GitHub release asset or a GitHub Pages file of the source repository")
fi

if [[ ${#reasons[@]} -eq 0 ]]; then
  finish automatic "$identifier $version is valid and meets the conditions for an automatic merge"
fi
finish review "$identifier $version is valid and waits for a maintainer review"
