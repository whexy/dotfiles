{
  description = "Nix Configurations";

  nixConfig = {
    extra-substituters = [
      "https://cache.numtide.com?priority=40"
      "https://whexy-t3code.cachix.org"
    ];
    extra-trusted-public-keys = [
      "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
      "whexy-t3code.cachix.org-1:/pDSZMaQ8YHPw/og8nsuwxiYCAAcRB8JYEcmNd2Czyg="
    ];
  };

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    nixpkgs-darwin.url = "github:NixOS/nixpkgs/nixpkgs-26.11";

    # cooldown version, all packages are on probation for 7 days.
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";

    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/nix-darwin-26.11";
      inputs.nixpkgs.follows = "nixpkgs-darwin";
    };

    nixvim = {
      url = "github:nix-community/nixvim/nixos-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nixos-wsl = {
      url = "github:nix-community/NixOS-WSL";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    agenix = {
      url = "github:ryantm/agenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    git-hooks = {
      url = "github:cachix/git-hooks.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    oh-my-ghostty = {
      url = "github:whexy/oh-my-ghostty";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.blueprint.follows = "blueprint";
    };

    blueprint = {
      url = "github:numtide/blueprint";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };

    llm-agents.url = "github:numtide/llm-agents.nix";

    niri = {
      url = "github:sodiboo/niri-flake";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };

    # Deliberately not following our nixpkgs. Extension store paths are keyed
    # on this flake's own nixpkgs, so the local npm builds rerun only when
    # this input moves, not with every nixpkgs update.
    vicinae-extensions.url = "github:vicinaehq/extensions";

    # Pinned to the release REA's recorded-crash adapter is verified against,
    # which also reads this input's venv. Not following our nixpkgs, for the
    # same reason as vicinae-extensions: its uv2nix environment, about 130
    # local builds with unicorn's among them, reruns only when this pin moves.
    pwndbg.url = "github:pwndbg/pwndbg/2026.09.15";

    # whexy/t3code's T3 server (packages/t3code-fork), which every host runs.
    # Not following our nixpkgs: the fork's CI pushes to whexy-t3code.cachix.org
    # only the paths its own lock builds. Pinned to a self-hosted-nightly
    # commit the fork's CI built and cached, never to the branch, which the
    # fork rebases onto each upstream nightly; Woodpecker's pin-t3code-fork
    # step moves it.
    t3code-fork.url = "github:whexy/t3code/b41fbb87630022c4ecc17f6237293ddceca195c9";

    paneru = {
      # Paneru's Lua layout API is newer than v0.4.4; flake.lock pins the
      # tested main revision until the next release includes it.
      url = "github:karinushka/paneru";
      inputs.nixpkgs.follows = "nixpkgs-darwin";
    };

    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    direnv-instant = {
      url = "github:Mic92/direnv-instant";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.treefmt-nix.follows = "treefmt-nix";
    };

    # Rex's prebuilt server and its NixOS module, from the preview channel,
    # which has no stable release yet.
    rex = {
      url = "https://pkgs.superlogical.com/rex/nix/preview.tar.gz";
      inputs.nixpkgs.follows = "nixpkgs";
    };

  };

  outputs =
    inputs:
    let
      inherit (inputs.nixpkgs) lib;

      blueprint = inputs.blueprint {
        inherit inputs;
        systems = [
          "x86_64-linux"
          "aarch64-linux"
          "aarch64-darwin"
        ];
        nixpkgs.config.allowUnfree = true;
      };

      # Blueprint publishes every hosts/<host>/users entry as a standalone
      # home, but users of a NixOS or Darwin host only evaluate inside that
      # system, which supplies their caps and osConfig.
      systemHosts = lib.attrNames (blueprint.nixosConfigurations // blueprint.darwinConfigurations);
      isStandalone = name: _: !lib.elem (lib.last (lib.splitString "@" name)) systemHosts;
    in
    blueprint
    // {
      legacyPackages = lib.mapAttrs (
        _: legacy:
        legacy // { homeConfigurations = lib.filterAttrs isStandalone legacy.homeConfigurations; }
      ) blueprint.legacyPackages;
    };
}
