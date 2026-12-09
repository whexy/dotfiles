# How each home is reached, read from its evaluated configuration: its tailnet
# node, who can reach its sshd, its T3 Code server's routes, how its agents
# reach the model gateways, its Rex route, and its public tunnels.
# `nix eval --raw .#lib.hostNetwork.table` prints it. Standalone homes are
# read from x86_64-linux, the only system they run on.
{
  lib,
  self,
  tailnetHost,
  tailnetNode,
  t3,
}:
let
  systemHomes =
    kind: configurations:
    lib.concatLists (
      lib.mapAttrsToList (
        host: system:
        lib.mapAttrsToList (user: home: {
          inherit
            host
            user
            kind
            home
            ;
          os = system.config;
        }) (system.config.home-manager.users or { })
      ) configurations
    );

  standaloneHomes = lib.mapAttrsToList (
    name: configuration:
    let
      parts = lib.splitString "@" name;
    in
    {
      host = lib.last parts;
      user = lib.head parts;
      kind = "standalone";
      home = configuration.config;
      os = null;
    }
  ) self.legacyPackages.x86_64-linux.homeConfigurations;

  describe =
    {
      host,
      user,
      kind,
      home,
      os,
    }:
    let
      d = home.dotfiles;
      wsl = os != null && (os.wsl.enable or false);
      tailscaled =
        if os != null then os.dotfiles.network.tailscale.enable else d.llmGateways.tailnet.enable;
      relay = d.tailnetRelay.enable;
      node =
        if relay then
          d.tailnetRelay.hostName
        else if tailscaled then
          tailnetNode host
        else
          null;

      ssh =
        if os == null then
          if relay && d.tailnetRelay.serves ? ssh then "tailnet (relay)" else "not managed"
        else if !os.services.openssh.enable then
          "off"
        else if wsl then
          "tailnet (Windows node)"
        else if kind == "nixos" then
          if os.services.openssh.openFirewall then "every interface" else "tailnet"
        else if os.dotfiles.network.tailscaleOnly.interfaces != [ ] then
          "tailnet (pf)"
        else
          "every interface";

      server = d.t3code.enable && d.t3code.server.enable;
      t3Tailnet =
        if !server then
          null
        else if d.t3code.server.relay.enable then
          "https://${tailnetHost d.tailnetRelay.hostName}:${toString t3.tailnetPort}"
        else if d.t3code.server.tailnet.enable then
          "https://${tailnetHost (tailnetNode host)}:${toString t3.tailnetPort}"
        else
          null;

      tunnels = lib.mapAttrsToList (_: s: s.hostname) d.tunnels.services;
    in
    {
      home = "${user}@${host}";
      inherit kind ssh;
      tailnet =
        if node == null then
          null
        else
          "${node} (${
            if relay then
              "relay"
            else if wsl then
              "Windows"
            else
              "tailscaled"
          })";
      t3 = t3Tailnet;
      gateways =
        if !d.agents.enable then
          null
        else if d.llmGateways.relay.enable then
          "relay"
        else if d.llmGateways.tailnet.enable then
          "tailnet"
        else
          "public";
      rex = d.terminal.rex.route;
      public = if tunnels == [ ] then null else lib.concatStringsSep " " tunnels;
      publicRunning = d.tunnels.enable;
    };

  homes = map describe (
    systemHomes "nixos" self.nixosConfigurations
    ++ systemHomes "darwin" self.darwinConfigurations
    ++ standaloneHomes
  );

  columns = [
    {
      title = "HOME";
      cell = h: h.home;
    }
    {
      title = "TAILNET NODE";
      cell = h: h.tailnet;
    }
    {
      title = "SSHD";
      cell = h: h.ssh;
    }
    {
      title = "T3 ON TAILNET";
      cell = h: h.t3;
    }
    {
      title = "GATEWAYS";
      cell = h: h.gateways;
    }
    {
      title = "REX";
      cell = h: h.rex;
    }
    {
      title = "PUBLIC TUNNELS";
      cell = h: if h.public != null && !h.publicRunning then "${h.public} (not run)" else h.public;
    }
  ];

  cells = row: map (c: if c.cell row == null then "-" else toString (c.cell row)) columns;
  rows = [ (map (c: c.title) columns) ] ++ map cells homes;
  widths = lib.genList (i: lib.foldl' lib.max 0 (map (r: lib.stringLength (lib.elemAt r i)) rows)) (
    lib.length columns
  );
  pad = width: s: s + lib.concatStrings (lib.replicate (width - lib.stringLength s) " ");
  line =
    row: lib.trimWith { end = true; } (lib.concatStringsSep "  " (lib.zipListsWith pad widths row));
in
{
  inherit homes;
  table = lib.concatMapStrings (row: line row + "\n") rows;
}
