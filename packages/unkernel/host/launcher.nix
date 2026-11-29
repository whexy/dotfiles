# The launcher of an unkernel host: serves the page that boots its image in a
# browser tab, or boots the image in this terminal. It takes the packages of
# the machine that runs it, not of the host inside the image.
{
  pkgs,
  unkernel,
  waylandWeb,
  wisp-server,
  system,
  wxstack,
}:
let
  inherit (pkgs) lib;
  inherit (system.networking) hostName;
  user = system.dotfiles.host.username;

  image = import ./image.nix {
    inherit pkgs;
    inherit (system.system.build) toplevel;
  };

  ghosttyWeb = pkgs.fetchzip {
    url = "https://registry.npmjs.org/ghostty-web/-/ghostty-web-0.4.0.tgz";
    hash = "sha256-ylBlhpFJaChMnNaSc+R/yvTLiDnjTH9Sz/HBr8CNU3k=";
  };

  # The image's name carries its hash, so a browser never reads a cached
  # range of an older image.
  imageName = "${lib.substring 11 32 image.outPath}.erofs";

  # The machine the page starts. A resumed one keeps the snapshot's, so it
  # is also the machine the snapshot saves; psi=0 is the platform module's.
  machine = {
    cmdline = "console=hvc0 rdinit=/init psi=0 kw.user=${user}";
    cpus = 4;
    memoryMiB = 1536;
    shm = waylandWeb != null;
  };
  hooks = system.dotfiles.platform.unkernel.snapshot.freshUnits != [ ];

  # The booted machine, saved, which the page resumes in well under a
  # second instead of booting the image. Its memory compresses to about a
  # fifth, so Caddy serves it precompressed.
  snapshot =
    pkgs.runCommand "${hostName}-snapshot"
      {
        nativeBuildInputs = [
          pkgs.gzip
          pkgs.nodejs
          pkgs.zstd
        ];
      }
      ''
        mkdir $out
        node ${./snapshot.mjs} ${unkernel.web} ${image} $out/machine.kwsnap ${
          lib.escapeShellArg (
            builtins.toJSON (
              machine
              // {
                inherit user;
                prepare = if hooks then "/run/current-system/sw/bin/unkernel-prepare-snapshot" else null;
              }
            )
          )
        }
        zstd -q -19 -T$NIX_BUILD_CORES -k $out/machine.kwsnap
        gzip -9n -k $out/machine.kwsnap
      '';
  snapshotName = "${lib.substring 11 32 snapshot.outPath}.kwsnap";

  site =
    pkgs.runCommand "${hostName}-site"
      {
        nativeBuildInputs = [
          pkgs.gzip
          pkgs.jq
          pkgs.patch
          pkgs.tailwindcss_4
          pkgs.woff2
          pkgs.zstd
        ];
      }
      ''
        mkdir -p $out/{ghostty-web,fonts} styles/frost
        cp ${wxstack}/share/skills/frost/assets/{tokens,components}.css styles/frost/
        cp ${./site}/{index.html,main.js,wayland.js} $out/
        cp ${./site}/styles.css .
        chmod u+w styles.css
        cp ${./site}/{index.html,main.js} .
        tailwindcss -i styles.css -o $out/styles.css --minify

        firaCode=${pkgs.nerd-fonts.fira-code}/share/fonts/truetype/NerdFonts/FiraCode
        for font in "$firaCode"/FiraCodeNerdFont-{Regular,Bold}.ttf \
          ${pkgs.lato}/share/fonts/lato/Lato-{Regular,Bold}.ttf \
          ${pkgs.fira-sans}/share/fonts/truetype/FiraSans-Regular.ttf; do
          cp "$font" .
          woff2_compress "''${font##*/}"
        done
        cp ./*.woff2 $out/fonts/
        cp ${./site}/font-licenses.txt $out/fonts/LICENSE.txt

        cp ${ghosttyWeb}/dist/*.js $out/ghostty-web/
        chmod u+w $out/ghostty-web/ghostty-web.js
        patch --directory="$out/ghostty-web" -p1 --fuzz=0 < ${./ghostty-web.patch}
        ${lib.optionalString (waylandWeb != null) ''
          mkdir -p $out/wland
          cp ${waylandWeb}/dist/*.mjs ${waylandWeb}/dist/wland.wasm $out/wland/
        ''}
        cp -rs ${unkernel.web} $out/unkernel
        find $out/unkernel -type d -exec chmod u+w {} +
        ln -s ${image} $out/${imageName}
        for ext in "" .zst .gz; do
          ln -s ${snapshot}/machine.kwsnap$ext $out/${snapshotName}$ext
        done
        chmod u+w $out/index.html
        substituteInPlace $out/index.html --replace-fail @snapshot@ ${snapshotName}
        # The page fills the snapshot's memory as it arrives, and
        # Content-Length gives only the compressed size.
        jq --argjson size "$(stat -c %s ${snapshot}/machine.kwsnap)" \
          '.snapshot.size = $size' ${
            pkgs.writeText "config.json" (
              builtins.toJSON {
                image = imageName;
                snapshot = {
                  url = snapshotName;
                  resume = if hooks then "/run/current-system/sw/bin/unkernel-resume" else null;
                };
                wisp = "wisp/";
                inherit hostName machine user;
                inherit (system.dotfiles.platform.unkernel) apps;
                wayland = waylandWeb != null;
              }
            )
          } > $out/config.json

        # Caddy serves these precompressed; the page loads them all at start.
        # zstd skips a symlink it is given by name, as the SDK's files are.
        find -L $out -type f \( -name '*.html' -o -name '*.js' -o -name '*.mjs' \
          -o -name '*.css' -o -name '*.json' -o -name '*.wasm' \) -print0 |
          while IFS= read -r -d "" file; do
            zstd -q -19 -c < "$file" > "$file.zst"
            gzip -9n -c < "$file" > "$file.gz"
          done
      '';

  # Range requests read the image lazily, and the isolation headers give the
  # page the shared memory that several CPUs need.
  #
  # /wisp/ opens TCP and UDP connections from this machine for whoever reaches
  # it. A WebSocket is not bound by the same-origin policy, so any site open
  # in a browser on this machine could connect to it; the Origin check admits
  # only this page.
  caddyfile = pkgs.writeText "Caddyfile" ''
    {
    	admin off
    	auto_https off
    }
    http://:{$UNKERNEL_PORT} {
    	bind {$UNKERNEL_HOST}
    	header {
    		Cross-Origin-Opener-Policy same-origin
    		Cross-Origin-Embedder-Policy require-corp
    		Cross-Origin-Resource-Policy same-origin
    	}
    	@wisp {
    		path /wisp/
    		import {$UNKERNEL_ORIGINS}
    	}
    	handle @wisp {
    		reverse_proxy 127.0.0.1:{$UNKERNEL_WISP_PORT}
    	}
    	handle /wisp/* {
    		respond 403
    	}
      handle {
        root * ${site}
        header /config.json Cache-Control no-cache
        header /${imageName} Cache-Control "public, max-age=31536000, immutable"
        header /${snapshotName} Cache-Control "public, max-age=31536000, immutable"
        file_server {
          precompressed zstd gzip
        }
      }
    }
  '';
in
pkgs.writeShellApplication {
  name = hostName;
  runtimeInputs = [
    pkgs.caddy
    pkgs.python3
    pkgs.util-linux
    unkernel
    wisp-server
  ];
  text = ''
    case ''${1:-serve} in
    serve)
      listen=''${2:-127.0.0.1:8377}
      export UNKERNEL_HOST=''${listen%:*} UNKERNEL_PORT=''${listen##*:}
      # The origins the page is opened at: the listen address, and any others
      # named after it, such as an HTTPS name in front of this server.
      UNKERNEL_ORIGINS=$(mktemp)
      printf 'header Origin %s\n' "http://$listen" "http://localhost:$UNKERNEL_PORT" "''${@:3}" >"$UNKERNEL_ORIGINS"
      UNKERNEL_WISP_PORT=$(python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')
      export UNKERNEL_ORIGINS UNKERNEL_WISP_PORT

      # The proxy refuses loopback and private destinations.
      # It serves from a child process, so it gets a process group to stop.
      setsid wisp-server --host 127.0.0.1 --port "$UNKERNEL_WISP_PORT" --threads 1 \
        --dns-order ipv4first --log-level warning &
      wisp=$!
      caddy run --adapter caddyfile --config ${caddyfile} &
      trap 'kill -- -$wisp $! 2>/dev/null; rm -f "$UNKERNEL_ORIGINS"' EXIT

      echo "${hostName}: http://$listen/"
      wait -n
      ;;
    console)
      shift
      exec unkernel --distro ${image} --user ${user} --cpus 4 "$@"
      ;;
    *)
      echo "usage: ${hostName} [serve [ADDRESS:PORT [ORIGIN...]] | console [UNKERNEL OPTIONS]]" >&2
      exit 2
      ;;
    esac
  '';
  derivationArgs.passthru = { inherit image site snapshot; };
}
