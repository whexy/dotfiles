# Git configuration
{
  config,
  pkgs,
  lib,
  flake,
  ...
}:
let
  cfg = config.dotfiles.vcs;
  signingKey = flake.lib.sshKeys.rsa;
in
{
  config = lib.mkIf cfg.git.enable {
    home = {
      packages = [ pkgs.gh ];

      # Disable system-level git config to prevent osxkeychain credential helper
      # on macOS from being automatically configured
      sessionVariables = {
        GIT_CONFIG_NOSYSTEM = "1";
      };

      # The Ed25519 key verifies only commits dated before the RSA key took
      # over: Ed25519 signatures are easy to forge from 2027-04-03.
      file.".git_allowed_signers" = lib.mkIf cfg.git.signing.enable {
        text = ''
          ${cfg.git.identity.email} ${signingKey}
          ${cfg.git.identity.email} valid-before="20261205" ${flake.lib.sshKeys.ed25519Signing}
        '';
      };
    };

    programs = {
      git = {
        enable = true;
        lfs.enable = true;

        # Agent scratch directories are per-machine and never belong to a repo.
        ignores = [
          ".claude/"
        ];

        signing = lib.mkIf cfg.git.signing.enable {
          key = signingKey;
          signByDefault = true;
        };

        settings = {
          user = { inherit (cfg.git.identity) name email; };

          gpg = lib.mkIf cfg.git.signing.enable {
            format = "ssh";
            ssh = {
              allowedSignersFile = "~/.git_allowed_signers";
            };
          };

          credential = {
            "https://github.com" = {
              helper = "!${pkgs.gh}/bin/gh auth git-credential";
            };
            "https://gist.github.com" = {
              helper = "!${pkgs.gh}/bin/gh auth git-credential";
            };
          };
        };
      };

      delta = {
        enable = true;
        enableGitIntegration = true; # use delta as default git diff viewer/pager
        options = {
          line-numbers = true;
          side-by-side = true;
        };
      };

      jujutsu = {
        enable = true;
        settings = {
          user = { inherit (cfg.git.identity) name email; };
        };
      };
    };
  };
}
