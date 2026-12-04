# Services Darwin configuration: Apple's built-in OpenSSH server (Remote Login).
{ config, lib, ... }:
let
  cfg = config.dotfiles.services.openssh;
in
{
  config = lib.mkIf cfg.enable {
    services.openssh = {
      enable = true;
      # sshd keeps the first value it reads and loads drop-ins in name order,
      # so these hold only while Apple's 100-macos.conf leaves them unset.
      extraConfig = lib.mkMerge [
        # Drop a session whose client stopped answering, such as a suspended
        # laptop, after about 90 s rather than whenever TCP gives up. Its
        # forwarded agent socket goes with it, so the agent router falls back
        # to a live agent and requests relayed to it end.
        ''
          ClientAliveInterval 30
          ClientAliveCountMax 3
        ''
        # Ed25519 and ECDSA signatures, and RSA under 3072 bits, are easy to
        # forge from 2027-04-03. Apple's sshd 10.5p1 fails to start on an
        # algorithm name it does not know, and cannot read the owner's
        # mldsa44 key, so only RSA logs in.
        ''
          PubkeyAcceptedAlgorithms rsa-sha2-512,rsa-sha2-256
          RequiredRSASize 3072
        ''
        (lib.mkIf cfg.hardened ''
          PermitRootLogin no
          PasswordAuthentication no
          KbdInteractiveAuthentication no
          X11Forwarding no
        '')
      ];
    };
  };
}
