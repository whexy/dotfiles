# BiliLiveTool: starts a Bilibili live stream and shows its RTMP and SRT keys
# for OBS, with the room's chat.
{ pkgs, ... }:
let
  inherit (pkgs) lib;

  rev = "4c3166e9dbfc1e4c4ec3176dd7a86dde87885791";
  src = pkgs.fetchFromGitHub {
    owner = "ChaceQC";
    repo = "bilibili_live_stream_code";
    inherit rev;
    hash = "sha256-G7BWLU66Fz5jKosQkV/xzeVLVEOzMNlYNei7RMRgtQk=";
  };

  frontend = pkgs.buildNpmPackage {
    pname = "bili-live-tool-frontend";
    version = "2.3.17";
    inherit src;
    sourceRoot = "${src.name}/frontend";
    npmDepsHash = "sha256-bsEcf5OVXiTOOgnS/l5zwmoRQSmywztj7gsrhhzhNuA=";
    npmFlags = [ "--ignore-scripts" ];
    # The page waits for this stylesheet before it runs its script, so the window
    # stays blank whenever Google Fonts does not answer. macOS has PingFang SC,
    # the next font in the page's list.
    postPatch = ''
      sed -i '/fonts\.googleapis\.com\|fonts\.gstatic\.com/d' index.html
      ! grep -E 'fonts\.(googleapis|gstatic)\.com' index.html
    '';
    installPhase = ''
      runHook preInstall
      cp -r dist $out
      runHook postInstall
    '';
  };

  python = pkgs.python3.withPackages (ps: [
    ps.aiohttp
    ps.brotli
    ps.certifi
    ps.protobuf
    ps.pyqt6
    ps.pyqt6-webengine
    ps.qtpy
    ps.requests
    # nixpkgs marks it broken on Darwin and gives it PySide6; the tool drives
    # it through PyQt. The removed dependency, which nixpkgs lacks, serves only
    # its Cocoa backend.
    ((ps.pywebview.override { pyside6 = ps.pyqt6-webengine; }).overridePythonAttrs (old: {
      pythonRemoveDeps = [ "pyobjc-framework-UniformTypeIdentifiers" ];
      meta = old.meta // {
        broken = false;
      };
    }))
  ]);
in
pkgs.stdenvNoCC.mkDerivation {
  pname = "bili-live-tool";
  version = "2.3.17-unstable-2026-11-30";
  inherit src;

  nativeBuildInputs = [
    pkgs.makeShellWrapper
    pkgs.qt6.wrapQtAppsHook
  ];
  buildInputs = [ pkgs.qt6.qtbase ];
  dontWrapQtApps = true;

  # Outside Linux it keeps its config and logs beside its code, which is the
  # read-only store here, and it looks for its files in the current directory.
  postPatch = ''
    substituteInPlace main.py backend/config.py \
      --replace-fail "sys.platform.startswith('linux')" "True"
    substituteInPlace main.py \
      --replace-fail "os.getcwd()" "os.path.dirname(os.path.abspath(__file__))"
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p $out/share/bili-live-tool/frontend
    cp -r main.py backend VERSION bilibili.ico $out/share/bili-live-tool
    ln -s ${frontend} $out/share/bili-live-tool/frontend/dist
    runHook postInstall
  '';

  # It saves the Bilibili login cookie in plain text, hence the umask.
  postFixup = ''
    makeShellWrapper ${python.interpreter} $out/bin/bili-live-tool \
      "''${qtWrapperArgs[@]}" \
      --set QT_API pyqt6 \
      --run "umask 077" \
      --add-flags $out/share/bili-live-tool/main.py
  '';

  passthru = {
    inherit frontend;
    # Moved by hand: the tool holds the Bilibili login, so read upstream's
    # changes before pinning them.
    updater = null;
  };

  meta = {
    description = "Starts a Bilibili live stream and shows its stream keys for OBS";
    homepage = "https://github.com/ChaceQC/bilibili_live_stream_code";
    changelog = "https://github.com/ChaceQC/bilibili_live_stream_code/commits/master";
    license = lib.licenses.asl20;
    mainProgram = "bili-live-tool";
    platforms = lib.platforms.darwin;
  };
}
