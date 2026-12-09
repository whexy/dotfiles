# Video editing and making

Three features under `dotfiles.agenticTooling.video`:

| Feature   | Gives agents                                                     | Enabled on                                     |
| --------- | ---------------------------------------------------------------- | ---------------------------------------------- |
| `editing` | DaVinci Resolve Studio's MCP server and the `video-edit` skill   | chicago and wsl, the hosts with Resolve Studio |
| `making`  | HyperFrames, ManimGX, the `video-edit` CLI and the `broll` skill | the `dev` cap, wherever the machine has a GPU  |
| `studio`  | SimpleStudio's MCP server, which generates footage for `broll`   | homes that set it                              |

Editing requires making, which renders its B-roll.

## The GPU

Video making runs on the GPU that `dotfiles.hardware.gpu` labels (`vendor` is
`amd`, `apple`, `nvidia` or null). Platforms that pass a GPU through set it
(every Mac, WSL, Incus containers with `nvidia.enable`); other hosts set it
beside their hardware, and standalone homes set the home option of the same
name.

`video-edit` finalizes with NVENC, VAAPI or VideoToolbox. A GPU without a
hardware encoder (`videoEncoder = false`, the A100s of mars and deimos)
encodes finals with libx265 on the CPU, which `video-edit check` accepts only
on such a machine.

Without the driver nothing fails, it only gets slower: Chrome falls back to
SwiftShader, ManimGX to its bundled lavapipe, and HyperFrames to libx264. To
see what a machine uses:

- `hyperframes render --gpu` reports `hardware gpu` or `software gpu`, and its
  clip's encoder tag names the encoder.
- ManimGX's `_engine.adapter_info()` names the adapter it draws on.

An Incus container sees the host's driver only after
`incus config set <instance> nvidia.driver.capabilities=all`.

## SimpleStudio

`studio` registers `https://studio-mcp.clusters.work/mcp` with every agent.
Cloudflare Access is its OAuth provider, and Studio refuses service tokens,
so each agent signs the owner in once per machine:

```sh
claude mcp login studio
codex mcp login studio
opencode mcp auth studio
```

Over SSH, pass `--no-browser` to Claude Code or Codex and paste the redirect
URL back. T3 Code's sessions use the same token stores.
