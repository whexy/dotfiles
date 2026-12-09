# The change to wxstack's celld skill where Nix installs celld, as a
# `dotfiles.agents.skills` value; the home module and packages/agent-skills both
# take it from here.
_: {
  override = {
    celld = {
      patches = [ ./celld-skill.patch ];
      reason = ''
        The skill asks the user for a bucket and credentials and has agents
        download the CLI; here Nix installs celld, and clusters-work's
        recipes reach the user's fleets with keys from the cluster.
      '';
    };
  };
}
