{ pkgs }:

# OpenTofu on terraform/tunnels, the Cloudflare tunnel and DNS record of every
# tunnel a home declares (flake.lib.hostTunnels), and the sealing of their
# tokens into secrets/. Runs from a dotfiles checkout on mudd, which decrypts
# the Cloudflare Terraform token and the state bucket's credentials.
let
  tofu = pkgs.opentofu.withPlugins (providers: [ providers.cloudflare_cloudflare ]);
in
pkgs.writeShellApplication {
  name = "host-tunnels";
  runtimeInputs = [
    tofu
    pkgs.age
    pkgs.coreutils
    pkgs.git
    pkgs.gnused
    pkgs.jq
  ];
  # nix stays the caller's: it must be the one that evaluates this checkout.
  text = ''
    usage() {
      cat <<'EOF'
    usage: host-tunnels <command> [args]

      fmt | validate        offline: no credential, no state
      init                  connect to the R2 state backend
      plan                  save a plan to the user tmpfs for review
      apply                 apply exactly that saved plan, delete it, then seal
      seal                  write secrets/cloudflared-<tunnel>.age for every
                            tunnel whose home has a key and no token file yet
      <tofu command>        e.g. state list, show

    Credentials exist only in this process's environment:
      CLOUDFLARE_API_TOKEN  the environment, else agenix's
                            cloudflare-terraform-token (mudd)
      AWS_* (R2 state)      secrets/terraform-state.age, decrypted with
                            $AGE_IDENTITY (default ~/.config/age/key.txt)
    The tunnel list is flake.lib.hostTunnels of this checkout's tracked files.
    EOF
    }

    die() {
      echo "host-tunnels: $*" >&2
      exit 1
    }

    root="$(git rev-parse --show-toplevel 2>/dev/null)" || die "run it inside a dotfiles checkout"
    dir="$root/terraform/tunnels"
    [ -f "$dir/main.tf" ] || die "$root has no terraform/tunnels"
    secrets="$root/secrets"
    export TMPDIR="''${XDG_RUNTIME_DIR:-''${TMPDIR:-/tmp}}"
    plan_file="$TMPDIR/dotfiles-host-tunnels.tfplan"
    identity="''${AGE_IDENTITY:-$HOME/.config/age/key.txt}"
    # Outside the checkout, so a worktree and its main checkout keep separate
    # backend state.
    TF_DATA_DIR="''${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles-host-tunnels/$(printf '%s' "$root" | sha256sum | cut -c1-16)"
    export TF_DATA_DIR

    agenix_dir() {
      case "$(uname -s)" in
      Darwin) printf '%s/agenix' "$(getconf DARWIN_USER_TEMP_DIR | sed 's:/*$::')" ;;
      *) printf '%s/agenix' "''${XDG_RUNTIME_DIR:-/run/user/$(id -u)}" ;;
      esac
    }

    load_token() {
      [ -n "''${CLOUDFLARE_API_TOKEN:-}" ] && return
      local file
      file="$(agenix_dir)/cloudflare-terraform-token"
      # -s, not -r: an interrupted agenix decryption leaves an empty file.
      [ -s "$file" ] || die "no Cloudflare API token: set CLOUDFLARE_API_TOKEN or decrypt $file (tooling.cloudflare.terraformToken: mudd)"
      CLOUDFLARE_API_TOKEN="$(cat "$file")"
      export CLOUDFLARE_API_TOKEN
    }

    load_state_credentials() {
      local plain key value
      plain="$(age -d -i "$identity" "$secrets/terraform-state.age" 2>/dev/null)" ||
        die "cannot decrypt secrets/terraform-state.age with $identity (mudd and the editors can)"
      for key in AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_ENDPOINT_URL_S3; do
        value="$(printf '%s\n' "$plain" | sed -n "s/^$key=//p" | head -n 1)"
        [ -n "$value" ] || die "secrets/terraform-state.age has no $key"
        export "$key=$value"
      done
    }

    tunnels_json=""
    load_tunnels() {
      [ -n "$tunnels_json" ] && return
      tunnels_json="$(nix eval --json "git+file://$root#lib.hostTunnels")" ||
        die "cannot evaluate flake.lib.hostTunnels (git add new files first)"
      export TF_VAR_tunnels="$tunnels_json"
    }

    online() {
      load_state_credentials
      load_token
      load_tunnels
    }

    tf() {
      tofu -chdir="$dir" "$@"
    }

    seal() {
      local tokens name home file recipients recipient token written=0
      local -a names args
      tokens="$(tf output -json tokens)" || die "cannot read the tokens output; run init first"
      mapfile -t names < <(jq -r 'keys[]' <<<"$tunnels_json")
      for name in "''${names[@]}"; do
        home="$(jq -r --arg n "$name" '.[$n].home' <<<"$tunnels_json")"
        file="cloudflared-$name.age"
        [ -e "$secrets/$file" ] && continue
        if [ ! -f "$secrets/keys/$home.pub" ]; then
          echo "$name: $home has no post-quantum key yet; left unsealed"
          continue
        fi
        if ! recipients="$(nix eval --json --file "$secrets/secrets.nix" "\"$file\".publicKeys" 2>/dev/null)"; then
          echo "$name: add to secrets/secrets.nix, then seal again:"
          echo "  \"$file\".publicKeys = tunnel \"$home\";"
          continue
        fi
        token="$(jq -r --arg n "$name" '.[$n] // empty' <<<"$tokens")"
        [ -n "$token" ] || die "the state has no token for $name; apply first"
        args=()
        while IFS= read -r recipient; do
          args+=(-r "$recipient")
        done < <(jq -r '.[]' <<<"$recipients")
        printf '%s' "$token" | age --encrypt "''${args[@]}" -o "$secrets/$file"
        echo "$name: sealed secrets/$file"
        written=$((written + 1))
      done
      echo "sealed $written token(s)"
    }

    cmd="''${1:-}"
    [ -n "$cmd" ] || {
      usage >&2
      exit 1
    }
    shift

    case "$cmd" in
    -h | --help | help)
      usage
      ;;
    fmt)
      exec tofu -chdir="$dir" fmt "$@"
      ;;
    validate)
      export TF_DATA_DIR="$TMPDIR/dotfiles-host-tunnels-offline"
      tf init -backend=false -input=false >/dev/null
      exec tofu -chdir="$dir" validate "$@"
      ;;
    import)
      die "use import blocks: 'tofu import' writes state without a reviewed plan"
      ;;
    destroy)
      die "refusing destroy: every tunnel serves a home; drop it from the flake instead"
      ;;
    init)
      load_state_credentials
      exec tofu -chdir="$dir" init -input=false "$@"
      ;;
    plan)
      online
      umask 077
      tf plan -input=false -out="$plan_file" "$@"
      echo "Saved plan: $plan_file. Review it, then: nix run .#host-tunnels -- apply" >&2
      ;;
    apply)
      [ $# -eq 0 ] || die "apply takes no arguments: it applies the plan from 'nix run .#host-tunnels -- plan'"
      [ -s "$plan_file" ] || die "no saved plan; run 'nix run .#host-tunnels -- plan' and review it first"
      online
      trap 'rm -f "$plan_file"' EXIT
      tf apply -input=false "$plan_file"
      seal
      ;;
    seal)
      online
      seal
      ;;
    *)
      online
      exec tofu -chdir="$dir" "$cmd" "$@"
      ;;
    esac
  '';
}
