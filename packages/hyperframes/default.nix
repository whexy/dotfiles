{
  pkgs,
  flake,
  inputs,
}:

# HyperFrames: a CLI that renders HTML/CSS/GSAP compositions to video,
# frame-exact, through a headless Chrome.
let
  inherit (pkgs) lib;
  inherit (pkgs.stdenv.hostPlatform) isLinux;
  version = "0.10.85";

  # devDependencies only serve upstream's monorepo; its `workspace:*` ones
  # cannot be resolved from the registry, and dist/ already bundles them.
  lockfileFilter = "del(.devDependencies)";
  npm = flake.lib.npmTarball {
    inherit pkgs lockfileFilter;
    lockfile = ./package-lock.json;
  };

  # The init templates load this GSAP from a CDN, which makes every render
  # fetch it. Compositions copy this file instead and render offline.
  # update.py keeps it at the version the templates name.
  gsap = pkgs.fetchurl {
    url = "https://registry.npmjs.org/gsap/-/gsap-3.15.0.tgz";
    hash = "sha256-0uM60gLUgR6QhIg/f/mieWesQJXK71HKTJ0gaXolOxw=";
  };

  # The npm tarball bundles only three internal skills; the published agent
  # skills live in the repository.
  skills = pkgs.fetchFromGitHub {
    owner = "heygen-com";
    repo = "hyperframes";
    tag = "v${version}";
    sparseCheckout = [ "skills" ];
    hash = "sha256-mBECGVqP2pt4cLmBRBmVEDlaEhjgSrnnGgPC9Q5YQOc=";
  };

  # community/ nests skills that upstream installs on demand and handover/
  # nests stubs that send retired skill names to hyperframes; upstream leaves
  # both out of its plugin bundles, and broll needs none of them.
  agentSkills =
    pkgs.runCommand "hyperframes-skills-${version}"
      {
        # Only Node's shebangs are patched, as the npm build's fixup does.
        strictDeps = true;
        buildInputs = [ pkgs.nodejs ];
      }
      ''
        mkdir -p $out/share/skills
        for skill in ${skills}/skills/*/; do
          case "$(basename "$skill")" in
            community | handover) ;;
            *) cp -R "$skill" $out/share/skills/ ;;
          esac
        done
        chmod -R u+w $out/share/skills
        patchShebangs --host $out/share/skills
      '';

  # A caller's own settings still win. The switches stop HyperFrames from
  # installing skills into every agent's global directories, phoning home,
  # and npm-installing optional packages into ~/.cache at run time.
  #
  # The Chrome HyperFrames downloads cannot find its libraries on NixOS, so
  # Linux renders with T3 Code's patched copy; Darwin keeps HyperFrames' own
  # download, which runs as is. That copy draws on the GPU through ANGLE on
  # the system EGL, which it dlopens: without libglvnd's dispatcher, which
  # finds the driver's vendor library, it draws with SwiftShader on the CPU.
  # /usr/lib/wsl/lib holds the WSL NVIDIA driver; without it `render --gpu`
  # silently falls back to libx264.
  wrapperArgs = [
    "--set-default"
    "HYPERFRAMES_SKIP_SKILLS"
    "1"
    "--set-default"
    "HYPERFRAMES_NO_TELEMETRY"
    "1"
    "--set-default"
    "HYPERFRAMES_NO_UPDATE_CHECK"
    "1"
    "--set-default"
    "HYPERFRAMES_NO_AUTO_INSTALL"
    "1"
    "--set-default"
    "HYPERFRAMES_FFMPEG_PATH"
    (lib.getExe' pkgs.ffmpeg "ffmpeg")
    "--set-default"
    "HYPERFRAMES_FFPROBE_PATH"
    (lib.getExe' pkgs.ffmpeg "ffprobe")
  ]
  ++ lib.optionals isLinux [
    "--set-default"
    "HYPERFRAMES_BROWSER_PATH"
    # T3's preview browser, read from the fork source rather than through
    # t3code-fork, which has no server on aarch64-linux.
    "${
      import ../t3code-fork/browser.nix {
        inherit pkgs;
        source = inputs.t3code-fork;
      }
    }/chrome-headless-shell"
    "--prefix"
    "LD_LIBRARY_PATH"
    ":"
    "${lib.getLib pkgs.libglvnd}/lib:/usr/lib/wsl/lib"
  ];
in
pkgs.buildNpmPackage (finalAttrs: {
  pname = "hyperframes";
  inherit version;

  src = pkgs.fetchurl {
    url = "https://registry.npmjs.org/hyperframes/-/hyperframes-${finalAttrs.version}.tgz";
    hash = "sha256-EjBydu5kipcNxareXiOOSaVXsKm9uMrssQ3XrwoB4dY=";
  };

  npmDepsHash = "sha256-bU2lk/sp5O4Pwv5Jt9OX8R8iKUwjic/WDAo8Mu4rs+U=";

  # `init` copies its templates out of the store with their read-only modes,
  # then fails to rewrite them; the copies get their owner write bit back.
  # The module's file name changes with every release.
  postPatch = npm.postPatch + ''

    copy='copyFileSync(src, beside, constants.COPYFILE_EXCL)'
    substituteInPlace "$(grep -lF "$copy" dist/*.js)" --replace-fail "$copy" \
      "($copy, require('node:fs').chmodSync(beside, require('node:fs').statSync(beside).mode | 0o200))"
  '';

  inherit (npm) dontNpmBuild;

  # sharp's prebuilt addon stays unpatched: it reaches its bundled libvips
  # through $ORIGIN and takes libstdc++ from Node, which already loaded it.
  # Growing libvips-cpp's RUNPATH with patchelf moves its .plt and crashes it.
  makeWrapperArgs = wrapperArgs;

  postInstall = ''
    tar -xzf ${gsap} -O package/dist/gsap.min.js > gsap.min.js
    install -Dm444 gsap.min.js $out/share/hyperframes/vendor/gsap.min.js
    mkdir -p $out/share
    cp -R ${agentSkills}/share/skills $out/share/skills
  '';

  passthru = {
    gsap = "${finalAttrs.finalPackage}/share/hyperframes/vendor/gsap.min.js";
    gsapTarball = gsap;
    inherit agentSkills;
    skillsSrc = skills;
    updater = flake.lib.updater {
      kind = "script";
      settings = { inherit lockfileFilter; };
      subpackages = [ "skillsSrc" ];
    };
  };

  meta = {
    description = "Render HTML/CSS/GSAP video compositions frame-exact";
    homepage = "https://github.com/heygen-com/hyperframes";
    changelog = "https://github.com/heygen-com/hyperframes/releases/tag/v${finalAttrs.version}";
    license = [
      lib.licenses.asl20
      # The vendored GSAP build.
      {
        fullName = "GSAP Standard No Charge License";
        url = "https://gsap.com/standard-license";
        free = false;
      }
    ];
    mainProgram = "hyperframes";
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
      "aarch64-darwin"
    ];
  };
})
