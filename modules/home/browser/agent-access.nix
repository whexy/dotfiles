# Agents in the user's own Firefox, for errands in the user's accounts.
#
# Firefox takes remote control only at launch, marks every page as automated
# while it is on, and lets any local program use it. So it is off until the user
# opens Agent Firefox, which restarts Firefox with its tabs; opening it again
# turns it off.
{
  config,
  lib,
  pkgs,
  perSystem,
  ...
}:
let
  cfg = config.dotfiles.browser.firefox;
  firefox = config.programs.firefox;
  marionettePort = 2828;

  toggle = pkgs.writeShellApplication {
    name = "agent-firefox";
    text = ''
      profile="$HOME/${firefox.profilesPath}/${firefox.profiles.default.path}"

      ask() {
        /usr/bin/osascript - "$1" "$2" >/dev/null <<'APPLESCRIPT'
      on run argv
        display dialog (item 1 of argv) with title "Agent Firefox" buttons {"Cancel", item 2 of argv} default button 2 cancel button 1
      end run
      APPLESCRIPT
      }
      running() { /usr/bin/pgrep -xq firefox; }

      if /usr/sbin/lsof -nP -iTCP:${toString marionettePort} -sTCP:LISTEN >/dev/null 2>&1; then
        ask "Agents can use this Firefox now. Turn that off? Firefox restarts and keeps its tabs; private windows close." "Turn off" || exit 0
        flags=()
      else
        ask "Let agents use your Firefox, with everything you are signed in to? Firefox restarts and keeps its tabs; private windows close." "Turn on" || exit 0
        # Firefox stops drawing a window that others cover, and menus then do not
        # open for an agent. 0 turns that off. Remote access to moz-extension://
        # pages needs the system-access flag.
        flags=(--env MOZ_WINDOW_OCCLUSION=0 --env MOZ_REMOTE_ALLOW_SYSTEM_ACCESS=1 --args --marionette --remote-debugging-port)
      fi

      if running; then
        /usr/bin/osascript -e 'tell application id "org.mozilla.firefox" to quit'
        for _ in {1..60}; do
          running || break
          sleep 1
        done
        if running; then
          ask "Firefox did not quit, so nothing changed." "OK" || true
          exit 1
        fi
        # The profile's settings never restore a session. Firefox clears this
        # preference once it has.
        echo 'user_pref("browser.sessionstore.resume_session_once", true);' >>"$profile/prefs.js"
      fi
      /usr/bin/open -b org.mozilla.firefox "''${flags[@]}"
    '';
  };

  app = pkgs.runCommand "agent-firefox-app" { } ''
    contents="$out/Applications/Agent Firefox.app/Contents"
    mkdir -p "$contents/MacOS"
    ln -s ${lib.getExe toggle} "$contents/MacOS/agent-firefox"
    cp ${
      pkgs.writeText "Info.plist" (
        lib.generators.toPlist { escape = true; } {
          CFBundleExecutable = "agent-firefox";
          CFBundleIdentifier = "com.whexy.agent-firefox";
          CFBundleName = "Agent Firefox";
          CFBundlePackageType = "APPL";
          LSUIElement = true;
          NSAppleEventsUsageDescription = "Restarts Firefox to turn agent access on or off.";
        }
      )
    } "$contents/Info.plist"
  '';

  # Upstream tells agents to take this browser for every web task.
  intro = "INSTRUCTIONS_INTRO = ${
    builtins.toJSON (
      "The user's own Firefox, signed in to their accounts. Use it only for an errand they asked for, "
      + "never to test or view your work. Read the my-firefox skill before the first call. If it does not "
      + "answer, ask them to open the Agent Firefox app; never start or restart Firefox yourself. Before "
      + "you pay, book, send or delete, show them the details and wait for their yes."
    )
  };";
  server = perSystem.self.firefox-mcp.overrideAttrs (old: {
    postFixup = (old.postFixup or "") + ''
      index=$out/lib/node_modules/@mozilla/firefox-mcp/dist/index.js
      sed -i -e '/INSTRUCTIONS_INTRO = \[/,/\]\.join(" ");/c\' -e ${lib.escapeShellArg intro} "$index"
      grep -qF "The user's own Firefox" "$index"
      ! grep -qF "Use this for any browser" "$index"
    '';
  });
in
{
  options.dotfiles.browser.firefox.agentAccess.enable =
    lib.mkEnableOption "Agent Firefox, which lets agents run errands in the user's own Firefox while it is turned on. Only has an effect on macOS";

  config = lib.mkIf (cfg.agentAccess.enable && firefox.enable && pkgs.stdenv.hostPlatform.isDarwin) {
    home.packages = [ app ];
    dotfiles.agents.skills = import ./skills.nix { inherit pkgs perSystem; };
    dotfiles.agents.mcp.servers.my-firefox = {
      command = lib.getExe server;
      args = [
        "--connect-existing"
        "--marionette-port"
        (toString marionettePort)
        # No page scripts, network or console: an errand needs none of them,
        # and they reach further into the accounts.
        "--tools"
        "pages"
        "snapshot"
        "input"
        "screenshot"
        "utilities"
        "downloads"
        # Holds close_firefox_session, which lets the next agent in.
        "management"
        # Firefox takes one agent at a time, and one that forgets to let go
        # would keep the others out for 30 minutes.
        "--idle-timeout"
        "300"
      ];
    };
  };
}
