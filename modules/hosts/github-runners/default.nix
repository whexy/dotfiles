{ lib, ... }:
{
  options.dotfiles.githubRunners = {
    t3code.enable = lib.mkEnableOption ''
      a Darwin runner for whexy/t3code's nightly server, desktop and TestFlight builds,
      labelled t3-testflight'';
    simpleStudio.enable = lib.mkEnableOption "a Darwin runner for whexy/simple-pipe's iOS releases, labelled simple-studio-ios";
  };
}
