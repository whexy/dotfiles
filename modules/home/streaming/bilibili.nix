# bili-live-tool: gets the Bilibili stream key OBS needs. It keeps the login in
# ~/.config/BiliLiveTool, in plain text, and its logs in
# ~/.local/share/BiliLiveTool.
{
  config,
  lib,
  perSystem,
  ...
}:
{
  config = lib.mkIf config.dotfiles.streaming.bilibili.enable {
    home.packages = [ perSystem.self.bili-live-tool ];
  };
}
