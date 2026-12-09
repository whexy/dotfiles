# iPhone automation

`dotfiles.agenticTooling.iphoneUse` gives every agent
[iPhone Use](https://github.com/zhongerxin/iPhone-use)'s tools for the phones
in [`phones.nix`](phones.nix). chicago, mudd, deimos and sheridan enable it.

Each phone runs WebDriverAgent on its own: it is launched as an installed app,
so it keeps serving with no computer attached, on the phone's Tailscale
address.

> [!WARNING]
> WebDriverAgent has no authentication. Whoever the tailnet ACL lets reach the
> phone on port 8100 controls it while it is unlocked. Its screen stream on
> port 9100 listens on every network the phone joins.

## How agents reach a phone

Agents talk to `iphone-use-select` (`packages/iphone-wda`), an MCP proxy in
front of iPhone Use:

- A session starts with no phone; the agent asks the user which one to use.
- The proxy forwards two loopback ports to that phone, the runner (8100) and
  its screen stream (9100), because iPhone Use talks only to loopback.
- iPhone Use's xcodebuild setup tools are hidden.
- WebDriverAgent keeps one session, so two agents on one phone end each
  other's.

The live preview that `pua_ready` and `pua_screen` show reads the screen
stream with curl ([`mjpeg-relay.patch`](../../../../packages/iphone-use/mjpeg-relay.patch)),
over the tailnet. Before the user enters a password or uses Face ID, the agent
pauses it. The pause is per host, so a panel open on another host keeps
streaming the phone's screen.

## Launch the runner

After the phone restarts, unlock it and run, on a Mac paired with it over
Wi-Fi:

```sh
iphone-wda launch iphone-17-pro
```

## Add a phone

1. On the phone, turn on Developer Mode and Settings → Developer → Enable UI
   Automation, install Tailscale, and pair it with a Mac in Xcode. Let the
   agent hosts reach it on TCP 8100 in the tailnet ACL.
2. Add it to [`phones.nix`](phones.nix) (`iphone-wda devices` on the Mac shows
   its device name) and switch.
3. In a terminal on that Mac, not over SSH (SSH sessions cannot sign), run:

   ```sh
   iphone-wda build --register <phone>
   iphone-wda install <phone>
   iphone-wda launch <phone>
   ```
