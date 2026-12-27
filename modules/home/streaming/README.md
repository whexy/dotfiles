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
  `~/.local/share/obs-live-studio`, where OBS reads them. The openings drawn by
  `live-layout.html` and the places of the screen and camera in the scenes must
  match, so change both. The portrait camera reaches 2px past its opening, as
  its crop is not exactly 9:16.
- To keep scene edits made in OBS, quit it and write the collection back,
  without the settings `obs.nix` fills in per machine:

  ```sh
  jq -S 'del(.sources[].settings | .local_file, .device, .display_uuid)' \
    ~/"Library/Application Support/obs-studio/basic/scenes/Live_Studio.json" \
    > modules/home/streaming/obs/scene-collection.json
  ```

  `obs.nix` fills them in by source name, so rename a source there too. Read
  the diff before committing: source URLs and other device IDs are copied as
  they are.

## On a new Mac

- Enable `dotfiles.streaming.obs` in the home, with the camera's ID and the
  display's UUID. Both are in the saved collection once picked in OBS.
- Allow OBS screen recording, camera and microphone access in System Settings.
- Enter the Bilibili stream key in OBS, under Settings → Stream. OBS keeps it
  in `service.json`; it must not enter this repository, which is public.
