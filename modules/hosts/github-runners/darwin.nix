# Persistent runners share the Mac's Nix store and keep Xcode caches between
# releases. A personal account has no shared runners, so each repository gets
# its own, under its own user: whexy/t3code is public, and nothing its jobs
# leave behind may reach simple-pipe's signing.
#
# A pull request can rewrite any workflow, so the workflow's own `if:` and
# `runs-on` guard nothing here; the job-started hook below is the boundary.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.dotfiles.githubRunners;
  home = "/Users/${config.system.primaryUser}";
  # Apple's intermediates, by SHA-1 fingerprint: WWDR G3 for development and
  # distribution certificates, Developer ID G2 for the desktop app's.
  intermediates = {
    "06EC06599F4ED0027CC58956B4D3AC1255114F35" = pkgs.fetchurl {
      url = "https://www.apple.com/certificateauthority/AppleWWDRCAG3.cer";
      hash = "sha256-3PIYeMd/QZjktGFPA9aW2JxmxmAI1CROG5kWGqyRYB8=";
    };
    "5B45F61068B29FCC8FFFF1A7E99B78DA9E9C4635" = pkgs.fetchurl {
      url = "https://www.apple.com/certificateauthority/DeveloperIDG2CA.cer";
      hash = "sha256-8WzTxUx/g86kvxo+aggZyKqo5KFSj9FEcV81BkPS3zo=";
    };
  };

  runners = lib.filter (runner: runner.enable) [
    {
      inherit (cfg.t3code) enable;
      name = "t3code-ios";
      repository = "whexy/t3code";
      user = "_github-runner";
      id = 433;
      secret = "github-runner-t3code";
      label = "t3-testflight";
      # Only promoted code can reach self-hosted-nightly. The reusable desktop
      # workflow exposes its own job ID (build) under the caller workflow ref.
      workflowRefs = "whexy/t3code/.github/workflows/self-hosted-build.yml@refs/heads/self-hosted-nightly";
      jobs = "ios-testflight|nix-darwin|build";
      packages = with pkgs; [
        cachix
        cargo
        rustc
        ccache
        cocoapods
        gh
        jq
        zstd
      ];
    }
    {
      inherit (cfg.simpleStudio) enable;
      name = "simple-studio-ios";
      repository = "whexy/simple-pipe";
      user = "_github-runner-studio";
      id = 434;
      secret = "github-runner-simple-studio";
      label = "simple-studio-ios";
      # A push of a release tag, or a rehearsal from master.
      workflowRefs = "whexy/simple-pipe/.github/workflows/ios-release.yml@refs/@(tags/ios-v*|heads/master)";
      jobs = "ios-release";
      packages = with pkgs; [
        bun
        gh
        jq
        llm-agents.asc
      ];
    }
  ];

  # The runner runs this before any step of every job it takes, and fails the
  # job when it fails.
  admit =
    runner:
    pkgs.writeShellScript "${runner.name}-runner-admit.sh" ''
      shopt -s extglob
      if [[ "$GITHUB_REPOSITORY" == ${runner.repository} \
        && ("$GITHUB_EVENT_NAME" == push || "$GITHUB_EVENT_NAME" == workflow_dispatch) \
        && "$GITHUB_WORKFLOW_REF" == ${runner.workflowRefs} \
        && "$GITHUB_JOB" == @(${runner.jobs}) ]]; then
        exit 0
      fi
      echo "This runner takes only" ${lib.escapeShellArg "${runner.jobs} from ${runner.workflowRefs}"} "on push or dispatch;" \
        "refused $GITHUB_JOB from $GITHUB_WORKFLOW_REF on $GITHUB_EVENT_NAME." >&2
      exit 1
    '';

  configure =
    runner:
    let
      inherit (runner) name user id;
      token = config.age.secrets.${runner.secret}.path;
      # The service's HOME. Xcode resolves the account's home from the directory,
      # the Security framework and Node from $HOME, so both must name this.
      stateDir = "/var/lib/github-runners/${name}";
      # Not under /var: Xcode drops /private from the paths it hands build phases
      # while Node keeps it, and expo-widgets' generated imports then miss.
      workDir = "/opt/github-runners/${name}";
      description = "GitHub Actions runner for ${runner.repository}";
    in
    {
      # A one-hour registration token, read only while the runner has no
      # registration; afterwards it keeps its own credentials in its state dir.
      # A new token here restarts the service.
      age.secrets.${runner.secret} = {
        file = ../../../secrets/${runner.secret}.age;
        owner = user;
        group = user;
        mode = "0400";
      };

      # The work folder has to exist before launchd restarts the runner.
      system.activationScripts.launchd.text = lib.mkBefore ''
        install -d -o ${user} -g ${user} -m 0750 ${workDir}
      '';

      system.activationScripts.postActivation.text = ''
        # nix-darwin creates a full account, and macOS counts every full account
        # in staff, which may list and read the primary user's home.
        if ! /bin/ls -led ${home} | grep -q "user:${user} deny"; then
          /bin/chmod +a "user:${user} deny list,search,readattr,readextattr,readsecurity" ${home}
        fi
        # Without them `security` silently keeps no keychain search list or
        # default keychain, so Xcode never sees the job's signing identities.
        install -d -o ${user} -g ${user} -m 0755 ${stateDir}/Library ${stateDir}/Library/Preferences
        install -d -o ${user} -g ${user} -m 0700 ${stateDir}/Library/Keychains
      '';

      users = {
        users.${user} = {
          uid = id;
          gid = id;
          home = stateDir;
          shell = "/bin/bash";
          inherit description;
        };
        groups.${user} = {
          gid = id;
          inherit description;
        };
        knownUsers = [ user ];
        knownGroups = [ user ];
      };

      services.github-runners.${name} = {
        enable = true;
        inherit user workDir;
        group = user;
        url = "https://github.com/${runner.repository}";
        tokenFile = token;
        replace = true;
        extraLabels = [ runner.label ];
        extraPackages = runner.packages;
        extraEnvironment = {
          ACTIONS_RUNNER_HOOK_JOB_STARTED = "${admit runner}";
          # CocoaPods fails on a non-UTF-8 locale, which a launchd daemon has.
          LANG = "en_US.UTF-8";
        };
        serviceOverrides = {
          # Wenxuan and the simulators share this Mac; builds yield to them.
          Nice = 10;
          # launchd can start the runner before agenix writes the token, and the
          # module only restarts it on a crash.
          KeepAlive.PathState.${token} = true;
          # A daemon has no security session of its own, and without one the
          # keychain search list finds no identity.
          SessionCreate = true;
        };
      };

      # Xcode, codesign, security and PlistBuddy live outside the Nix store.
      launchd.daemons."github-runner-${name}".path = [
        "/usr/bin"
        "/bin"
        "/usr/sbin"
        "/sbin"
      ];
    };
  configs = map configure runners;
  # `config`'s top-level names must not depend on which runners are enabled.
  merge = path: lib.mkMerge (map (lib.getAttrFromPath path) configs);
in
{
  config = lib.mkIf (runners != [ ]) {
    age.secrets = merge [
      "age"
      "secrets"
    ];
    users = merge [ "users" ];
    services.github-runners = merge [
      "services"
      "github-runners"
    ];
    launchd.daemons = merge [
      "launchd"
      "daemons"
    ];
    system.activationScripts = lib.mkMerge [
      (merge [
        "system"
        "activationScripts"
      ])
      {
        postActivation.text = ''
          # A daemon's codesign finds chain certificates in the System keychain,
          # not in the job's own keychain, and fails with errSecInternalComponent
          # when the intermediate is missing there.
          system_certs="$(/usr/bin/security find-certificate -a -Z /Library/Keychains/System.keychain)"
          ${lib.concatStrings (
            lib.mapAttrsToList (sha1: cert: ''
              if ! grep -q ${sha1} <<<"$system_certs"; then
                /usr/bin/security add-certificates -k /Library/Keychains/System.keychain ${cert}
              fi
            '') intermediates
          )}
        '';
      }
    ];
  };
}
