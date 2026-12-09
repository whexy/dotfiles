# tab

NixOS in a browser tab: this host runs on [unkernel](https://unkernel.dev), a
Linux kernel compiled to WebAssembly that runs unmodified aarch64 programs.
unkernel brings the kernel and mounts the root, then runs the host's own
systemd as PID 1 (`dotfiles.platform.unkernel`).

## Run

```sh
nix run .#nixosConfigurations.tab.config.system.build.unkernel
```

This serves the page at http://127.0.0.1:8377/. To boot the host in this
terminal instead, add `-- console`; Ctrl-] quits.

Building the image builds the host's closure, so the machine needs an
aarch64-linux builder (`dotfiles.compat.binfmt`). CI only evaluates this host.

- The root is an overlay over the read-only image, and changes stay in
  memory: a reload starts a fresh machine, and a Tailscale login lasts until
  then.
- The page boots several CPUs only where it is cross-origin isolated, which
  needs `localhost` or HTTPS; elsewhere it boots one. CPU and memory are under
  Settings and take a restart.
- The **+** menu opens a shell or one of the host's apps (`apps` in
  `configuration.nix`). From a shell, `wayland-run <program>` opens a Wayland
  program as a tab.

## Network

A browser opens no sockets, so the page's guest reaches the internet through
a [Wisp](https://github.com/MercuryWorkshop/wisp-protocol) proxy that the
launcher runs at `/wisp/`, or through the one `?wisp=wss://...` names.
`console` uses the launcher's own sockets.

Whoever can open the page can open TCP and UDP connections from the machine
that serves it, to any address but loopback and private ones, so the launcher
listens on loopback by default. The proxy answers only a page whose `Origin`
is the listen address or `localhost`. Behind another name, such as Tailscale
Serve, pass that origin after the address:

```sh
nix run .#nixosConfigurations.tab.config.system.build.unkernel -- serve 127.0.0.1:8377 https://<name>
```

Wisp resolves names at the proxy, so the guest sees placeholder addresses in
198.18.0.0/15.

## Code

- `modules/hosts/platform/unkernel`: the platform, its options and services.
- `packages/unkernel/host`: the image builder, the page and the launcher. Its
  `AGENTS.md` holds the page's design rules.
- `packages/unkernel`: the kernel and SDK from npm. `packages/wisp-server`:
  the proxy, from PyPI.
