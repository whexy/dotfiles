{ pkgs }:

# Plain-file Firefox configuration for Windows, generated from the same
# source of truth as the Home Manager module (modules/home/browser/
# firefox.nix). On the WSL host, `nix run .#firefox-windows-profile` installs
# it; `.#firefox-windows-profile.bundle` is the bundle alone.
#
# Bundle layout:
#   user.js                    -> %APPDATA%\Mozilla\Firefox\Profiles\*\user.js
#   chrome/userChrome.css      -> <profile>\chrome\userChrome.css
#   policies.json              -> <Firefox install>\distribution\policies.json
#   Install-FirefoxConfig.ps1  -> PowerShell installer (self-elevating)
let
  inherit (pkgs) lib;
  shared = import ../../modules/home/browser/firefox/shared.nix;

  userJs = pkgs.writeText "user.js" (
    ''
      // Managed by Nix (firefox-windows-profile). Regenerate with
      // `nix run .#firefox-windows-profile` on the WSL host; manual edits are
      // overwritten.
    ''
    + lib.concatStringsSep "\n" (
      lib.mapAttrsToList (
        name: value: "user_pref(${builtins.toJSON name}, ${builtins.toJSON value});"
      ) shared.settings
    )
  );

  # Home Manager writes search engines into the profile's search.json.mozlz4,
  # but that file carries a verification hash tied to the local profile path,
  # so it cannot be reused across machines. The SearchEngines enterprise
  # policy (Firefox 139+) is the portable equivalent on Windows.
  policiesJson = pkgs.writeText "policies.json" (
    builtins.toJSON {
      policies = shared.policies // {
        SearchEngines = {
          Add = lib.mapAttrsToList (
            name: engine:
            {
              Name = name;
              URLTemplate = engine.url;
            }
            // lib.optionalAttrs (engine ? suggestUrl) { SuggestURLTemplate = engine.suggestUrl; }
          ) shared.search.engines;
          Default = shared.search.default;
        };
      };
    }
  );

  bundle = pkgs.runCommand "firefox-windows-profile-bundle" { } ''
    mkdir -p $out/chrome
    cp ${userJs} $out/user.js
    cp ${shared.userChrome} $out/chrome/userChrome.css
    cp ${policiesJson} $out/policies.json
    cp ${./Install-FirefoxConfig.ps1} $out/Install-FirefoxConfig.ps1
    cp ${./README.md} $out/README.md
  '';
in
pkgs.writeShellApplication {
  name = "firefox-windows-profile";
  text = ''
    if [[ ! -d /mnt/c/Windows ]]; then
      echo "error: /mnt/c not found - run this inside WSL" >&2
      exit 1
    fi
    if ! command -v powershell.exe >/dev/null; then
      echo "error: powershell.exe not on PATH - enable WSL interop" >&2
      exit 1
    fi
    dest=/mnt/c/Windows/Temp/firefox-windows-profile
    rm -rf "$dest"
    mkdir -p "$dest"
    cp -r ${bundle}/. "$dest"
    chmod -R u+w "$dest"
    echo "Copied the bundle to $dest; running the PowerShell installer (UAC prompt follows)..."
    powershell.exe -ExecutionPolicy Bypass -File 'C:\Windows\Temp\firefox-windows-profile\Install-FirefoxConfig.ps1'
  '';
  passthru = { inherit bundle; };
  meta.platforms = lib.platforms.linux;
}
