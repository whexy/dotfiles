# Points Windows VS Code's vscode-neovim at this WSL distro's nvim, merging
# the settings into the user's own. Run it on the WSL host after a switch has
# installed nvim: `nix run .#vscode-windows-neovim`.
{ pkgs, ... }:
pkgs.writeShellApplication {
  name = "vscode-windows-neovim";
  runtimeInputs = [ pkgs.python3 ];
  text = ''
    if [[ -z "''${WSL_DISTRO_NAME:-}" ]]; then
      echo "error: WSL_DISTRO_NAME unset - run this inside WSL" >&2
      exit 1
    fi
    if ! command -v powershell.exe >/dev/null; then
      echo "error: powershell.exe not on PATH - enable WSL interop" >&2
      exit 1
    fi
    if ! command -v nvim >/dev/null; then
      echo "error: nvim not found - switch this host first" >&2
      exit 1
    fi
    appdata=$(powershell.exe -NoProfile -Command '[Environment]::GetFolderPath("ApplicationData")' | tr -d '\r')
    dir=$(/bin/wslpath -u "$appdata")/Code/User
    if [[ ! -d "$dir" ]]; then
      echo "error: $dir not found - start Windows VS Code once first" >&2
      exit 1
    fi
    exec python3 -I ${./merge_settings.py} "$dir/settings.json" "$WSL_DISTRO_NAME"
  '';
  meta.platforms = pkgs.lib.platforms.linux;
}
