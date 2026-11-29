# Troubleshooting a new Mac

## The bootstrap

| Symptom                                                                         | Cause and fix                                                                                                                                      |
| ------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------- |
| `error: Determinate detected, aborting activation`                              | Determinate Nix is installed. Uninstall it and install upstream Nix (step 5).                                                                      |
| `Failed to fetch git repository 'https://codeberg.org/wvhulle/bootvine'`        | No real `git`: `xcode-select` asks for the developer tools. Install Homebrew first (step 4), which installs them.                                  |
| `experimental Nix feature 'flakes' is disabled`                                 | The NixOS installer leaves flakes off. Pass `--extra-experimental-features "nix-command flakes"`.                                                  |
| Build sits at 0% CPU on `copying path`, or `Timeout was reached` on many caches | Slow IPv6 (step 6). Restart Wi-Fi, or turn IPv6 off for the bootstrap. Turning HTTP/2 off makes it worse: Nix then opens a connection per request. |
| `no substituter that can build it` … `try '--fallback'`                         | A download failed. Run the build again; it continues where it stopped.                                                                             |
| `Using the homebrew module requires homebrew installed, aborting activation`    | Install Homebrew (step 4), then activate again.                                                                                                    |
| Activation refuses to overwrite a file in `/etc`                                | Rename that file to `<file>.before-nix-darwin` and activate again.                                                                                 |
| Karabiner remaps nothing; log says `virtual_hid_keyboard is not ready`          | Approve its driver extension and Input Monitoring (step 10).                                                                                       |

## An updater that never switches

| Symptom                                                              | Cause                                                                                                          |
| -------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------- |
| Job absent from `launchctl print system/org.nixos.dotfiles-upgraded` | The switch in step 9 never ran.                                                                                |
| `start dotfiles-upgraded-service` or exit 127 in the log             | The entrypoint is missing: the host was built without `autoUpgrade.enable`, or the launcher's mode is not 755. |
| Candidate SHAs in the log but never `switched`                       | CI gate: the commit is `pending` or failed upstream, or it reached the ignore set after `--max-attempts`.      |
| Switch fails at Home Manager activation                              | Full Disk Access is missing or granted to another identity than the app.                                       |
| Worked once, then went quiet                                         | It converged on a master where this host's auto-upgrade is off (step 3).                                       |
| `consecutiveFailures` rising with a non-null `lastError`             | A real failure, worth alerting on.                                                                             |
