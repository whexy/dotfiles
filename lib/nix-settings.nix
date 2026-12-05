# Shared client settings; daemon trust determines whether cache overrides apply.
{
  extra-substituters = [
    # numtide advertises priority 30, ahead of cache.nixos.org, but answers
    # nixpkgs paths slower and misses some. Tying at 40 asks cache.nixos.org
    # first and still beats Cachix (41). Trust compares this URL
    # as a string, so flake.nix's nixConfig must spell it the same way.
    "https://cache.numtide.com?priority=40"
    # whexy/t3code's CI pushes the T3 server every host runs here.
    "https://whexy-t3code.cachix.org"
  ];
  extra-trusted-public-keys = [
    "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
    "whexy-t3code.cachix.org-1:/pDSZMaQ8YHPw/og8nsuwxiYCAAcRB8JYEcmNd2Czyg="
  ];
  experimental-features = [
    "nix-command"
    "flakes"
  ];
  accept-flake-config = true;
  warn-dirty = false;

  # Never serve an unlocked ref like `github:whexy/x` from the fetcher
  # cache: anything worth fetching unlocked is worth fetching fresh.
  # Locked flake inputs are content-addressed and unaffected.
  tarball-ttl = 0;

  # Nix loads the global registry for every indirect reference, even one the
  # user or system registry resolves, so under tarball-ttl = 0 a URL here
  # costs a download per call and a multi-second stall offline. A store copy
  # is never fetched; refresh it from
  # https://channels.nixos.org/flake-registry.json.
  flake-registry = "${./flake-registry.json}";
}
