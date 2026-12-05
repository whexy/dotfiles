#!/usr/bin/env bash
# Check HEAD's tree: build every check but the host closures, and evaluate
# every host and standalone home without building it (ci/eval-all.sh), side
# by side within the pod's memory. Building the closures, as `nix flake check`
# would, is too heavy for one CI pod.
#
# ci/check.sh [PART...] checks only those of checks, darwin, nixos and home,
# all four by default; the push pipeline splits them across two Pods, which
# doubles the memory they run in. A tree that passes is recorded in the CI
# cache, for the parts it passed, so it is not checked again.
set -euo pipefail
here=$(dirname "${BASH_SOURCE[0]}")

parts=("$@")
if [ ${#parts[@]} -eq 0 ]; then
  parts=(checks darwin nixos home)
fi
has() {
  [[ " ${parts[*]} " == *" $1 "* ]]
}

# On a push, the inputs the announce step needs, so it evaluates nothing.
record_rollout() {
  if has checks && [ "${CI_PIPELINE_EVENT:-}" = push ]; then
    printf '%s %s\n' \
      "$(nix eval --read-only --raw .#lib.rollout --apply 'r: r.topic + " " + r.publicKey + " " + builtins.concatStringsSep "," r.mldsaPublicKeys')" \
      "$(nix eval --read-only --raw .#dotfiles-upgraded.outPath)" >"$(git rev-parse --git-dir)/ci-rollout"
  fi
}

marker() {
  nix eval --raw --expr "builtins.toFile \"dotfiles-ci-passed\" \"$1\""
}
tree=$(git rev-parse 'HEAD^{tree}')
full=$(marker "$tree")
passed=$full
if [ $# -gt 0 ]; then
  passed=$(marker "$tree ${parts[*]}")
fi
for recorded in $(printf '%s\n' "$full" "$passed" | sort -u); do
  if nix path-info --store "$CI_CACHE_ENDPOINT/nix" "$recorded" >/dev/null 2>&1; then
    echo "OK - tree $tree already passed"
    record_rollout
    exit 0
  fi
done

# A skill edit can break its frontmatter or a patch over it, which the
# agent-skills check catches. Beyond that, Nix passes skills through as paths
# and reads markdown only as text, so editing them can break evaluation only
# by removing a file that a Nix file names as a path, or a directory the
# removal emptied, which git then drops too.
docs_only() {
  local listed named path
  listed=$(nix eval --raw --impure --expr '
    let files = builtins.fromJSON (builtins.getEnv "CI_PIPELINE_FILES"); in
    if files != [ ] && builtins.all (f:
      builtins.match "docs/.*|.*[.]md|[.]agents/.*|modules/home/agents/skills/.*" f != null) files
    then builtins.concatStringsSep "\n" ([ "docs-only" ]
      ++ builtins.filter (f: !builtins.pathExists (./. + ("/" + f))) files)
    else ""' 2>/dev/null) || return 1
  [ "${listed%%$'\n'*}" = docs-only ] || return 1
  [ "$listed" != docs-only ] || return 0
  listed=${listed#docs-only$'\n'}
  # The parser prints every path literal as an absolute path.
  # shellcheck disable=SC2046
  named=$(nix-instantiate --parse $(git ls-files '*.nix') | grep -oE "$PWD/[^] ;)}\"]*") || return 1
  named=$'\n'"${named//$PWD\//}"$'\n'
  while read -r path; do
    while [ -n "$path" ] && [ ! -e "$path" ]; do
      if [[ $named == *$'\n'"$path"$'\n'* || $named == *$'\n'"$path/"$'\n'* ]]; then
        echo "$path is gone, and a Nix file names it" >&2
        return 1
      fi
      [[ $path == */* ]] && path=${path%/*} || path=
    done
  done <<<"$listed"
}
docs_only=false
if docs_only; then
  docs_only=true
fi
if [ "$docs_only" = true ] && ! has checks; then
  echo "OK - only docs, markdown and skills changed"
  exit 0
fi

# shellcheck source=ci/eval-all.sh
. "$here/eval-all.sh"

# The inputs' store paths, which follow from flake.lock without fetching;
# the last path is the flake's own.
archived=$(nix flake archive --dry-run --json .)
own=${archived##*\"path\":\"}
inputs=$({ grep -oE '"/nix/store/[^"]+"' <<<"$archived" || true; } | tr -d '"' | grep -vxF "${own%%\"*}" | sort -u) || true

keyfile=$(mktemp)
trap 'rm -rf "$eval_log" "$keyfile"' EXIT
printf '%s' "$NIX_CACHE_SIGNING_KEY" | tr -d '[:space:]' >"$keyfile"
store="s3://nix?endpoint=$CI_CACHE_ENDPOINT&region=us-east-1&compression=zstd&multipart-upload=true&secret-key=$keyfile"

# A check whose output a cache already holds passed when that output was
# built, so only the others are built, and no cached output is downloaded. A check is
# skipped only on a cache's word, so a query that fails builds more.
build_checks() {
  local system lines drv out path rest=() build=()
  local -A cached=()
  system=$(nix eval --raw --impure --expr builtins.currentSystem)
  # NixOS VM tests, the checks with a test driver, need KVM, which step pods
  # do not get.
  # shellcheck disable=SC2016
  lines=$(nix eval --accept-flake-config --no-eval-cache --raw ".#checks.$system" --apply 'cs: builtins.concatStringsSep "\n"
    (map (n: "${cs.${n}.drvPath} ${cs.${n}.outPath}")
      (builtins.filter (n: builtins.match "(nixos|darwin)-.*" n == null && !(cs.${n} ? driver)) (builtins.attrNames cs)))')
  # Derivation paths name no flake, so the flake's substituters come along
  # explicitly; t3code-fork's output is in the fork's Cachix.
  NIX_CONFIG="${NIX_CONFIG:-}
$(nix eval --raw --file flake.nix nixConfig --apply 'c: "extra-substituters = "
    + toString c.extra-substituters + "\nextra-trusted-public-keys = " + toString c.extra-trusted-public-keys')"
  export NIX_CONFIG
  # shellcheck disable=SC2046
  while read -r path; do
    cached[$path]=1
  done < <(nix path-info --json --json-format 1 --option substitute false --store "$CI_CACHE_ENDPOINT/nix" \
    $(cut -d' ' -f2 <<<"$lines") 2>/dev/null | grep -oE '"/nix/store/[^"]+":\{' | cut -d'"' -f2)
  while read -r drv out; do
    [ -n "${cached[$out]:-}" ] || rest+=("$drv^*")
  done <<<"$lines"
  if [ ${#rest[@]} -gt 0 ]; then
    while read -r path; do
      cached[$path]=1
    done < <(nix build --dry-run "${rest[@]}" 2>&1 | grep -oE '^ +/nix/store/[^ ]+$' | tr -d ' ')
  fi
  while read -r drv out; do
    [ -n "${cached[$out]:-}" ] || build+=("$drv^*")
  done <<<"$lines"
  echo "Checks: $(wc -l <<<"$lines") in total, ${#build[@]} to build"
  if [ ${#build[@]} -gt 0 ]; then
    # The update lane builds packages before it checks, so what builds here
    # is mostly linters and wrappers; four cores keep a larger build near the
    # job's weight, which nothing caps.
    nix build --no-link -L --cores 4 "${build[@]}"
  fi
}

archive=
if has checks; then
  # nix-ci uploads only what it builds, so every Pod would otherwise fetch
  # the flake inputs from GitHub and cache.nixos.org again. Archiving fetches
  # every input first, so it runs only for one the cache lacks.
  # shellcheck disable=SC2086
  if [ -z "$inputs" ] || ! known=$(nix path-info --json --json-format 1 --option substitute false \
    --store "$CI_CACHE_ENDPOINT/nix" $inputs 2>/dev/null) || [[ $known == *'-source":null'* ]]; then
    { timeout 300 nix flake archive --accept-flake-config --to "$store" || echo "Could not upload the flake inputs"; } &
    archive=$!
  fi
  add_job checks 2816 build_checks
fi
if [ "$docs_only" = true ]; then
  echo "Only docs, markdown and skills changed: configurations are not evaluated"
else
  kinds=()
  for part in darwin nixos home; do
    if has "$part"; then
      kinds+=("$part")
    fi
  done
  if [ ${#kinds[@]} -gt 0 ]; then
    add_config_jobs "${kinds[@]}"
  fi
fi
# Evaluation fetches an input only when it reaches it, and the inputs of
# inputs after those, so NixOS hosts would wait on one after another. Listing
# the hosts has fetched the inputs everything starts from; the rest are
# substituted at once beside the jobs, which wait only for one still on its
# way. One no cache has is left to the evaluation to fetch.
prefetch=
if [ -n "$inputs" ]; then
  # shellcheck disable=SC2086
  nix build --no-link --keep-going $inputs &
  prefetch=$!
fi
if ! run_jobs; then
  echo "Checks or configurations failed" >&2
  exit 1
fi
if [ -n "$prefetch" ]; then
  wait "$prefetch" || true
fi
if [ -n "$archive" ]; then
  wait "$archive"
fi
record_rollout
nix copy --to "$store" "$passed" || echo "Could not record that tree $tree passed"
