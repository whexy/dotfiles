# The agenix identities of github:whexy/clusters-work, whose dev shell passes
# them to agenix from these paths (its docs/secrets.md#editing). These copies
# are the keys' only escrow: that repository's dev-key-only secrets are lost
# with them.
{ config, lib, ... }:
{
  config = lib.mkIf config.dotfiles.tooling.clustersWorkKey.enable {
    age.secrets = {
      clusters-work-devkey.file = ../../../secrets/clusters-work-devkey.age;
      clusters-work-devkey-pq.file = ../../../secrets/clusters-work-devkey-pq.age;
    };
  };
}
