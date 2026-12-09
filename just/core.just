# List available commands
default:
    @just --list

# Update every flake input, then every package that pins an upstream release
update:
    nix flake update
    nix run .#update

# Run the formatters and linters (treefmt, statix, nil, deadnix)
check:
    nix build ".#checks.$(nix eval --raw --impure --expr builtins.currentSystem).pre-commit" -L --no-link

# Evaluate every host and standalone home, as CI does (EVAL_MEMORY=<MiB> caps the memory used)
verify:
    ci/eval-all.sh
