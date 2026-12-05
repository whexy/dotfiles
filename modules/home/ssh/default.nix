# SSH configuration
args@{
  config,
  lib,
  pkgs,
  inputs,
  flake,
  ...
}:
let
  osConfig = args.osConfig or null;
  cfg = config.dotfiles.ssh;
  inherit (pkgs.stdenv.hostPlatform) isDarwin;
  isWsl = osConfig != null && osConfig.dotfiles.host.wsl;

  # Flake hosts off the tailnet, the shared servers, reached through their
  # tailnet relays, which relay ssh to them (dotfiles.tailnetRelay.serves).
  offTailnetHosts = lib.genAttrs [ "mars" "venus" ] (host: {
    HostName = flake.lib.tailnetHost "${host}-relay";
    User = "wenxuan";
  });

  # The WM owning the terminal-spawn keybinding owns window identity too.
  wmBackend =
    if isDarwin then
      config.dotfiles.wm.darwin.windowManager
    else if config.dotfiles.wm.niri.enable then
      "niri"
    else
      "auto";

  # Every home in this flake installs xterm-rex (base cap), so Rex terminals
  # keep it for these destinations. Other hosts get xterm-256color, unless
  # `rex terminfo host` recorded them, the same rule as Rex's own guard.
  hostNames = lib.attrNames (
    lib.filterAttrs (_: type: type == "directory") (builtins.readDir ../../../hosts)
  );
  flakeHosts =
    lib.concatMap (host: [
      host
      (flake.lib.tailnetHost (flake.lib.tailnetNode host))
    ]) hostNames
    ++ lib.mapAttrsToList (_: block: block.HostName) offTailnetHosts;

  # Flake hosts on a node of another name (wsl, on its Windows host's), by
  # their flake names.
  sharedNodeHosts =
    lib.genAttrs (lib.filter (host: flake.lib.tailnetNode host != host) hostNames)
      (host: {
        HostName = flake.lib.tailnetHost (flake.lib.tailnetNode host);
      });
  rexTerminfoHosts = "${config.xdg.configHome}/rex/terminfo-hosts";

  # The hosts that authorize the owner's login keys (modules/hosts/user).
  loginHosts =
    file:
    lib.concatMap (host: [
      host
      (flake.lib.tailnetHost (flake.lib.tailnetNode host))
    ]) (lib.filter (host: builtins.pathExists ../../../hosts/${host}/${file}) hostNames);
  nixosHosts = loginHosts "configuration.nix";
  darwinHosts = loginHosts "darwin-configuration.nix";
  # Apple's sshd names mldsa44 differently and cannot read the key, so the
  # Macs always take the RSA key.
  rsaHosts = darwinHosts ++ lib.optionals (!cfg.mldsa44Identity.enable) nixosHosts;
  # The private key stays in 1Password; this names it to the agent.
  rsaPublicKeyFile = ".ssh/1password-rsa.pub";

  relay = config.dotfiles.tailnetRelay;
  # The flake hosts by their bare names, which only MagicDNS resolves, apart
  # from offTailnetHosts.
  tailnetHosts = lib.subtractLists (lib.attrNames offTailnetHosts) hostNames ++ [
    (flake.lib.tailnetHost "*")
  ];
