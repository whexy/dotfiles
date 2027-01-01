# AI coding agents: Claude Code, Codex, OpenCode, and the Antigravity CLI,
# with the rules, skills, and MCP servers every one of them shares.
{
  config,
  lib,
  pkgs,
  perSystem,
  ...
}:
{
  imports = [
    ./launcher/default.nix
    ./mcp.nix
    ./harnesses.nix
    ./skill-tree/default.nix
    ./claude-code/default.nix
    ./codex/default.nix
    ./opencode/default.nix
    ./antigravity/default.nix
  ];

  options.dotfiles.agents.enable = lib.mkEnableOption "agents";

  config = lib.mkIf config.dotfiles.agents.enable {
    dotfiles.agents.skills = import ./skills.nix { inherit pkgs perSystem; };
    age.secrets = config.dotfiles.llmGateways.secrets;
    dotfiles.cloudflareAccess.serviceToken.enable = true;
    # global-rules.md tells every agent to run it.
    home.packages = [ perSystem.self.ai-quota ];
  };
}
