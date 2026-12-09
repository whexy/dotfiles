# The agenix identity of github:whexy/clusters-work, whose dev shell passes it
# to agenix from this path (its docs/secrets.md#editing). This copy is the
# key's only escrow: that repository's dev-key-only secrets are lost with it.
# The file is the OpenSSH-format private key, since age rejects PKCS#8. It is
# that repository's key, so rotating it means rekeying there first.
{ config, lib, ... }:
{
  config = lib.mkIf config.dotfiles.tooling.clustersWorkKey.enable {
    age.secrets.clusters-work-devkey.file = ../../../secrets/clusters-work-devkey.age;
  };
}
