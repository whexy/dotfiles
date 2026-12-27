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
  inherit (flake.lib) hostNames;
  inherit (pkgs.stdenv.hostPlatform) isDarwin;
  isWsl = osConfig != null && osConfig.dotfiles.platform.wsl.enable;

  # The WM owning the terminal-spawn keybinding owns window identity too.
  wmBackend =
    if isDarwin then
      "aerospace"
    else if config.dotfiles.wm.niri.enable then
      "niri"
    else
      "auto";

  rexTerminfoHosts = "~/.config/rex/terminfo-hosts";

  # The private key stays in 1Password; this names it to the agent.
  rsaPublicKeyFile = ".ssh/1password-rsa.pub";
  pinnedHostsFile = ".ssh/known_hosts.pinned";

  relay = config.dotfiles.tailnetRelay;

  # The hosts that authorize the owner's login keys (modules/hosts/user).
  # Apple's sshd names mldsa44 differently and cannot read the key, so the
  # Macs always take the RSA key.
  takesRsaKey =
    host:
    let
      has = file: builtins.pathExists ../../../hosts/${host}/${file};
    in
    has "darwin-configuration.nix" || (has "configuration.nix" && !cfg.mldsa44Identity.enable);

  # The shared servers, off the tailnet, are reached through their relays,
  # which lead to dotfiles.ssh.userServer. Any user there can take a loopback
  # port, so clients accept the pinned key alone.
  sharedServers = flake.lib.sshKeys.userServerHosts;
  relayNode = host: flake.lib.tailnetHost "${host}-relay";

  # Both names of a machine, since ssh looks a key up by the one it was given.
  pinnedHosts =
    lib.mapAttrsToList (host: key: "${relayNode host} ${key}") sharedServers
    ++ lib.mapAttrsToList (
      host: key: "${host},${flake.lib.tailnetHost (flake.lib.tailnetNode host)} ${key}"
    ) flake.lib.sshKeys.machineHosts;

  # One block for each host of this flake, by its bare name and its tailnet
  # name. The tag stands for all of them in the rules after these blocks.
  machine =
    host:
    let
      shared = sharedServers ? ${host};
      node = if shared then relayNode host else flake.lib.tailnetHost (flake.lib.tailnetNode host);
    in
    {
      header = "Host ${host} ${node}";
      Tag = "my-machines";
    }
    // lib.optionalAttrs (node != flake.lib.tailnetHost host) { HostName = node; }
    // lib.optionalAttrs shared {
      User = "wenxuan";
    }
    // lib.optionalAttrs (shared || flake.lib.sshKeys.machineHosts ? ${host}) {
      StrictHostKeyChecking = "yes";
      UserKnownHostsFile = "~/${pinnedHostsFile}";
    }
    # nas has only a root home, which the Macs' Rex reaches by this name.
    // lib.optionalAttrs (host == "nas") { User = "root"; }
    # Ahead of the agent's other keys, which stay as the fallback.
    // lib.optionalAttrs (takesRsaKey host) { IdentityFile = "~/${rsaPublicKeyFile}"; };

  # The text of a rule's header, with a comment for whoever reads the file.
  rule = comment: match: "# ${comment}\n${match}";
  machines = lib.imap0 (
    i: host:
    let
      block = machine host;
    in
    block
    // lib.optionalAttrs (i == 0) {
      header = rule "My machines. The tag selects them all in the rules below." block.header;
    }
  ) hostNames;
in
{
  imports = [
    inputs.oh-my-ghostty.homeModules.ssh-window
    ./agent-router.nix
    ./user-server.nix
  ];

  options.dotfiles.ssh = {
    enable = lib.mkEnableOption "ssh";
    client.enable = lib.mkEnableOption ''
      the OpenSSH client commands. Under WSL they are Windows' own, so
      1Password's Windows SSH agent serves them
    '';
    mldsa44Identity.enable = lib.mkEnableOption ''
      offering ~/.ssh/id_mldsa44_ed25519, the owner's mldsa44 login key, to
      every host after the agent's keys. Only mudd holds it; other homes log
      in with the RSA key in 1Password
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
        home.file.${pinnedHostsFile} = lib.mkIf (!isWsl) {
          text = lib.concatLines pinnedHosts;
        };

        # Under WSL the ssh on PATH is Windows' ssh.exe (openssh-wsl), which
        # reads the Windows config.
        programs.ssh = {
          enable = !isWsl;
          enableDefaultConfig = false;

          # ssh keeps the first value it reads for most options, and a `Match`
          # sees only the tags and host names set before it, so the machines
          # come first and every rule has its place.
          settings =
            let
              inherit (lib.hm.dag) entriesBefore entryBefore entryAfter;
              inRex = "/bin/sh -c 'test x$TERM = xxterm-rex'";
            in
            entriesBefore "machine" [ "github.com" ] machines
            // {
              "github.com" = entryBefore [ "forward-agent" ] {
                IdentityFile = "~/${rsaPublicKeyFile}";
                IdentitiesOnly = true;
              };

              # Root on a host the agent is forwarded to can sign with it. Git
              # signing on the flake hosts, mars and venus included, needs it.
              forward-agent = entryAfter [ "github.com" ] {
                header = rule "Only my own machines may use my SSH agent." "Match tagged my-machines";
                ForwardAgent = true;
              };

              # MagicDNS resolves the bare names only in the relay.
              relay-machines = lib.mkIf relay.enable (
                entryAfter [ "forward-agent" ] {
                  header = rule "This server is off the tailnet, and reaches it through its relay." "Match tagged my-machines";
                  ProxyCommand = "${relay.connect} %h %p";
                }
              );
              relay-tailnet = lib.mkIf relay.enable (
                entryAfter [ "relay-machines" ] {
                  header = "Host ${flake.lib.tailnetHost "*"}";
                  ProxyCommand = "${relay.connect} %h %p";
                }
              );

              # Every home in this flake installs xterm-rex (base cap). Hosts
              # that run Rex's login server also have its guard in
              # /etc/ssh/ssh_config, which would downgrade these hosts too, so
              # this sets the type even where it is unchanged.
              rex-terminfo-machines = entryAfter [ "forward-agent" "relay-tailnet" ] {
                header = rule "Rex terminals: my machines know xterm-rex." "Match tagged my-machines exec \"${inRex}\"";
                SetEnv.TERM = "xterm-rex";
              };
              # The same rule as Rex's own guard.
              rex-terminfo = entryAfter [ "rex-terminfo-machines" ] {
                header = rule "Others do once `rex terminfo host` recorded them." "Match exec \"/bin/sh -c 'test x$TERM = xxterm-rex && ! grep -sqxF -- %h ${rexTerminfoHosts}'\"";
                SetEnv.TERM = "xterm-256color";
              };

              "*" = {
                IdentityAgent = identityAgent;
                # ssh offers agent keys before key files, so this key signs
                # only where no agent key is accepted, or no agent is reachable.
                IdentityFile = lib.mkIf cfg.mldsa44Identity.enable "~/.ssh/id_mldsa44_ed25519";
                ServerAliveInterval = 25;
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
