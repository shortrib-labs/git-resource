#!/usr/bin/env bash
# Checks the patched resource's get against a public repository: a sparse
# get downloads only the file contents it checks out, deepening to an older
# version fetches only the commits between it and the tip, and a get without
# sparse_paths behaves as upstream's does.
#
# Runs inside the built image, so it exercises the scripts that ship.
# ASSETS points elsewhere to test a copy of them.
#
# Usage: ci/test-get.sh
set -uo pipefail

assets="${ASSETS:-/opt/resource}"
uri="https://github.com/concourse/concourse.git"
branch="master"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

passed=0
failed=0

tip="$(git ls-remote "$uri" "refs/heads/$branch" | cut -f1)"
git clone -q --bare --filter=tree:0 --depth 5 --branch "$branch" "$uri" "$work/history"
behind="$(git -C "$work/history" rev-parse HEAD~4)"

# get <name> <ref> <sparse: yes|no>: run the resource's in script into
# $work/<name>, with its own TMPDIR and global git config.
get() {
  local sparse=""
  [[ "$3" == yes ]] && sparse=', "sparse_paths": ["/go.mod", "/atc/db/migration"]'
  mkdir -p "$work/$1.tmp"
  printf '{"source":{"uri":"%s","branch":"%s"%s},"version":{"ref":"%s"},"params":{"depth":1,"fetch_tags":false}}' \
    "$uri" "$branch" "$sparse" "$2" |
    TMPDIR="$work/$1.tmp" GIT_CONFIG_GLOBAL="$work/$1.tmp/gitconfig" \
      "$assets/in" "$work/$1" > "$work/$1.json" 2> "$work/$1.log"
}

# count <name> <type>: objects of that type the get stored.
count() {
  git -C "$work/$1" cat-file --batch-all-objects --batch-check='%(objecttype)' 2> /dev/null |
    grep -cx "$2"
}

# files <name>: files the get checked out.
files() {
  find "$work/$1" -path "$work/$1/.git" -prune -o -type f -print | wc -l
}

check() {
  local desc="$1"
  shift
  if "$@"; then
    passed=$((passed + 1))
    printf 'ok    %s\n' "$desc"
  else
    failed=$((failed + 1))
    printf 'FAIL  %s\n' "$desc"
  fi
}

at() { [[ "$(git -C "$work/$1" rev-parse HEAD)" == "$2" ]]; }
# Every blob is a file the sparse checkout wrote: nothing outside it came
# down.
only_checked_out_blobs() { [[ "$(count "$1" blob)" -le "$(files "$1")" ]]; }
# Deepening walks back a few commits at a time; a lazy fetch would pull the
# branch's whole history, tens of thousands of commits.
no_history() { [[ "$(count "$1" commit)" -lt 100 ]]; }
not_partial() { [[ -z "$(git -C "$work/$1" config remote.origin.promisor)" ]]; }

get sparse-tip "$tip" yes
check "sparse get at the tip: checks out the version" at sparse-tip "$tip"
check "sparse get at the tip: downloads only the checked-out files" only_checked_out_blobs sparse-tip

get sparse-behind "$behind" yes
check "sparse get behind the tip: checks out the version" at sparse-behind "$behind"
check "sparse get behind the tip: downloads only the checked-out files" only_checked_out_blobs sparse-behind
check "sparse get behind the tip: fetches no history beyond the deepening" no_history sparse-behind

get full-behind "$behind" no
check "get without sparse_paths: checks out the version" at full-behind "$behind"
check "get without sparse_paths: makes an ordinary clone" not_partial full-behind

printf '\n%d passed, %d failed\n' "$passed" "$failed"
[[ "$failed" -eq 0 ]]
