# Agents

Claude Code, Codex, OpenCode and the Antigravity CLI (`agy`), configured
alike, with the same rules, skills and MCP servers.

## Harnesses

Each agent's module declares one entry in `dotfiles.agents.harnesses`: its
package, instructions file, skill root, and the model picker agent-settings
runs for it. [`harnesses.nix`](harnesses.nix) renders every entry the same
way. Every agent reads [`global-rules.md`](global-rules.md), with its own
`rules.extraText` after it.

Agents never read each other's config. What they share comes from options:

| Option                                   | Gives                                                                                            |
| ---------------------------------------- | ------------------------------------------------------------------------------------------------ |
| `dotfiles.llmGateways`                   | the model gateway, CLIProxyAPI, and the route to it ([`llm-gateways`](../llm-gateways))          |
| `dotfiles.cloudflareAccess.serviceToken` | the Access headers for the gateway's public origin ([`cloudflare-access`](../cloudflare-access)) |
| `dotfiles.agents.launcher`               | the git config and shell lines every launcher runs first                                         |
| `dotfiles.agents.mcp.servers`            | MCP servers; each agent takes them in its own shape from `dotfiles.agents.mcp.rendered`          |
| `dotfiles.agents.skills`                 | the skills every agent sees (below)                                                              |

A home reaches the gateway at its tailnet origin when it is on the tailnet,
through the [tailnet relay](../tailnet-relay) when it runs one, and at the
public origin behind Cloudflare Access otherwise. Two agents differ:

- OpenCode takes the public origin on relay homes too.
- `agy` sends no Access headers, so it is installed only where the tailnet
  origin or the relay is reachable.

The programs agents drive (REA, video, iPhone Use, transcribe, …) live in
[`agentic-tooling`](../agentic-tooling). Each adds its own skills and MCP
servers to the options above; nothing here names one.

## Skills

A skill is a directory holding a `SKILL.md`. Every agent sees the same skills,
linked into `~/.agents/skills`, `~/.claude/skills` and each harness's own
skill root. [`skill-tree`](skill-tree) builds them from
`dotfiles.agents.skills`:

- `packages`: packages that ship skills at `share/skills/<name>/SKILL.md`.
- `local.<name>`: a skill written in this repo. Each directory in
  [`skills/`](skills) is one.
- `override.<name>`: patches, replaces or ignores a skill a listed package
  ships, always with a `reason`.
- `docs.<name>`: a tree a skill reads by path, at
  `~/.local/share/agents/docs/<name>`. It is not a skill.

Each feature declares its skills in a `skills.nix` beside its module and adds
them in the same gate as the CLI it installs. A `skills.nix` takes no module
arguments, so `packages/agent-skills` can build every skill in the repo in one
tree without evaluating a home:

```sh
nix build .#agent-skills
```

The nightly update builds it whenever an updated package ships skills, so an
upstream bump that breaks a patch holds back only that package.

To add, change, hide or remove a skill, follow the repo's
[`add-agent-skill`](../../../.agents/skills/add-agent-skill/SKILL.md) skill.

### Where each skill comes from

| Skill                                            | Source                     | Taken                                                       |
| ------------------------------------------------ | -------------------------- | ----------------------------------------------------------- |
| `modules/home/agents/skills/*`                   | local                      | ours                                                        |
| every skill wxstack publishes                    | `wxstack`                  | ours, published in whexy/wxstack                            |
| `sol-loop`                                       | `tstack`                   | picked from t3dotgg/tstack                                  |
| `scientific-figure-making`                       | `figures4papers`           | as published in ChenLiu-1996/figures4papers                 |
| `ketchup`, `bro`                                 | `pstack`                   | picked from cursor/plugins' pstack                          |
| `extract-taste`, `refine-taste`, `create-canvas` | `ibelick-skills`           | picked from ibelick/skills                                  |
| `statechart`, `*-formal-verification-skill`      | `formal-verification`      | picked from pstack, with TLC for statechart                 |
| `transcribe`, `wechat`                           | `transcribe`, `wechat-cli` | as shipped                                                  |
| `video-edit`                                     | local, video editing       | ours; it drives Resolve and the video-edit CLI              |
| `broll`                                          | local, video making        | ours; it drives several tools                               |
| `draw`                                           | local, tldraw feature      | ours; only where the whiteboard is reachable                |
| `reverse-engineer-anything`, `iphone-use`        | `rea-agents`, `iphone-use` | as shipped                                                  |
| `iphone-use-setup`                               | `iphone-use`               | replaced by `agentic-tooling/iphone/iphone-use-setup`       |
| `cf-cli`                                         | `cf`                       | patched by `tooling/cloudflare/cf-cli-skill.patch`          |
| `celld`                                          | `wxstack`                  | patched by `tooling/celld/celld-skill.patch`                |
| `modern-web-guidance`                            | `modern-web-guidance`      | patched to run the offline CLI; `chrome-extensions` ignored |
| `asc`, `spark`                                   | local, with a reason       | the tools generate theirs at runtime                        |
| HyperFrames' skills, ManimGX's skill             | `hyperframes`, `manimgx`   | ignored; `broll` reads them by path as `docs`               |

Our packages of third-party tools copy every skill upstream publishes into
`share/skills`; one agents should not see is ignored with a reason.

### Skill repositories

A repository published for `npx skills` is a package, `packages/<name>`,
that calls `flake.lib.skillRepo` ([`lib/skill-repo.nix`](../../../lib/skill-repo.nix)).
It builds what `npx skills add` would install from the pinned commit, so
nothing is vendored. [`skills.nix`](skills.nix) lists the repositories every
agent gets.

Skills anyone could use live in [whexy/wxstack](https://github.com/whexy/wxstack)
(`packages/wxstack`). Skills that name our hosts, credentials or
infrastructure stay in [`skills/`](skills).
