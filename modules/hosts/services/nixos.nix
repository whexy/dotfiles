{ config, lib, ... }:
let
  cfg = config.dotfiles.services;
in
{
  config = lib.mkIf cfg.openssh.enable {
    services.openssh = {
      enable = true;
      settings = lib.mkMerge [
        # Drop a session whose client stopped answering, such as a suspended
        # laptop, after about 90 s rather than whenever TCP gives up. Its
        # forwarded agent socket goes with it, so the agent router falls back
        # to a live agent and requests relayed to it end.
        {
          ClientAliveInterval = 30;
          ClientAliveCountMax = 3;
        }
        # Ed25519 and ECDSA signatures, and RSA under 3072 bits, are easy to
        # forge from 2027-04-03.
        {
          PubkeyAcceptedAlgorithms = "ssh-mldsa44-ed25519,rsa-sha2-512,rsa-sha2-256";
          RequiredRSASize = 3072;
        }
        (lib.mkIf cfg.openssh.hardened {
          PermitRootLogin = "no";
          PasswordAuthentication = false;
          KbdInteractiveAuthentication = false;
          X11Forwarding = false;
        })
      ];
    };
  };
}
