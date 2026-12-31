{
  config,
  lib,
  pkgs,
  ...
}:
{
  config = lib.mkIf config.dotfiles.agents.enable {
    dotfiles.agents.harnesses.codex = {
      package = pkgs.llm-agents.codex;
      rules = {
        file = ".codex/AGENTS.md";
        # Codex takes its default shell from the passwd entry, zsh, and has no
        # setting for another; only the model can choose one per command.
        extraText = ''
          # Codex: Shell

          Pass `shell: "bash"` on every `exec_command` call. The default here is
          zsh, where unquoted expansions do not split into words and an
          unmatched glob aborts the command.
        '';
      };
      skillsRoot = ".agents/skills";
      settings = {
        entries = import ./models.nix {
          inherit lib;
          inherit (config.dotfiles) llmGateways;
        };
        managedLinks = [ "AGENTS.md" ];
        # A snapshot stores the whole environment, tokens included, in a readable
        # file, and restores the one a session started with over later changes.
        maintainedSettings.features = {
          shell_snapshot = false;
        }
        // lib.optionalAttrs (!config.dotfiles.desktop.apps.enable) {
          apps = false;
        };
        resetEnv = [
          "OPENAI_BASE_URL"
          "CODEX_API_KEY"
        ];
      };
    };
  };
}
