# #468's host identity for NixOS and nix-darwin: /etc/agenix/key.txt, made
# before agenix decrypts and tried before the SSH host keys.
{
  config,
  options,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.age;
  isDarwin = lib.hasAttrByPath [ "environment" "darwinConfig" ] options;

  generateKey = import ./generate-key.nix {
    inherit lib pkgs;
    inherit (cfg) package;
    inherit (cfg.key) path publicKeyPath;
    verbose = lib.elem cfg.verbosity [
      "progress"
      "detailed"
    ];
  };
  requirePq = import ./require-pq.nix {
    inherit lib pkgs;
    inherit (cfg) package;
    name = "agenix-post-quantum-check";
    secrets = lib.filter (s: s.enable) (lib.attrValues cfg.secrets);
  };

  sysusers =
    !isDarwin
    && options.systemd ? sysusers
    && (
      config.systemd.sysusers.enable || (options.services ? userborn && config.services.userborn.enable)
    );
in
{
  options.age = {
    package = lib.mkPackageOption pkgs "age" { };

    key = {
      enable = lib.mkEnableOption "generating a post-quantum age host identity" // {
        default = true;
      };
      path = lib.mkOption {
        type = lib.types.path;
        default = "/etc/agenix/key.txt";
        description = "The host's post-quantum age identity (0600), generated while missing.";
      };
      publicKeyPath = lib.mkOption {
        type = lib.types.path;
        default = "${lib.removeSuffix ".txt" (toString cfg.key.path)}.pub";
        defaultText = lib.literalExpression ''"/etc/agenix/key.pub"'';
        description = "The identity's recipient (0644), the line `secrets/secrets.nix` lists.";
      };
    };

    requirePostQuantum = lib.mkEnableOption "requiring all enabled secrets to use post-quantum encryption";
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        age.ageBin = lib.mkDefault "${cfg.package}/bin/age";
        # Beside agenix's own default, the SSH host keys, as #468 has it.
        age.identityPaths = lib.mkIf cfg.key.enable (lib.mkOptionDefault (lib.mkBefore [ cfg.key.path ]));

        # #468 generates the key in a unit of its own under sysusers; no host
        # here runs sysusers, so that path is not carried.
        assertions = [
          {
            assertion = !(cfg.key.enable && sysusers);
            message = "lib/agenix-pq generates the age key only from activation scripts, which sysusers and userborn hosts skip.";
          }
        ];
      }
      (lib.optionalAttrs (!isDarwin) {
        system.activationScripts = lib.mkIf cfg.key.enable {
          agenixGenerateKey = {
            text = generateKey;
            deps = [ "specialfs" ];
          };
          agenixInstall.deps = [ "agenixGenerateKey" ];
        };
        system.checks = lib.mkIf cfg.requirePostQuantum [ requirePq ];
      })
      (lib.optionalAttrs isDarwin {
        # extraActivation runs before launchd loads activate-agenix; the
        # daemon makes the key again at boot if it went missing.
        system.activationScripts.extraActivation.text = lib.mkIf cfg.key.enable (lib.mkBefore generateKey);
        launchd.daemons.activate-agenix.script = lib.mkMerge [
          (lib.mkIf cfg.key.enable (lib.mkBefore generateKey))
          (lib.mkIf cfg.requirePostQuantum (lib.mkBefore "# post-quantum check: ${requirePq}"))
        ];
      })
    ]
  );
}
