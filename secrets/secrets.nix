# Recipients for the agenix CLI; no Nix config imports this file.
let
  # /etc/ssh/ssh_host_ed25519_key.pub, which NixOS and nix-darwin decrypt
  # system secrets with.
  hosts = {
    chicago = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJKDW6JzkLOjhvWBBhFiZqMxeRW706rS2XNdgEFeXjVA";
    deimos = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEX+M4F9kvZeY0HL6nZ+pdzxmH2eUK3mrNHsWUNQhW0N";
    ellison = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGmKjt3NKyjfZ0wWugesDqfxGrDo6GK1i5g8NXttpvkF";
    golf = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMLXuOJLk3WydJQdeb6LDj+vfQ+G2kUdQoI6C/ABOv58";
    mudd = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHweAJnGQrHf/t2EOAavCKDZtsjg4Q/Zt1V1PsquukPY";
    neith = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILQIARHRd1ViGxJdYPkJ7isZXOD+S2j3ItQTXKarDOc6";
    phobos = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGbhWOqXDEtfysEd61b8XX/Wr6Ven5G4OrE9Oecz74kz";
    seeley = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIN4F2FWDUC2Hbm0j8ea8Uria2Vs5ELYeKbQ4GiLqxaiE";
    sheridan = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIL2VhPwM8AFgc6T15gH7v+D2ZS4srKao5jOhdP6qeWbQ";
    wsl = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIK+7HM6BBfFS6Mv/fYYoTzLzd6PHL/gtKmPAeQoXZbxj";
    zoozve = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIENXsMYiQGTdDoLena08gPfUEkYSd3GLCvAXBE/XEYDC";
  };

  # ~/.ssh/agenix_ed25519.pub of each non-root Home Manager user, generated on
  # that machine: the user cannot read the host key.
  users = {
    "wenxuan@mars" = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMQzevRGCONPhEjcZlbH5DiTriJ5WyqWoXsFOHoYzk0o";
    "wenxuan@venus" =
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMwznMOaovDAHAi2vU4cfbx4uwmuqR9pmcYA0Ve1Ab9f";
    "whexy@chicago" =
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIN8J4tuNzSqYYuWv+vGmmvgfjUhSO1T+WJnCWkpVvZc4";
    "whexy@deimos" = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIN3YA2Vx5EYRn2vuSid5G/BzDfK3wULoXFWf4Efd/JJU";
    "whexy@ellison" =
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIETKJhd4OHRakgkAbntRTvt/4cj2oDBKKhLh55gvme/a";
    "whexy@golf" = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIIcZv8ImlFl7aNuRHzMiROXxkgh3D/cG2VlFF/F/dUuK";
    "whexy@mudd" = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKc9WtUCHV8+FQJTvQPmrsMzN/bpRU3VG6szPOs78pl0";
    "whexy@neith" = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIIgWbExsQ8bBnENvE0qWKZdqIi1Ly/B4nbwoTSTGNHET";
    "whexy@phobos" = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEH1m2rQSOQYLXTTT2QCkAniCSoSW09EIGB1zkfweClT";
    "whexy@seeley" = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINEV9+rq4pni+ACHe0hRX10z8eCWaLTYPWxHMjv/axnI";
    "whexy@sheridan" =
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIE7F43UkfH7I8FMwMQqjA5YPcJ2TyQMufq2Py7d7Foml";
    "whexy@wsl" = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBH3ie0J1FTRKMMyHYe4onCahqOIV+Thb9iGYvztfbwf";
    "whexy@zoozve" = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPzpSG9crdyeU1CGCpO20NlG7W2SRUYOI3QSZd3lj1As";
  };

  # Root homes decrypt with their machine's host key.
  roots = {
    "root@b3srv0" = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKv4HiGCUjZM6nxz/M09o+weKfVqhx6NZAvOUEurXE0o";
    "root@proxmox" = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIG1F40J8KZa6PZOfBPQdaFWmTZLsvEqQJSUwo4MCeame";
  };

  # Editors decrypt every file, which `agenix -r` needs to rekey from them.
  editors = {
    inherit (users) "whexy@mudd" "whexy@sheridan";
  };
  to = group: builtins.attrValues (group // editors);

  # A file switches to post-quantum recipients by taking `toPq` of the same
  # group. keys/<name>.pub is the key.pub beside that machine's identity
  # (/etc/agenix for a host, ~/.config/age for a home), read from the machine,
  # so a member without one fails evaluation instead of being left out.
  pq = name: builtins.replaceStrings [ "\n" ] [ "" ] (builtins.readFile (./keys + "/${name}.pub"));
  # Offline when the files began to switch. Each rejoins a file once its key is
  # in keys/ and the file is rekeyed.
  offline = [
    "ellison"
    "golf"
    "root@proxmox"
    "seeley"
    "whexy@ellison"
    "whexy@golf"
    "whexy@seeley"
    "whexy@wsl"
    "wsl"
  ];
  toPq =
    group:
    map pq (
      builtins.filter (name: !(builtins.elem name offline)) (builtins.attrNames (group // editors))
    );

  homes = users // roots;
  # The token of each public tunnel (modules/home/tunnels), for the home that
  # runs it. clusters-work's Terraform outputs the tokens.
  tunnel = home: toPq { ${home} = homes.${home}; };
  # The shared servers mars and venus, where other admins have root, hold
  # none of these account credentials.
  devUsers = removeAttrs users [
    "wenxuan@mars"
    "wenxuan@venus"
  ];
in
{
  "beszel-token.age".publicKeys = toPq hosts;
  # Registration token of sheridan's t3code TestFlight runner
  # (dotfiles.services.t3codeRunner).
  "github-runner-t3code.age".publicKeys = toPq { inherit (hosts) sheridan; };

  # A copy of the Woodpecker secret rollout_mldsa_key, the ML-DSA seed CI signs
  # rollout announcements with (packages/dotfiles-upgraded). Once hosts take
  # only ML-DSA, losing it strands every host on its generation. No host
  # decrypts it.
  "rollout-mldsa-key.age".publicKeys = toPq { };
  # Bearer token of the auto-upgrade failure webhook, for every
  # dotfiles-upgraded daemon: the system hosts' and those of the standalone
  # homes that run their own.
  "upgrade-webhook-token.age".publicKeys = toPq (
    hosts
    // {
      inherit (homes)
        "wenxuan@mars"
        "wenxuan@venus"
        "root@b3srv0"
        "root@proxmox"
        ;
    }
  );

  "ai-proxy-api-key.age".publicKeys = toPq homes;
  "cf-access-dotfiles-id.age".publicKeys = toPq homes;
  "cf-access-dotfiles-secret.age".publicKeys = toPq homes;
  # Not the shared servers mars and venus either.
  "kube-clusters-work.age".publicKeys = toPq (
    removeAttrs homes [
      "wenxuan@mars"
      "wenxuan@venus"
    ]
  );
  "magpie-api-key.age".publicKeys = toPq homes;
  "openai-api-key.age".publicKeys = toPq homes;
  "t3-push-host-token.age".publicKeys = toPq homes;
  # Bearer token for wetype-asr (clusters-work), for the transcribe CLI.
  "wetype-asr-transcribe-token.age".publicKeys = toPq homes;
  "woodpecker-token.age".publicKeys = toPq (removeAttrs devUsers [ "whexy@sheridan" ]);
  # A Tailscale OAuth client secret that mints tag:tailnet-relay keys, for
  # the homes that run dotfiles.tailnetRelay.
  "tailnet-relay-oauth.age".publicKeys = toPq {
    inherit (homes) "wenxuan@mars" "wenxuan@venus" "root@b3srv0";
  };
  # The offline homes have no tunnel token until each has a post-quantum key.
  "cloudflared-spark-sheridan.age".publicKeys = tunnel "whexy@sheridan";
  "cloudflared-t3-b3srv0.age".publicKeys = tunnel "root@b3srv0";
  "cloudflared-t3-chicago.age".publicKeys = tunnel "whexy@chicago";
  "cloudflared-t3-deimos.age".publicKeys = tunnel "whexy@deimos";
  "cloudflared-t3-mars.age".publicKeys = tunnel "wenxuan@mars";
  "cloudflared-t3-mudd.age".publicKeys = tunnel "whexy@mudd";
  "cloudflared-t3-neith.age".publicKeys = tunnel "whexy@neith";
  "cloudflared-t3-phobos.age".publicKeys = tunnel "whexy@phobos";
  "cloudflared-t3-sheridan.age".publicKeys = tunnel "whexy@sheridan";
  "cloudflared-t3-venus.age".publicKeys = tunnel "wenxuan@venus";
  "cloudflared-t3-zoozve.age".publicKeys = tunnel "whexy@zoozve";
  # Homes that enable tooling.appStoreConnect: the dev and dev-lite homes.
  "app-store-connect-api-key.age".publicKeys = toPq devUsers;
  # Homes that enable tooling.simpleStudio: sheridan, where simple-pipe's
  # TestFlight script builds. SimpleStudio's own App Store Connect key and
  # Apple Distribution identity (a .p12).
  "simplestudio-asc-api-key.age".publicKeys = toPq { inherit (users) "whexy@sheridan"; };
  "simplestudio-distribution-p12.age".publicKeys = toPq { inherit (users) "whexy@sheridan"; };
  # Homes that enable tooling.cloudflare.apiToken: the dev and dev-lite homes.
  "cloudflare-api-token.age".publicKeys = toPq devUsers;
  # Homes that enable tooling.cloudflare.terraformToken: mudd, where
  # clusters-work's Terraform runs.
  "cloudflare-terraform-token.age".publicKeys = toPq { inherit (users) "whexy@mudd"; };
  # Homes that enable tooling.clustersWorkKey: the dev and dev-lite homes.
  # clusters-work's agenix identities, each's only escrow: the classic dev
  # key (an OpenSSH ed25519 private key), which its node secrets still name,
  # and the post-quantum one (age-keygen -pq) of its dev-key-only files.
  "clusters-work-devkey.age".publicKeys = to devUsers;
  "clusters-work-devkey-pq.age".publicKeys = toPq devUsers;
  # Homes that enable tooling.aws: the dev and dev-lite homes.
  "aws-credentials.age".publicKeys = toPq devUsers;
  # The Atuin module decrypts these during activation, not via age.secrets.
  "atuin-key.age".publicKeys = toPq users;
  "atuin-session.age".publicKeys = toPq users;
}
