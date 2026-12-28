# simslim, which strips Apple's simulators of background daemons. The
# test-ios-app skill tells agents when to run it.
{
  config,
  lib,
  perSystem,
  ...
}:
{
  config = lib.mkIf config.dotfiles.tooling.simslim.enable {
    home.packages = [ perSystem.self.simslim ];
  };
}
