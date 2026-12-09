# The video-editing pipeline's skill, as a `dotfiles.agents.skills` value;
# the home module and packages/agent-skills both take it from here.
_: {
  local.video-edit.source = ./skills/video-edit;
}