in
{
  imports = [
    inputs.oh-my-ghostty.homeModules.ssh-window
    ./agent-router.nix
  ];

  options.dotfiles.ssh = {
    enable = lib.mkEnableOption "ssh";
    client.enable = lib.mkEnableOption ''
      the OpenSSH client commands. Under WSL they are Windows' own, so
      1Password's Windows SSH agent serves them
    '';
    mldsa44Identity.enable = lib.mkEnableOption ''
      offering ~/.ssh/id_mldsa44_ed25519, the owner's mldsa44 login key, to
      the NixOS hosts. Only mudd holds it; other homes log in with the RSA
      key in 1Password
    '';
    windowMultiplexing.enable = lib.mkEnableOption ''
      WM-scoped SSH terminal multiplexing (oh-my-ghostty): the wrapped ssh
      binds each Ghostty window to its SSH context, and `ssh-window launch`
      (bound to the WM's terminal-spawn key) opens context-inheriting
      terminals. Requires Ghostty and a supported window manager.
    '';
  };

  config = lib.mkMerge [
    (lib.mkIf cfg.client.enable {
      home.packages = [ (if isWsl then pkgs.openssh-wsl else pkgs.openssh) ];
    })

    # Without this file the 1Password agent offers every SSH key item in the
    # default vaults, the GitHub App's keys among them, and servers stop
    # after six. A file it cannot parse stops the agent, and an empty one
    # serves no key, so the file is generated and never empty.
    (lib.mkIf (cfg.enable && osConfig != null && osConfig.dotfiles.security.onepasswordGui.enable) {
      assertions = [
        {
          assertion = flake.lib.sshKeys.agentItems != [ ];
          message = "flake.lib.sshKeys.agentItems is empty, so the 1Password agent would serve no key";
        }
      ];
      xdg.configFile."1Password/ssh/agent.toml".source = (pkgs.formats.toml { }).generate "agent.toml" {
        ssh-keys = map (item: { inherit item; }) flake.lib.sshKeys.agentItems;
      };
    })

    (lib.mkIf cfg.enable (
      let
        identityAgent =
          if isDarwin then
            "\"~/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock\""
          else
            "~/.1password/agent.sock";
      in
      {
        home.file.${rsaPublicKeyFile} = lib.mkIf (!isWsl) {
          text = flake.lib.sshKeys.rsa + "\n";
        };

        # On WSL, ssh is aliased to ssh.exe which uses Windows SSH config,
        # so this config is only relevant for native Linux and macOS
        programs.ssh = {
          enable = !isWsl;
          enableDefaultConfig = false;

          settings =
            offTailnetHosts
            // sharedNodeHosts
            // {
              # proxmox has only a root home, which the Macs' Rex reaches
              # through this alias.
              proxmox.User = "root";

              "*" = {
                IdentityAgent = identityAgent;
                ServerAliveInterval = 25;
                ServerAliveCountMax = 3;
              };

              # ssh offers agent keys before key files, so the mldsa44 key is
              # offered alone. Until it exists, the agent's keys remain.
              mldsa44 = lib.mkIf cfg.mldsa44Identity.enable {
                header = "Match host ${lib.concatStringsSep "," nixosHosts} exec \"test -f %d/.ssh/id_mldsa44_ed25519\"";
                IdentityFile = "~/.ssh/id_mldsa44_ed25519";
                IdentitiesOnly = true;
              };

              # Naming the RSA key puts it ahead of the agent's other keys,
              # which stay as the fallback.
              rsa-login = {
                header = "Match host ${lib.concatStringsSep "," rsaHosts}";
                IdentityFile = "~/${rsaPublicKeyFile}";
              };

              "github.com" = {
                IdentityFile = "~/${rsaPublicKeyFile}";
                IdentitiesOnly = true;
              };

              # Root on a host the agent is forwarded to can sign with it. Git
              # signing on the flake hosts, mars and venus included, needs it.
              forward-agent = {
                header = "Match host ${lib.concatStringsSep "," flakeHosts}";
                ForwardAgent = true;
              };

              rex-terminfo = {
                header = "Match !host ${lib.concatStringsSep "," flakeHosts} exec \"/bin/sh -c '[ x$TERM = xxterm-rex ] && ! grep -qxF -- %h ${rexTerminfoHosts} 2>/dev/null'\"";
                SetEnv.TERM = "xterm-256color";
              };

              # A home with a tailnet relay reaches tailnet hosts through it.
              tailnet-relay = lib.mkIf relay.enable {
                header = "Match host ${lib.concatStringsSep "," tailnetHosts}";
                ProxyCommand = "${relay.connect} %h %p";
              };

              # Hosts that run Rex's login server also have its guard in
              # /etc/ssh/ssh_config, which would downgrade the flake hosts too.
              # ssh keeps the first SetEnv it reads, and this file comes first.
              rex-terminfo-flake = {
                header = "Match host ${lib.concatStringsSep "," flakeHosts} exec \"/bin/sh -c '[ x$TERM = xxterm-rex ]'\"";
                SetEnv.TERM = "xterm-rex";
              };
            };
        };
      }
    ))
    (lib.mkIf (cfg.enable && cfg.windowMultiplexing.enable) {
      # Transport multiplexing lives here (not in the oh-my-ghostty module's
      # legacy matchBlocks) to match the settings-style ssh config above.
      # ControlPersist detaches the master, so closing the window that opened
      # a connection does not kill sessions in cloned windows.
      programs.ssh.settings."*" = {
        ControlMaster = "auto";
        ControlPath = "~/.ssh/control-%C";
        ControlPersist = "10m";
      };

      programs.ssh-window = {
        enable = true;
        configureControlMaster = false;
        backend = wmBackend;
      };
    })
  ];
}
