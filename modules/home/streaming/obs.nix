# OBS on macOS: the recording and Bilibili streaming profile, and the Live
# Studio scenes. OBS rewrites its own config files, so they are writable
# copies rather than store links. README.md says which edits last.
{
  config,
  flake,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.dotfiles.streaming.obs;
  inherit (config.home) homeDirectory;
  assets = "${config.xdg.dataHome}/obs-live-studio";
  json = name: value: pkgs.writeText name (builtins.toJSON value);
  # OBS reads and writes booleans in its INI files as true and false.
  ini =
    name: sections:
    json name (
      lib.mapAttrs (
        _: lib.mapAttrs (_: v: if builtins.isBool v then lib.boolToString v else toString v)
      ) sections
    );

  profile = "dotfiles";
  profileSettings = ini "obs-profile.json" {
    General.Name = profile;
    Output.Mode = "Advanced";
    AdvOut = {
      # Streaming.
      Encoder = "com.apple.videotoolbox.videoencoder.ave.avc";
      AudioEncoder = "CoreAudio_AAC";
      TrackIndex = 1;
      Track1Bitrate = 160;
      ApplyServiceSettings = true;
      RescaleFilter = 0;
      # Recording.
      RecType = "Standard";
      RecFilePath = "${homeDirectory}/Movies";
      RecFormat2 = "hybrid_mov";
      RecEncoder = "com.apple.videotoolbox.videoencoder.ave.hevc";
      RecAudioEncoder = "CoreAudio_AAC";
      RecTracks = 1;
      RecRescaleFilter = 0;
    };
    Video = {
      BaseCX = 3840;
      BaseCY = 2160;
      OutputCX = 3840;
      OutputCY = 2160;
      FPSType = 0;
      FPSCommon = 30;
      ColorFormat = "NV12";
      ColorSpace = 709;
      ColorRange = "Partial";
    };
    Audio = {
      SampleRate = 48000;
      ChannelSetup = "Stereo";
    };
  };
  streamEncoder = json "obs-stream-encoder.json" {
    rate_control = "CBR";
    bitrate = 6000;
    keyint_sec = 2;
  };
  recordEncoder = json "obs-record-encoder.json" {
    rate_control = "CRF";
    quality = 60;
    limit_bitrate = false;
  };
  service = json "obs-service.json" {
    type = "rtmp_common";
    settings = {
      service = "Bilibili Live - RTMP | 哔哩哔哩直播 - RTMP";
      protocol = "RTMP";
      server = "rtmp://bdy.live-push.bilivideo.com/live-bvc/";
      bwtest = false;
    };
  };

  # Where the scenes show the screen and the camera, on the 3840x2160 canvas.
  # Live Layout has the screen as large as the topic line below it allows and
  # the camera in the column that leaves; the other two scenes have one of them.
  gap = 48;
  # The largest box of the display's shape within a width and a height.
  fitDisplay =
    maxWidth: maxHeight:
    if cfg.display.width * maxHeight >= maxWidth * cfg.display.height then
      {
        width = maxWidth;
        height = maxWidth * cfg.display.height / cfg.display.width;
      }
    else
      {
        width = maxHeight * cfg.display.width / cfg.display.height;
        height = maxHeight;
      };
  centered =
    size:
    size
    // {
      x = (3840 - size.width) / 2;
      y = 72;
    };
  screenBox = fitDisplay 3264 1836 // {
    x = gap;
    y = gap;
  };
  cameraBox = rec {
    x = screenBox.x + screenBox.width + gap;
    y = screenBox.y + screenBox.height - height;
    width = 3840 - gap - x;
    height = lib.min 1200 (width * 16 / 9);
  };
  soloScreenBox = centered (fitDisplay 3328 1872);
  soloCameraBox = centered {
    width = 3328;
    height = 1872;
  };

  # Scale to cover a box; live-layout.html hides what reaches past it.
  cover =
    {
      crop ? 0,
      ...
    }@box:
    {
      bounds_type = 3;
      bounds = {
        x = box.width;
        y = box.height;
      };
      bounds_rel = {
        x = box.width / 1080.0;
        y = box.height / 1080.0;
      };
      crop_left = crop;
      crop_right = crop;
    }
    // at box.x box.y;
  # OBS reads the relative position when there is one.
  at = x: y: {
    pos = { inherit x y; };
    pos_rel = {
      x = (x - 1920) / 1080.0;
      y = (y - 1080) / 1080.0;
    };
  };
  # The sides are cropped, or a wide picture would reach over the screen.
  cameraCrop = (cfg.camera.width - cfg.camera.height * cameraBox.width / cameraBox.height) / 2;
  itemSettings = {
    "Live Layout" = {
      "macOS Screen Capture" = cover screenBox;
      "Video Capture Device" = cover (cameraBox // { crop = cameraCrop; });
      "Topic" = at screenBox.x 1978;
    };
    "Live Camera" = {
      "Video Capture Device" = cover soloCameraBox;
      "Topic" = at soloCameraBox.x 1978;
    };
    "Live Screen" = {
      "macOS Screen Capture" = cover soloScreenBox;
      "Topic" = at soloScreenBox.x 1978;
    };
  };
  boxCss =
    prefix: box:
    lib.concatMapStrings (key: "--${prefix}${key}: ${toString box.${key}}px; ") [
      "x"
      "y"
      "width"
      "height"
    ];
  soloCss =
    box: ":root { ${boxCss "" box}--right: ${toString (box.x + box.width)}px; --camera: none; }";

  # What depends on the machine, by source name.
  machineSettings = {
    "Intro Page".local_file = "${assets}/stream-intro.html";
    "Layout" = {
      local_file = "${assets}/live-layout.html";
      css = ":root { ${boxCss "" screenBox}${boxCss "camera-" cameraBox}--right: ${toString (3840 - gap)}px; }";
    };
    "Layout Camera" = {
      local_file = "${assets}/live-layout.html";
      css = soloCss soloCameraBox;
    };
    "Layout Screen" = {
      local_file = "${assets}/live-layout.html";
      css = soloCss soloScreenBox;
    };
    "Topic".local_file = "${assets}/topic.html";
    "Video Capture Device" = {
      device = cfg.camera.id;
      device_name = cfg.camera.name;
      preset = "AVCaptureSessionPreset${toString cfg.camera.width}x${toString cfg.camera.height}";
    };
    "macOS Screen Capture".display_uuid = cfg.display.uuid;
  };
  scenes = lib.importJSON ./obs/scene-collection.json;
  collection = json "obs-scene-collection.json" (
    scenes
    // {
      sources = map (
        source:
        source
        // {
          settings =
            source.settings
            // (machineSettings.${source.name} or { })
            // lib.optionalAttrs (itemSettings ? ${source.name}) {
              items = map (item: item // (itemSettings.${source.name}.${item.name} or { })) source.settings.items;
            };
        }
      ) scenes.sources;
    }
  );
  selection = ini "obs-selection.json" {
    # Without it OBS opens its setup wizard, which would replace the profile.
    General.FirstRun = true;
    Basic = {
      Profile = profile;
      ProfileDir = profile;
      SceneCollection = scenes.name;
      SceneCollectionFile = "Live_Studio.json";
    };
  };

  mergeIni = "${pkgs.python3.interpreter} -I ${flake.lib.mergeIni}";
