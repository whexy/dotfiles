# Every tunnel a home declares in dotfiles.tunnels.services, by tunnel name:
# its public name and the home that runs it. terraform/tunnels creates one for
# each, whether or not the home runs it yet (dotfiles.tunnels.enable).
# Standalone homes are read from x86_64-linux, the only system they run on.
{ lib, self }:
let
  systemHomes =
    configurations:
    lib.concatLists (
      lib.mapAttrsToList (
        host: system:
        lib.mapAttrsToList (user: home: {
          home = "${user}@${host}";
          inherit (home.dotfiles.tunnels) services;
        }) (system.config.home-manager.users or { })
      ) configurations
    );

  standaloneHomes = lib.mapAttrsToList (home: configuration: {
    inherit home;
    inherit (configuration.config.dotfiles.tunnels) services;
  }) self.legacyPackages.x86_64-linux.homeConfigurations;

  entries =
    lib.concatMap
      (
        { home, services }:
        lib.mapAttrsToList (_: service: {
          name = service.tunnel;
          value = {
            inherit home;
            inherit (service) hostname;
          };
        }) services
      )
      (systemHomes self.nixosConfigurations ++ systemHomes self.darwinConfigurations ++ standaloneHomes);

  duplicates = lib.filter (name: lib.count (e: e.name == name) entries > 1) (
    lib.unique (map (e: e.name) entries)
  );
in
assert lib.assertMsg (
  duplicates == [ ]
) "tunnels declared by more than one home: ${lib.concatStringsSep ", " duplicates}";
lib.listToAttrs entries
