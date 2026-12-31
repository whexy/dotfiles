# Streaming

The system `dotfiles.streaming` group installs OBS.
`dotfiles.streaming.obs.enable` also sets up its profile, for 4K30 recording
and Bilibili streaming, and the Live Studio scenes. The encoders exist only on
Apple silicon Macs.

## Which edits last

| Part                                         | Edited in OBS                                 |
| -------------------------------------------- | --------------------------------------------- |
| Video, audio, output and encoder settings    | Reset by the next switch; change `obs.nix`    |
| Scenes and sources, with the topic           | Kept until the declared collection changes    |
| Streaming service, server and stream key     | Kept; written only when `service.json` is new |
| Anything else, such as docks and window size | Never touched                                 |

A switch changes nothing while OBS is running. When the declared collection
changes, the one it replaces stays beside it as
`Live_Studio.json.before-switch`, and OBS opens with the "dotfiles" profile and
Live Studio selected.

## Setting the topic

The line under the picture is the Topic source, shared by every scene. In its
properties, change the text in Custom CSS; leave it empty to show no topic:

```css
:root {
  --topic: "Your topic";
}
```

## Changing the scenes

- The pages are in `obs/`; a switch copies them to
  `~/.local/share/obs-live-studio`, where OBS reads them.
- `obs.nix` works out the places of the screen, camera and topic from the shape
  of the Mac's display, and gives `live-layout.html` the matching openings.
  Moving them in OBS lasts only until the declared collection changes; change
  the boxes in `obs.nix` instead.
- To keep other scene edits made in OBS, quit it and write the collection
  back, without the settings `obs.nix` fills in per machine:

  ```sh
  jq -S 'del(.sources[].settings
      | .local_file, .device, .device_name, .preset, .display_uuid)
    | del(.sources[] | select(.name | startswith("Layout")).settings.css)' \
    ~/"Library/Application Support/obs-studio/basic/scenes/Live_Studio.json" \
    > modules/home/streaming/obs/scene-collection.json
  ```

  `obs.nix` fills them in by source name, so rename a source there too. Read
  the diff before committing: source URLs and other device IDs are copied as
  they are.

## On a new Mac

- Enable `dotfiles.streaming.obs` in the home and describe its `camera` and
  `display`. Once both are picked in OBS, the saved collection has the camera's
  ID and name as `device` and `device_name`, and the display's UUID as
  `display_uuid`. The camera's size must be one OBS lists as a preset for it.
- Allow OBS screen recording, camera and microphone access in System Settings.
- Go live at <https://live.whexy.men> and enter the stream key it gives you in
  OBS, under Settings → Stream. OBS keeps it in `service.json`; it must not enter
  this repository, which is public.
