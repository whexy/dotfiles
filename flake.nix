{
  description = "Nix Configurations";

  nixConfig = {
    # The hosts and homes take these lists too (lib/nix-settings.nix).
    extra-substituters = [
      # numtide advertises priority 30, ahead of cache.nixos.org, but answers
      # nixpkgs paths slower and misses some. Tying at 40 asks cache.nixos.org
      # first and still beats the cachix caches (41).
      "https://cache.numtide.com?priority=40"
      "https://nix-community.cachix.org"
      "https://niri.cachix.org"
      "https://vicinae.cachix.org"
      "https://pwndbg.cachix.org"
      "https://whexy.cachix.org"
      # whexy/t3code's CI pushes the T3 server every host runs here.
      "https://whexy-t3code.cachix.org"
    ];
    extra-trusted-public-keys = [
      "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "niri.cachix.org-1:Wv0OmO7PsuocRKzfDoJ3mulSl7Z6oezYhGhR+3W2964="
      "vicinae.cachix.org-1:1kDrfienkGHPYbkpNj1mWTr7Fm1+zcenzgTizIcI3oc="
      "pwndbg.cachix.org-1:HhtIpP7j73SnuzLgobqqa8LVTng5Qi36sQtNt79cD3k="
      "whexy.cachix.org-1:XzmCWs+qh3vMtB4p1joLM+ajn5z/UYgZOyxykzEDV2o="
      "whexy-t3code.cachix.org-1:/pDSZMaQ8YHPw/og8nsuwxiYCAAcRB8JYEcmNd2Czyg="
    ];
  };

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    nixpkgs-darwin.url = "github:NixOS/nixpkgs/nixpkgs-26.11";

    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
    nixpkgs-darwin-unstable.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/nix-darwin-26.11";
      inputs.nixpkgs.follows = "nixpkgs-darwin";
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

    # Deliberately not following our nixpkgs. No cache has the extensions, so
    # their npm builds run locally; on this flake's own nixpkgs they rerun
    # only when this input moves.
    vicinae-extensions.url = "github:vicinaehq/extensions";

    # Pinned to the release REA's recorded-crash adapter is verified against,
    # which also reads this input's venv. Not following our nixpkgs: its
    # uv2nix environment then comes prebuilt from pwndbg.cachix.org.
    pwndbg.url = "github:pwndbg/pwndbg/2026.09.15";

    # whexy/t3code's T3 server (packages/t3code-fork), which every host runs.
    # Not following our nixpkgs: the fork's CI pushes to whexy-t3code.cachix.org
    # only the paths its own lock builds. Pinned to a self-hosted-nightly
    # commit the fork's CI built and cached, never to the branch, which the
    # fork rebases onto each upstream nightly; Woodpecker's pin-t3code-fork
    # step moves it.
    t3code-fork.url = "github:whexy/t3code/cb5c17df808b38490a21d49d0e421e893bee3b24";

    # craft's CLI and skill (modules/home/tooling/craft). The repository is
    # private: ci/check.sh fetches it, and hosts substitute it from the CI
    # cache.
    craft = {
      url = "github:whexy/craft";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    direnv-instant = {
      url = "github:Mic92/direnv-instant";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Rex's prebuilt server and its NixOS module, from the preview channel,
    # as the macOS app is (modules/home/terminal/rex.nix). The stable channel
    # is still at 1.0.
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
