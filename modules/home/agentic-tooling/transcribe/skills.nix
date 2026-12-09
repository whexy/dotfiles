# transcribe's skill, as a `dotfiles.agents.skills` value; the home module
# and packages/agent-skills both take it from here.
{ perSystem, ... }:
{
  packages = [ perSystem.self.transcribe ];
}
