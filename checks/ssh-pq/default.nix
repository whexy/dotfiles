# sshd as the NixOS hosts run it (the services group, hardened) presents an
# mldsa44 host key and takes or refuses each login key type. The keys are
# made at run time, so sshd reads them from ~/.ssh/authorized_keys.
{ pkgs, ... }:
pkgs.testers.runNixOSTest {
  name = "ssh-pq";

  nodes = {
    server = {
      imports = [
        ../../modules/hosts/services/default.nix
        ../../modules/hosts/services/nixos.nix
      ];
      dotfiles.services.openssh = {
        enable = true;
        hardened = true;
      };
      users.users.alice.isNormalUser = true;
    };
    client = { };
  };

  testScript = ''
    keys = {
        "mldsa44": "-t mldsa44-ed25519",
        "rsa4096": "-t rsa -b 4096",
        "ed25519": "-t ed25519",
        "rsa2048": "-t rsa -b 2048",
    }
    accepted = ["mldsa44", "rsa4096"]
    refused = ["ed25519", "rsa2048"]

    start_all()
    server.wait_for_unit("sshd.service")
    server.wait_for_open_port(22)

    with subtest("the server presents an mldsa44 host key"):
        client.succeed(
            "ssh-keyscan -t ssh-mldsa44-ed25519 server | grep '^server ssh-mldsa44-ed25519 '"
        )

    server.succeed("install -d -m 700 -o alice -g users /home/alice/.ssh")
    fingerprints = {}
    for name, args in keys.items():
        client.succeed(f'ssh-keygen -q {args} -N "" -C {name} -f /root/{name}')
        public = client.succeed(f"cat /root/{name}.pub").strip()
        server.succeed(f"echo '{public}' >> /home/alice/.ssh/authorized_keys")
        fingerprints[name] = client.succeed(f"ssh-keygen -l -f /root/{name}.pub").split()[1]
    server.succeed("chown alice:users /home/alice/.ssh/authorized_keys")

    def login(name):
        return (
            "ssh -o BatchMode=yes -o StrictHostKeyChecking=no -o IdentitiesOnly=yes"
            f" -o HostKeyAlgorithms=ssh-mldsa44-ed25519 -i /root/{name} alice@server true"
        )

    for name in accepted:
        with subtest(f"sshd accepts the {name} key"):
            client.succeed(login(name))
            server.succeed(
                f"journalctl -u sshd | grep 'Accepted publickey for alice .* {fingerprints[name]}'"
            )

    for name in refused:
        with subtest(f"sshd refuses the {name} key"):
            client.fail(login(name))
            server.fail(f"journalctl -u sshd | grep 'Accepted publickey .* {fingerprints[name]}'")
  '';
}