in
{
  config = lib.mkIf cfg.enable {
    # OBS writes its settings when it quits, and quitting it could end a
    # recording, so a running OBS is left alone. The pages are installed here
    # too, or a source refreshed while recording would load a new page into the
    # old scenes.
    home.activation.obsConfig = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      if /usr/bin/pgrep -qx OBS; then
        warnEcho "OBS is running; the next activation with OBS closed applies its settings"
      else
        obsDir=${lib.escapeShellArg "${homeDirectory}/Library/Application Support/obs-studio"}
        obsProfile="$obsDir/basic/profiles/${profile}"
        obsScenes="$obsDir/basic/scenes/Live_Studio.json"
        obsApplied=${lib.escapeShellArg "${config.xdg.stateHome}/obs-live-studio/scene-collection.json"}

        run mkdir -p "$obsProfile" "$obsDir/basic/scenes" "$(dirname "$obsApplied")" ${lib.escapeShellArg assets}
        run install -m 0644 ${./obs/stream-intro.html} ${lib.escapeShellArg "${assets}/stream-intro.html"}
        run install -m 0644 ${./obs/live-layout.html} ${lib.escapeShellArg "${assets}/live-layout.html"}
        run install -m 0644 ${./obs/topic.html} ${lib.escapeShellArg "${assets}/topic.html"}
        run ${mergeIni} "$obsProfile/basic.ini" ${profileSettings}
        run install -m 0644 ${streamEncoder} "$obsProfile/streamEncoder.json"
        run install -m 0644 ${recordEncoder} "$obsProfile/recordEncoder.json"
        # Holds the stream key once one is entered, so it is never replaced;
        # OBS restores a missing one from its .bak.
        if [[ ! -e "$obsProfile/service.json" && ! -e "$obsProfile/service.json.bak" ]]; then
          run install -m 0600 ${service} "$obsProfile/service.json"
        fi

        # OBS saves scene edits, the last scene used and re-picked devices to
        # the collection, so only a changed declaration replaces it.
        if [[ ! -e "$obsScenes" ]] || ! cmp -s ${collection} "$obsApplied"; then
          run ${mergeIni} "$obsDir/user.ini" ${selection}
          # After an interrupted switch the declared collection is already in
          # place, and the backup holds the one before it.
          if [[ -e "$obsScenes" ]] && ! cmp -s ${collection} "$obsScenes"; then
            run cp -p "$obsScenes" "$obsScenes.before-switch"
          fi
          run install -m 0644 ${collection} "$obsScenes"
          run install -m 0644 ${collection} "$obsApplied"
        fi
      fi
    '';
  };
}
