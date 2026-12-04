# A host and a Home Manager user each generate their post-quantum identity on
# first boot, decrypt a file encrypted only to it beside a classic SSH file,
# and agenix-pq-check accepts only the post-quantum file.
#
#   nix build .#agenix-pq-check.vmTest
{
  pkgs,
  inputs,
  flake,
}:
let
  checker = flake.packages.${pkgs.stdenv.hostPlatform.system}.agenix-pq-check;
in
pkgs.testers.runNixOSTest {
  name = "agenix-post-quantum";

  nodes.machine =
    { config, ... }:
    {
      imports = [
        inputs.agenix.nixosModules.default
        flake.lib.agenixPq.system
        inputs.home-manager.nixosModules.home-manager
      ];

      services.openssh.enable = true;
      environment.systemPackages = [
        pkgs.age
        checker
      ];

      # Encrypted in the test to the identities the machine generates.
      age.secrets = {
        pq.file = "/var/lib/agenix-test/pq.age";
        classic.file = "/var/lib/agenix-test/classic.age";
      };

      users.users.alice = {
        isNormalUser = true;
        linger = true;
      };
      home-manager = {
        useGlobalPkgs = true;
        users.alice =
          { config, ... }:
          {
            imports = [
              inputs.agenix.homeManagerModules.default
              flake.lib.agenixPq.home
            ];
            age.identityPaths = [ config.age.key.path ];
            age.secrets.pq.file = "/home/alice/pq.age";
            home.stateVersion = "26.05";
          };
      };

      system.stateVersion = config.system.nixos.release;
    };

  testScript =
    { nodes, ... }:
    ''
      import json

      ids = json.loads('${builtins.toJSON nodes.machine.age.identityPaths}')
      assert ids[0] == "/etc/agenix/key.txt", ids
      assert "/etc/ssh/ssh_host_ed25519_key" in ids, ids

      machine.wait_for_unit("multi-user.target")

      with subtest("the host generates its identity, root-only"):
          machine.succeed("test \"$(stat -c '%U %a' /etc/agenix/key.txt)\" = 'root 600'")
          machine.succeed("test \"$(stat -c '%U %a' /etc/agenix/key.pub)\" = 'root 644'")
          machine.succeed("grep -q '^AGE-SECRET-KEY-PQ-1' /etc/agenix/key.txt")
          machine.succeed("grep -q '^age1pq1' /etc/agenix/key.pub")
          pub = machine.succeed("cat /etc/agenix/key.pub")

      with subtest("the host decrypts an age1pq-only file and a classic one"):
          machine.succeed(
              "mkdir -p /var/lib/agenix-test",
              "echo pq-secret | age -R /etc/agenix/key.pub -o /var/lib/agenix-test/pq.age",
              "echo classic-secret | age -R /etc/ssh/ssh_host_ed25519_key.pub -o /var/lib/agenix-test/classic.age",
              "/run/current-system/activate",
          )
          assert machine.succeed("cat /run/agenix/pq").strip() == "pq-secret"
          assert machine.succeed("cat /run/agenix/classic").strip() == "classic-secret"
          assert machine.succeed("cat /etc/agenix/key.pub") == pub, "activation replaced the key"

      with subtest("a home generates its identity and decrypts with it"):
          machine.wait_for_unit("home-manager-alice.service")
          machine.succeed("test \"$(stat -c '%U %a' /home/alice/.config/age/key.txt)\" = 'alice 600'")
          machine.succeed("test \"$(stat -c '%U %a' /home/alice/.config/age/key.pub)\" = 'alice 644'")
          machine.succeed(
              "su alice -c 'echo home-secret | age -R ~/.config/age/key.pub -o ~/pq.age'",
          )
          machine.wait_for_unit("user@1000.service")
          machine.succeed("su alice -c 'XDG_RUNTIME_DIR=/run/user/1000 systemctl --user restart agenix'")
          assert machine.succeed("cat /run/user/1000/agenix/pq").strip() == "home-secret"

      with subtest("agenix-pq-check passes only post-quantum files"):
          d = "/var/lib/agenix-test"
          machine.succeed(f"agenix-pq-check {d}/pq.age 1 /home/alice/pq.age 1")
          machine.succeed(
              f"age-keygen -o {d}/x25519.txt",
              f"echo x | age -r \"$(age-keygen -y {d}/x25519.txt)\" -o {d}/x25519.age",
              # A post-quantum header with an X25519 stanza spliced in.
              f"{{ head -1 {d}/pq.age; grep -a -A1 '^-> X25519' {d}/x25519.age; tail -n +2 {d}/pq.age; }} > {d}/mixed.age",
          )
          for bad, why in [
              ("classic.age 1", "classic stanzas: ssh-ed25519"),
              ("x25519.age 1", "classic stanzas: X25519"),
              ("mixed.age 2", "classic stanzas: X25519"),
              ("pq.age 2", "1 recipients, secrets.nix lists 2"),
          ]:
              out = machine.fail(f"agenix-pq-check {d}/{bad} 2>&1")
              assert why in out, out
    '';
}
