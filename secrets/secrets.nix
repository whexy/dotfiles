# Recipients for the agenix CLI; no Nix config imports this file.
let
  # Groups are attribute sets so that `//` merges them without duplicates and
  # removeAttrs subtracts from them.
  members =
    names:
    builtins.listToAttrs (
      map (name: {
        inherit name;
        value = name;
      }) names
    );

  # NixOS and nix-darwin hosts, which decrypt system secrets with
  # /etc/agenix/key.txt.
  hosts = members [
    "chicago"
    "deimos"
    "mudd"
    "neith"
    "phobos"
    "seeley"
    "sheridan"
    "wsl"
    "zoozve"
  ];

  # Home Manager users, which decrypt with ~/.config/age/key.txt.
  users = members [
    "wenxuan@mars"
    "wenxuan@venus"
    "whexy@chicago"
    "whexy@deimos"
    "whexy@mudd"
    "whexy@neith"
    "whexy@phobos"
    "whexy@seeley"
    "whexy@sheridan"
    "whexy@wsl"
    "whexy@zoozve"
  ];

  roots = members [
    "root@b3srv0"
    "root@nas"
  ];

  # Editors decrypt every file, which `agenix -r` needs to rekey from them.
  editors = {
    inherit (users) "whexy@mudd" "whexy@sheridan";
  };

  # keys/<name>.pub is the key.pub beside that machine's identity
  # (/etc/agenix for a host, ~/.config/age for a home), read from the machine,
  # so a member without one fails evaluation instead of being left out.
  pq = name: builtins.replaceStrings [ "\n" ] [ "" ] (builtins.readFile (./keys + "/${name}.pub"));
  # Machines without a post-quantum key, which get no file. Each rejoins its
  # files once its key is in keys/ and they are rekeyed.
  offline = [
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
  # runs it. terraform/tunnels outputs the tokens (`nix run .#host-tunnels -- seal`).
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
  # Registration tokens of sheridan's Actions runners (dotfiles.githubRunners).
  "github-runner-t3code.age".publicKeys = toPq { inherit (hosts) sheridan; };
  "github-runner-simple-studio.age".publicKeys = toPq { inherit (hosts) sheridan; };

  # A copy of the Woodpecker secret rollout_mldsa_key, the ML-DSA seed CI signs
  # rollout announcements with (packages/dotfiles-upgraded). Hosts accept no
  # other signature: without it, they learn of a commit only by polling GitHub
  # until they carry a new key. No host decrypts it.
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
        "root@nas"
        ;
    }
  );

  "ai-proxy-api-key.age".publicKeys = toPq homes;
  "cf-access-dotfiles-id.age".publicKeys = toPq homes;
  "cf-access-dotfiles-secret.age".publicKeys = toPq homes;
  "kube-clusters-work.age".publicKeys = toPq (devUsers // roots);
  # VNC password of the agents' screens, for the homes with the agent cap.
  "agent-screen-password.age".publicKeys = toPq {
    inherit (users)
      "whexy@deimos"
      "whexy@mudd"
      "whexy@neith"
      "whexy@phobos"
      "whexy@seeley"
      "whexy@wsl"
      "whexy@zoozve"
      ;
  };
  "openai-api-key.age".publicKeys = toPq homes;
  "t3-push-host-token.age".publicKeys = toPq homes;
  # Bearer token for wetype-asr (clusters-work), for the transcribe CLI.
  "wetype-asr-transcribe-token.age".publicKeys = toPq homes;
  "woodpecker-token.age".publicKeys = toPq devUsers;
  # A Tailscale OAuth client secret that mints tag:tailnet-relay keys, for
  # the homes that run dotfiles.tailnetRelay.
  "tailnet-relay-oauth.age".publicKeys = toPq {
    inherit (homes) "wenxuan@mars" "wenxuan@venus" "root@b3srv0";
  };
  # Host keys of dotfiles.ssh.userServer; lib/ssh-keys.nix has the public
  # halves.
  "ssh-host/mars.age".publicKeys = toPq { inherit (users) "wenxuan@mars"; };
  "ssh-host/venus.age".publicKeys = toPq { inherit (users) "wenxuan@venus"; };
  # The offline homes have no tunnel token until each has a post-quantum key.
  "cloudflared/t3-b3srv0.age".publicKeys = tunnel "root@b3srv0";
  "cloudflared/t3-chicago.age".publicKeys = tunnel "whexy@chicago";
  "cloudflared/t3-deimos.age".publicKeys = tunnel "whexy@deimos";
  "cloudflared/t3-mars.age".publicKeys = tunnel "wenxuan@mars";
  "cloudflared/t3-mudd.age".publicKeys = tunnel "whexy@mudd";
  "cloudflared/t3-nas.age".publicKeys = tunnel "root@nas";
  "cloudflared/t3-neith.age".publicKeys = tunnel "whexy@neith";
  "cloudflared/t3-phobos.age".publicKeys = tunnel "whexy@phobos";
  "cloudflared/t3-seeley.age".publicKeys = tunnel "whexy@seeley";
  "cloudflared/t3-sheridan.age".publicKeys = tunnel "whexy@sheridan";
  "cloudflared/t3-venus.age".publicKeys = tunnel "wenxuan@venus";
  "cloudflared/t3-zoozve.age".publicKeys = tunnel "whexy@zoozve";
  # Homes that enable tooling.appStoreConnect: the dev and headless-mac homes.
  "app-store-connect-api-key.age".publicKeys = toPq devUsers;
  # Homes that enable tooling.simpleStudio: sheridan, where simple-pipe's
  # TestFlight script builds. SimpleStudio's own App Store Connect key and
  # Apple Distribution identity (a .p12).
  "simplestudio-asc-api-key.age".publicKeys = toPq { inherit (users) "whexy@sheridan"; };
  "simplestudio-distribution-p12.age".publicKeys = toPq { inherit (users) "whexy@sheridan"; };
  # Homes that enable tooling.cloudflare.apiToken: the dev homes.
  "cloudflare-api-token.age".publicKeys = toPq devUsers;
  # Homes that enable tooling.cloudflare.terraformToken: mudd, where
  # clusters-work's Terraform and terraform/tunnels run.
  "cloudflare-terraform-token.age".publicKeys = toPq { inherit (users) "whexy@mudd"; };
  # S3 credentials of the R2 bucket dotfiles-tfstate, which holds the host
  # tunnels' OpenTofu state (terraform/tunnels), for mudd, where it runs.
  "terraform-state.age".publicKeys = toPq { inherit (users) "whexy@mudd"; };
  # Homes that enable tooling.clustersWorkKey: the dev homes.
  # clusters-work's agenix identity (an OpenSSH ed25519 private key), its
  # only escrow.
  "clusters-work-devkey.age".publicKeys = toPq devUsers;
  # Homes that enable vcs.gh.token: the dev and headless-mac homes.
  # A classic personal access token with every scope, so that agents never stop
  # for a missing permission, and no expiry: once it stops working, so do git,
  # gh and private flakes on every one of them.
  "github-token.age".publicKeys = toPq devUsers;
  # Homes that enable tooling.aws: the dev homes.
  "aws-credentials.age".publicKeys = toPq devUsers;
  # The Atuin module decrypts these during activation, not via age.secrets.
  "atuin-key.age".publicKeys = toPq users;
  "atuin-session.age".publicKeys = toPq users;
}
