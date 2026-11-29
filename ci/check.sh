#!/usr/bin/env bash
# Check HEAD's tree: build every check but the host closures, and evaluate
# every host and standalone home without building it (ci/eval-all.sh), side
# by side within the pod's memory. Building the closures, as `nix flake check`
# would, is too heavy for one CI pod. A tree that passes is recorded in the CI
# cache, so it is not checked again.
set -euo pipefail
here=$(dirname "${BASH_SOURCE[0]}")

# On a push, the inputs the announce step needs, so it evaluates nothing.
record_rollout() {
  if [ "${CI_PIPELINE_EVENT:-}" = push ]; then
    printf '%s %s\n' \
      "$(nix eval --read-only --raw .#lib.rollout --apply 'r: r.topic + " " + r.publicKey')" \
      "$(nix eval --read-only --raw .#dotfiles-upgraded.outPath)" >"$(git rev-parse --git-dir)/ci-rollout"
  fi
}

tree=$(git rev-parse 'HEAD^{tree}')
passed=$(nix eval --raw --expr "builtins.toFile \"dotfiles-ci-passed\" \"$tree\"")
if nix path-info --store "$CI_CACHE_ENDPOINT/nix" "$passed" >/dev/null 2>&1; then
  echo "OK - tree $tree already passed"
  record_rollout
  exit 0
fi

# A skill edit can break its frontmatter or a patch over it, which the
# agent-skills check catches. Beyond that, Nix passes skills through as paths
# and reads markdown only as text, so editing them can break evaluation only
# by removing a file.
docs_only=$(nix eval --impure --expr '
  let files = builtins.fromJSON (builtins.getEnv "CI_PIPELINE_FILES"); in
  files != [ ] && builtins.all (f:
    builtins.match "docs/.*|.*[.]md|modules/home/agents/skills/.*" f != null
    && builtins.pathExists (./. + ("/" + f))
  ) files' 2>/dev/null) || docs_only=false

# Every job needs the inputs, and evaluation would fetch them one at a time.
nix flake prefetch-inputs --accept-flake-config .

# shellcheck source=ci/eval-all.sh
. "$here/eval-all.sh"

# nix-ci uploads only what it builds, so every Pod would otherwise fetch the
# flake inputs from GitHub and cache.nixos.org again.
keyfile=$(mktemp)
trap 'rm -rf "$eval_log" "$keyfile"' EXIT
printf '%s' "$NIX_CACHE_SIGNING_KEY" | tr -d '[:space:]' >"$keyfile"
store="s3://nix?endpoint=$CI_CACHE_ENDPOINT&region=us-east-1&compression=zstd&multipart-upload=true&secret-key=$keyfile"
{ timeout 300 nix flake archive --accept-flake-config --to "$store" || echo "Could not upload the flake inputs"; } &
archive=$!

# A check whose output a cache already holds passed when that output was
# built, so only the others are built, and nothing is downloaded.
build_checks() {
  local system lines drv out missing fetchable build=()
  system=$(nix eval --raw --impure --expr builtins.currentSystem)
  # shellcheck disable=SC2016
  lines=$(nix eval --accept-flake-config --no-eval-cache --raw ".#checks.$system" --apply 'cs: builtins.concatStringsSep "\n"
    (map (n: "${cs.${n}.drvPath} ${cs.${n}.outPath}")
      (builtins.filter (n: builtins.match "(nixos|darwin)-.*" n == null) (builtins.attrNames cs)))')
  # Outputs the CI cache lacks; all of them if it cannot be asked.
  # shellcheck disable=SC2046
  missing=$(nix path-info --json --json-format 1 --option substitute false --store "$CI_CACHE_ENDPOINT/nix" \
    $(cut -d' ' -f2 <<<"$lines") 2>/dev/null | grep -oE '"/nix/store/[^"]+":null' | tr -d '"' | sed 's/:null$//') ||
    missing=$(cut -d' ' -f2 <<<"$lines")
  # Of those, the ones no other substituter has either, such as the fork's
  # Cachix for t3code-fork.
  if [ -n "$missing" ]; then
    # shellcheck disable=SC2046
    fetchable=$(nix build --accept-flake-config --dry-run $(grep -F -f <(printf '%s\n' "$missing") <<<"$lines" |
      cut -d' ' -f1 | sed 's/$/^*/') 2>&1 | sed -n 's|^ *\(/nix/store/[^ ]*\)$|\1|p') || true
    while read -r drv out; do
      if grep -qxF "$out" <<<"$missing" && ! grep -qxF "$out" <<<"$fetchable"; then
        build+=("$drv^*")
      fi
    done <<<"$lines"
  fi
  echo "Checks: $(wc -l <<<"$lines") in total, ${#build[@]} to build"
  if [ ${#build[@]} -gt 0 ]; then
    # Check builds are linters and scripts; packages build in the update lane
    # before it checks, so the cores stay within the job's weight.
    nix build --accept-flake-config --no-link -L --cores 4 "${build[@]}"
  fi
}
add_job checks 2816 build_checks

if [ "$docs_only" = true ]; then
  echo "Only docs, markdown and skills changed: configurations are not evaluated"
else
  add_config_jobs
fi
if ! run_jobs; then
  echo "Checks or configurations failed" >&2
  exit 1
fi
wait "$archive"
record_rollout
nix copy --to "$store" "$passed" || echo "Could not record that tree $tree passed"
