#!/usr/bin/env bash
# The update lane: update every flake input and every package that pins an
# upstream release, in one commit, then check it and push it to master.
# Master can move during the hour the lane runs, so each push first rebases
# the commit onto it and checks the rebased tree again: only a checked tree
# reaches master.
set -euo pipefail
here=$(dirname "${BASH_SOURCE[0]}")
# shellcheck source=ci/lib.sh
. "$here/lib.sh"
trap restore_origin EXIT

bot_identity

# The input and release lookups below make more GitHub API calls than the 60
# an hour an unauthenticated runner IP gets, so they run as the GitHub App:
# Nix through access-tokens, the updater through GITHUB_TOKEN. The token
# expires within the hour, so the check and push go without it.
nix_config=${NIX_CONFIG:-}
GITHUB_TOKEN="$(nix run --accept-flake-config .#github-app-token)"
export GITHUB_TOKEN
export NIX_CONFIG="$nix_config
access-tokens = github.com=$GITHUB_TOKEN"

message=(-m "chore: update dependencies")
old_lock=$(mktemp)
cp flake.lock "$old_lock"
nix flake update
if git diff --quiet -- flake.lock; then
  echo "No changes to flake.lock"
else
  git add flake.lock
  # The package report is informational; a failure must not block the update.
  inputs="$(nix run --accept-flake-config .#flake-lock-diff -- --jobs 2 "$old_lock")" ||
    inputs="Package report unavailable; see the CI log."
  message+=(-m "$inputs")
fi

# The driver stages each package that passes, reverts a package it cannot
# update and exits non-zero at the end, so the other updates are still
# checked and pushed before the lane fails and report-failure runs.
updated=0
pins=$(mktemp)
nix run --accept-flake-config .#update -- --stage --report "$pins" || updated=$?
if [ -s "$pins" ]; then
  message+=(-m "$(cat "$pins")")
fi

export NIX_CONFIG="$nix_config"
unset GITHUB_TOKEN

if git diff --cached --quiet; then
  echo "Nothing to update"
  exit "$updated"
fi
# The push records a rollout status; the tree cache reuses this check.
git commit "${message[@]}"
bash "$here/check.sh"

rebase_onto_master() {
  git fetch origin master
  if git merge-base --is-ancestor origin/master HEAD; then
    return 0
  fi
  if ! git rebase origin/master; then
    git rebase --abort
    echo "The updates do not rebase onto master" >&2
    exit 1
  fi
  bash "$here/check.sh"
}
push_master 4 rebase_onto_master
exit "$updated"
