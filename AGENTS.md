Dotfiles is my personal system definition and configs managed by Nix: NixOS,
nix-darwin and Home Manager, built on
[blueprint](https://github.com/numtide/blueprint).

## Layout

- `/hosts` - blueprint host definitions
- `/modules/hosts` - semantic system setting groups shared by NixOS and Darwin
- `/modules/caps` - system capability preset modules
- `/modules/home` - semantic Home Manager software groups
- `/modules/home/caps` - Home Manager capability preset modules
- `/overlays` - nixpkgs overlays
- `/packages` - software this repo writes or pins from upstream, and the
  skill repositories agents take skills from
- `/lib` - `flake.lib`: host helpers, updater, tunnels, rollout

## Writing modules

System features are grouped semantically, like settings categories; a group
holds both platforms' behaviour for that topic (passwordless sudo, 1Password
and macOS biometric sudo all belong to `security`):

- `modules/hosts/<group>/default.nix` declares `dotfiles.<group>.*`, every
  option with a default.
- `nixos.nix` and `darwin.nix` beside it hold each platform's config, gated
  by those options. The aggregators pick them up recursively; there are no
  `modules/nixos` or `modules/darwin` directories.

Home features represent software, grouped when related (`terminal`, `editor`,
`vcs`, `wm`, `keyboard`). A group's `default.nix` declares its
`dotfiles.<group>.*` options and imports its config files, gated with
`lib.mkIf`. `homeModules.all` aggregates them.

Caps (`base`, `dev`, `agent`, `headless-mac`, `gui`, home-only `sysadmin`) are preset
modules, not options or features:

- `modules/caps/<cap>.nix` and `modules/home/caps/<cap>.nix` only assign
  feature options, with `lib.mkDefault`; implementation stays in the feature.
- A host or home overrides a preset with a plain assignment. Use
  `lib.mkForce` only against a value a feature assigns at normal priority.

Hosts and homes:

- Host files call `flake.lib.nixosHost` or `flake.lib.darwinHost` with
  `system`, `hostName`, `caps` and optional `modules`. Each host sets its own
  `system.stateVersion`, each home its `home.stateVersion`.
- Host-specific hardware lives beside the host as `hardware.nix`; reusable
  platform behaviour is a `dotfiles.platform.*` option.
- Never set `nixpkgs.config` in system modules: blueprint injects
  `nixpkgs.pkgs`, and the module system then asserts `nixpkgs.config == { }`.
- Home modules read system options from `osConfig.dotfiles.*`; do not mirror
  them into HM options. When a standalone home needs the same switch, the HM
  option defaults to the system one wherever `osConfig` exists, and only
  standalone homes set it.
- A feature brings its own agent integration: it adds its skills (a
  `skills.nix` beside the module) and MCP servers to `dotfiles.agents.*` in
  its own gate. `modules/home/agents` never names a feature.

## Packages

- A package that fetches an upstream release declares its updater in
  `passthru.updater` with `flake.lib.updater`, and sets `meta.changelog`. A
  package that stays frozen sets `passthru.updater = null;` with a comment
  saying why.
- Our own packages keep their skills in `packages/<pname>/skills/`, out of
  the build source, and install them to `$out/share/skills`.

## Tests

This is a configuration repository: do not add tests, checks, VM tests or
smoke tests for configuration, modules, CI or third-party packages. The only
check besides packages is `checks/pre-commit.nix` (formatters and linters).
Packages we wrote may keep their own tests, in their build or in
`passthru.tests`.

## Documentation

AGENTS.md holds rules for agents only. Documentation of a component lives with
it: a `README.md` in its folder, or a comment at the code it explains when it
is short. Leave out what the code already says.

Read the matching page before working on:

| Component                                              | Doc                                            |
| ------------------------------------------------------ | ---------------------------------------------- |
| Agent harnesses, gateway routes, shared MCP and skills | `modules/home/agents/README.md`                |
| Adding, changing or hiding a skill                     | the `add-agent-skill` skill                    |
| Video editing and making, GPU labels, SimpleStudio     | `modules/home/agentic-tooling/video/README.md` |
| T3 Code server: routes, pin, policy, push, desktop app | `modules/home/t3code/README.md`                |
| Rex routes and servers                                 | `modules/home/terminal/README.md`              |
| Public tunnels and `host-tunnels`                      | `modules/home/tunnels/README.md`               |
| OBS profile, scenes and stream pages                   | `modules/home/streaming/README.md`             |
| Tailnet relay                                          | `modules/home/tailnet-relay/README.md`         |
| agenix secrets, machine keys, rekeying                 | `secrets/README.md`                            |
| `cf` and the Cloudflare tokens                         | `modules/home/tooling/cloudflare/README.md`    |
| Package updaters and the nightly update                | `packages/update/README.md`                    |
| `check-machine` and the line at session start          | `packages/check-machine/README.md`             |
| Auto-upgrade, CI's `announce` step, rollout keys       | `packages/dotfiles-upgraded/README.md`         |
| CI lanes and failure repair                            | comments in `.woodpecker.yml` and `ci/`        |
| The tab host (unkernel)                                | `hosts/tab/README.md`                          |
| Dictation                                              | `packages/wetype-dictate/README.md`            |
| Neovim                                                 | `modules/home/editor/nvim/README.md`           |
| A new Mac host                                         | the `onboard-new-mac` skill                    |
| A new, lost or retired NixOS agent machine             | the `onboard-nixos-agent` skill                |

## Rules by area

- Skills: every deviation from a package's skill carries a reason
  (`override` requires one; a `local` skill standing in for one a tool would
  install sets one). Skills that name our hosts, credentials or
  infrastructure stay in `modules/home/agents/skills/`; others go to
  whexy/wxstack, and moving one deletes the local copy in the same change.
  No skill may be named `synced`.
- Secrets: pass `-i ~/.config/age/key.txt` to every `agenix` command, run
  from `secrets/`. Dropping a recipient does not revoke what that machine
  already decrypted; rotate the secret too.
- T3 Code: no policy lives in this repository; hosts follow the one the
  policy editor publishes.

## Commits

This repository keeps one branch, `master`, with linear history. Work
directly on master: create no other branch, git worktree or pull request,
and do not use the `ship-pr` skill here, because work left on a branch is
easily forgotten and never reaches master. CI runs no pull-request pipelines;
`.woodpecker.yml` says why.

Working on master does not license committing or pushing. Leave changes
uncommitted until the user asks for a commit, and push only when the user
asks for a push. When they do, rebase onto `origin/master` if the push is
rejected.

Elsewhere "ship" means the `ship-pr` skill; in this repository it means
commit and push to master.

## Verification

Flakes see only files git tracks, so `git add` new files first.

- `just check` runs the formatters and linters.
- `just verify` evaluates every host and standalone home, as CI does.
  It prints each one's derivation, so to see which hosts a change affects,
  diff its sorted output from before and after instead of evaluating the
  hosts one by one.
- `nix path-info --derivation .#<attr>` gives one configuration's derivation.
  Do not use `nix eval --raw .#<attr>.drvPath`: `nix eval` skips the
  evaluation cache, so it takes the full time again on an unchanged tree.
- `nix build .#<package>` for a package you changed; CI builds every package
  and its tests.

## Dev environment

`nix develop` (or `direnv allow`) provides the formatters and linters and
installs the pre-commit hooks. Formatters are defined in `treefmt.nix`. Every
Python file is formatted and linted with ruff from the root `ruff.toml`.
