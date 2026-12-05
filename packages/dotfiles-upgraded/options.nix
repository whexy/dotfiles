# The daemon's options, declared alike by the system group
# (dotfiles.system.autoUpgrade) and the home (dotfiles.autoUpgrade). A plain
# function: each caller supplies the options that differ, the configuration
# it switches to and where the daemon keeps its state.
{
  lib,
  # "host" or "home", what the daemon switches.
  subject,
  configuration,
  stateDir,
  # How the announcement relay is reached, completing a sentence.
  relayRoute ? "is on the tailnet",
}:
{
  enable = lib.mkEnableOption "the dotfiles-upgraded daemon, which switches this ${subject} to each commit CI announces, signed, on the relay (flake.lib.rollout). The relay ${relayRoute}; while it cannot be reached, the ${subject} stays where it is";

  inherit configuration stateDir;

  maxAttempts = lib.mkOption {
    type = lib.types.int;
    default = 3;
    description = ''
      Switch attempts, with exponential backoff, before the daemon gives
      up on a commit and waits for a newer one. A transient fault and a
      genuinely broken commit are indistinguishable by exit code, so
      retrying lets transients heal without blocking later commits.
    '';
  };

  reportFailures = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = ''
      Post each commit the daemon gives up switching to, with the end of
      the rebuild output, to the fleet's failure webhook
      (flake.lib.upgradeFailureWebhook), which opens a GitHub issue for
      the commit or adds this ${subject} to the open one.
    '';
  };

  maxJobs = lib.mkOption {
    type = lib.types.ints.positive;
    default = 2;
    description = ''
      Derivations the daemon's rebuild may build concurrently
      (Nix's max-jobs). Unattended builds land at arbitrary times, so
      they are throttled below the machine's capacity to leave room for
      whatever else the ${subject} is doing; a manual switch is unaffected
      and still uses the system-wide default.
    '';
  };

  cores = lib.mkOption {
    type = lib.types.ints.positive;
    default = 2;
    description = ''
      Cores offered to each individual derivation the daemon builds
      (Nix's cores, i.e. $NIX_BUILD_CORES). Peak load is roughly
      maxJobs * cores, since a parallel build takes both.
    '';
  };
}
