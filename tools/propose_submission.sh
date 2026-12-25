#!/usr/bin/env bash
# shellcheck disable=SC2016 # Backticks in the printf formats are Markdown.
# Open the pull request of a prepared submission, and merge it when allowed.
#
# usage: tools/propose_submission.sh <submission-directory> <output-file>
#   <submission-directory> holds result.json and files/ from tools/submit.sh.
#   The checkout must be clean and at the commit that tools/submit.sh
#   validated, so that the pull request head has exactly the validated tree.
#   Writes name=value lines to <output-file> (for $GITHUB_OUTPUT):
#     state         opened | merged | merge-failed | stopped | pending | dry-run
#     pull-request  URL of the pull request (empty for dry-run)
#
# Environment:
#   GH_TOKEN               token with contents, pull-requests and statuses write
#   GITHUB_REPOSITORY      owner/name of the registry
#   SUBMISSION_ISSUE       issue number to close, or 0
#   SUBMISSION_DRY_RUN     true: commit locally only, push nothing
#   SUBMISSION_RUN_URL     URL of the workflow run (status link)
#
# This job never reads the archive. It accepts only the files that a
# submission may add (one package entry), refuses anything else, and validates
# the final tree offline with the pinned, digest-verified xila-package before
# it records the status or merges (issue #24).
set -euo pipefail

submission="$(cd "${1:?usage: propose_submission.sh <submission-directory> <output-file>}" && pwd)"
output="${2:?usage: propose_submission.sh <submission-directory> <output-file>}"
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"
issue="${SUBMISSION_ISSUE:-0}"
dry_run="${SUBMISSION_DRY_RUN:-true}"
[[ "$issue" =~ ^[0-9]+$ ]] || { echo "invalid issue number" >&2; exit 1; }

result="$submission/result.json"
outcome="$(jq -r '.outcome' "$result")"
identifier="$(jq -r '.identifier' "$result")"
version="$(jq -r '.version' "$result")"
case "$outcome" in automatic | review) ;; *) echo "nothing to propose for outcome $outcome" >&2; exit 1 ;; esac
[[ "$identifier" =~ ^[a-z0-9_-]+(\.[a-z0-9_-]+){2,}$ ]] || { echo "invalid identifier" >&2; exit 1; }
[[ "$version" =~ ^[A-Za-z0-9+-]+(\.[A-Za-z0-9+-]+)*$ ]] || { echo "invalid version" >&2; exit 1; }
entry="packages/${identifier//.//}/$version.json"
[[ "$(jq -r '.entry' "$result")" == "$entry" ]] || { echo "the entry path does not match the identifier and version" >&2; exit 1; }

