# List available commands
default:
    @just --list

# Update every flake input, then every package that pins an upstream release
update: update-inputs update-packages

# Update flake inputs (all or the named ones)
update-inputs *INPUT:
    nix flake update {{INPUT}}

# Update packages' upstream pins (all or the named ones)
update-packages *PACKAGE:
    nix run .#update -- {{PACKAGE}}

# Run format + lint pre-commit checks (treefmt + statix + nil + deadnix)
check:
    #!/usr/bin/env bash
    set -euo pipefail
    SYSTEM=$(nix eval --raw --impure --expr 'builtins.currentSystem')
    echo "=== Running pre-commit checks ($SYSTEM) ==="
    nix build ".#checks.${SYSTEM}.pre-commit" -L --no-link
    echo "SUCCESS - All lint checks passed"

# Evaluate every host and standalone home, as CI does (EVAL_MEMORY=<MiB> caps the memory used)
verify:
    ci/eval-all.sh
    @echo "Checking package updaters..."
    nix build ".#checks.$(nix eval --raw --impure --expr builtins.currentSystem).package-updaters" --no-link
    @echo "OK - package updaters"

# OpenTofu on the host tunnels (terraform/tunnels): plan, apply, seal, ...
tunnels *ARGS:
    nix run .#host-tunnels -- {{ARGS}}

# How each home is reached: tailnet node, sshd, T3, gateways, Rex and public tunnels
host-network:
    @nix eval --raw .#lib.hostNetwork.table