# The uploaded files must be exactly the listed files, each an allowed path.
mapfile -t files < <(jq -r '.files[]' "$result" | sort)
mapfile -t present < <(cd "$submission/files" && find . -mindepth 1 \( -type f -o -type l \) -printf '%P\n' | sort)
[[ "${files[*]}" == "${present[*]}" ]] || { echo "the uploaded files differ from the listed files" >&2; exit 1; }
[[ ${#files[@]} -eq 1 && "${files[0]}" == "$entry" ]] || { echo "a submission may add only its entry" >&2; exit 1; }
source="$submission/files/$entry"
[[ -f "$source" && ! -L "$source" && "$(stat -c %s "$source")" -le 65536 ]] || { echo "$entry is not a small regular file" >&2; exit 1; }
jq -e . "$source" >/dev/null || { echo "$entry is not JSON" >&2; exit 1; }
[[ ! -e "$entry" ]] || { echo "$entry already exists" >&2; exit 1; }

[[ "$(git status --porcelain)" == "" ]] || { echo "the checkout has uncommitted changes" >&2; exit 1; }
for file in "${files[@]}"; do
  mkdir -p "$(dirname "$file")"
  cp "$submission/files/$file" "$file"
  git add -- "$file"
done
unexpected="$(git status --porcelain | grep -v '^A  ' || true)"
[[ -z "$unexpected" ]] || { echo "unexpected changes: $unexpected" >&2; exit 1; }

branch="submission/$identifier/$version"
title="feat(packages): add $identifier $version"
body="$(mktemp)"
previous="$(mktemp -d)"
trap 'rm -f -- "$body"; rm -rf -- "$previous"' EXIT
git archive HEAD | tar -x -C "$previous"
{
  # Machine-readable outcome marker, read when a later submission supersedes
  # this pull request (issue #25).
  printf '<!-- package-submission-outcome: %s -->\n' "$outcome"
  if [[ "$outcome" == automatic ]]; then
    printf 'Adds `%s` %s from a package submission. It meets the conditions for an automatic merge (registry issue #21).\n\n' "$identifier" "$version"
  else
    printf 'Adds `%s` %s from a package submission. A maintainer must review it (registry issue #21):\n\n' "$identifier" "$version"
    printf '```text\n'
    jq -r '.reasons[]' "$result" | tr -d '`' | head -n 20
    printf '```\n\n'
  fi
  printf -- '- Archive: `%s`\n' "$(jq -r '.archive.url' "$entry")"
  printf -- '- SHA-256: `%s`\n' "$(jq -r '.archive.sha256' "$entry")"
  printf -- '- Files: %s\n' "$(printf '`%s` ' "${files[@]}")"
  printf '\nThe submission workflow downloaded the archive, verified its signature, generated the entry with `xila-package registry entry`, ran `tools/test.sh` and `tools/validate.sh` in `prepare` and `xila-package registry check` on the final tree in `propose`: %s\n' "${SUBMISSION_RUN_URL:-}"
  if [[ "$issue" != 0 ]]; then
    printf '\nCloses #%s\n' "$issue"
  fi
} > "$body"

note="Submitted with the package submission workflow."
if [[ "$issue" != 0 ]]; then
  note="Submitted with the package submission form (#$issue)."
fi
git -c user.name="github-actions[bot]" -c user.email="41898282+github-actions[bot]@users.noreply.github.com" \
  commit --quiet -m "$title" -m "$note"
head="$(git rev-parse HEAD)"

# Validate the final tree offline before it is pushed, recorded or merged
# (issue #24): the same checks as tools/validate.sh, without the archives,
# which this job never reads. tools/xila-package.sh refuses a binary whose
# digest is not the pinned one.
builder="$(bash tools/xila-package.sh)"
"$builder" registry check . --previous "$previous"

remote_branch="$(git ls-remote --heads origin "refs/heads/$branch")"
branch_sha="${remote_branch%%$'\t'*}"
if [[ -n "$remote_branch" ]]; then
  open_pull_requests="$(gh pr list --repo "$GITHUB_REPOSITORY" --head "$branch" --state open \
    --json url,body,isCrossRepository,author,headRefOid --jq '.')"
  pull_request="$(jq -r '[.[] | select(.isCrossRepository == false)] | .[0].url // ""' <<<"$open_pull_requests")"
  # Only a pull request of this repository, opened by the workflow bot from
  # the commit the branch points at, with the review marker as the exact
  # first line of its body, counts as a review submission to supersede: a
  # fork, a moved branch or an edited body cannot spoof it (#25).
  review_pull_request="$(jq -r --arg branch_sha "$branch_sha" \
    '[.[] | select(.isCrossRepository == false and .author.login == "app/github-actions" and .author.is_bot == true and .headRefOid == $branch_sha and ((.body // "") | split("\n")[0] | rtrimstr("\r")) == "<!-- package-submission-outcome: review -->")] | .[0].url // ""' \
    <<<"$open_pull_requests")"
  # An automatic submission is signed by the current package key and is a release
  # asset of the source repository, so it supersedes such a pull request on
  # the same branch (issue #25): delete the branch and close the pull request
  # with a comment, then continue. Only the outcome "automatic" may do this.
  if [[ "$outcome" == automatic && -n "$review_pull_request" ]]; then
    if [[ "$dry_run" == true ]]; then
      echo "dry run: would delete the branch $branch and close the review pull request $review_pull_request" >&2
      remote_branch=""
    else
      : "${GH_TOKEN:?GH_TOKEN is not set}"
      authorization="AUTHORIZATION: basic $(printf 'x-access-token:%s' "$GH_TOKEN" | base64 -w0)"
      # Delete the branch first, only while it still points at the commit read
      # above: if the lease fails, another submission moved the branch and
      # nothing is commented or closed.
      git -c "http.https://github.com/.extraheader=$authorization" push --quiet \
        --force-with-lease="refs/heads/$branch:$branch_sha" origin ":refs/heads/$branch"
      gh pr comment "$review_pull_request" --repo "$GITHUB_REPOSITORY" --body \
        "Superseded by an automatic submission of the same version: its archive is a signed release of the source repository by the current package key, so this review is no longer needed. The branch was deleted and this pull request is closed (registry issue #25)."
      # Close only if the pull request is still open.
      if [[ "$(gh pr view "$review_pull_request" --repo "$GITHUB_REPOSITORY" --json state --jq .state)" == OPEN ]]; then
        gh pr close "$review_pull_request" --repo "$GITHUB_REPOSITORY"
      fi
      echo "superseded the review pull request $review_pull_request and deleted the branch $branch" >&2
      remote_branch=""
    fi
  fi
  if [[ -n "$remote_branch" ]]; then
    printf 'state=pending\npull-request=%s\n' "$pull_request" >> "$output"
    echo "a submission branch already exists for $identifier $version: ${pull_request:-no open pull request}" >&2
    exit 0
  fi
fi

if [[ "$dry_run" == true ]]; then
  git show --stat --format='%H %s' HEAD >&2
  cat "$body" >&2
  printf 'state=dry-run\npull-request=\n' >> "$output"
  exit 0
fi

: "${GH_TOKEN:?GH_TOKEN is not set}"
authorization="AUTHORIZATION: basic $(printf 'x-access-token:%s' "$GH_TOKEN" | base64 -w0)"
git -c "http.https://github.com/.extraheader=$authorization" push --quiet origin "HEAD:refs/heads/$branch"
pull_request="$(gh pr create --repo "$GITHUB_REPOSITORY" --base main --head "$branch" --title "$title" --body-file "$body")"

# Pull requests opened with GITHUB_TOKEN start no workflow, so "Validate
# package registry" does not run here. This run validated this exact tree;
# record that as the required status (registry issue #21).
gh api --method POST "repos/$GITHUB_REPOSITORY/statuses/$head" \
  -f state=success -f context=required -f target_url="${SUBMISSION_RUN_URL:-}" \
  -f description="Validated by the package submission workflow" >/dev/null

# main can change after the validation: a maintainer adds the stop, or a
# rotation or a reviewed version makes the decision "automatic" old. Give the
# reason in $stopped. Without an answer of main, do not merge. The entry of this
# pull request is on main when an earlier attempt merged and its answer was lost.
stopped=""
stopped_on_main() {
  local listed path="${identifier//.//}"
  if ! git fetch --quiet origin main || ! listed="$(git ls-tree FETCH_HEAD -- "stopped/$identifier")"; then
    stopped="The current main cannot be read."
  elif [[ -n "$listed" ]]; then
    stopped="$(git cat-file blob "FETCH_HEAD:stopped/$identifier" | LC_ALL=C tr -c '[:print:]' ' ' | tr -d '`' | cut -c 1-300)"
    stopped="The automatic merges of \`$identifier\` are stopped: \`${stopped:-no message}\`"
  elif ! git diff --quiet "$head~1" FETCH_HEAD -- "packages/$path" "rotations/$path" ":(exclude)$entry"; then
    stopped="\`$identifier\` changed on main after the validation. Close this pull request, delete its branch and submit the version again, or examine the key generation and the source repository."
  else
    return 1
  fi
}

if [[ "$outcome" == automatic ]]; then
  # GitHub computes whether the pull request is mergeable after it records the
  # status, so the first attempt can fail with a transient policy error. Try a
  # few times. A real refusal (for example a ruleset) fails every attempt, and
  # the pull request then waits for a maintainer.
  merged=false
  for attempt in 1 2 3 4 5 6; do
    if stopped_on_main; then
      printf 'state=stopped\npull-request=%s\n' "$pull_request" >> "$output"
      gh pr comment "$pull_request" --repo "$GITHUB_REPOSITORY" --body \
        "A maintainer must review this pull request. $stopped"
      exit 0
    fi
    if gh pr merge "$pull_request" --repo "$GITHUB_REPOSITORY" --squash --match-head-commit "$head"; then
      merged=true
      break
    fi
    echo "merge attempt $attempt failed" >&2
    # The merge can succeed and a later step of the command can fail.
    if [[ "$(gh pr view "$pull_request" --repo "$GITHUB_REPOSITORY" --json state --jq .state)" == MERGED ]]; then
      merged=true
      break
    fi
    sleep 5
  done
  if [[ "$merged" == true ]]; then
    printf 'state=merged\npull-request=%s\n' "$pull_request" >> "$output"
  else
    printf 'state=merge-failed\npull-request=%s\n' "$pull_request" >> "$output"
  fi
  exit 0
fi
printf 'state=opened\npull-request=%s\n' "$pull_request" >> "$output"
