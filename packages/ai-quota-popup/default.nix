{ pkgs }:
let
  inherit (pkgs) lib;
  shared = import ./shared.nix;
  python = pkgs.python3.withPackages (ps: [ ps.pyside6 ]);
  metadata = pkgs.writeText "ai-quota-popup-config.json" (
    builtins.toJSON {
      inherit (shared)
        apiUrl
        usageUrl
        poolsUrl
        updateInterval
        ;
      providers = map (p: {
        inherit (p) name title;
        accent = p.accent.hex;
      }) shared.providers;
    }
  );
in
pkgs.stdenvNoCC.mkDerivation {
  pname = "ai-quota-popup";
  version = "0.1.0";
  # The bar modules read the data files through passthru; only the app's
  # own files belong in its source.
  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./main.py
      ./view.qml
    ];
  };

  nativeBuildInputs = [
    pkgs.makeWrapper
    pkgs.qt6.wrapQtAppsHook
  ];
  buildInputs = [
    pkgs.qt6.qtdeclarative
  ]
  ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [ pkgs.qt6.qtwayland ];
  dontBuild = true;

  installPhase = ''
    runHook preInstall
    install -d "$out/bin" "$out/share/ai-quota-popup/logos"
    install -m 0644 main.py view.qml "$out/share/ai-quota-popup/"
    install -m 0644 ${metadata} "$out/share/ai-quota-popup/config.json"
    install -m 0644 ${./summary.jq} "$out/share/ai-quota-popup/summary.jq"
    ${lib.concatMapStringsSep "\n" (p: ''
      install -m 0644 ${p.logo} "$out/share/ai-quota-popup/logos/${p.name}.png"
    '') shared.providers}
    makeWrapper ${python}/bin/python3 "$out/bin/ai-quota-popup" \
      --add-flags "$out/share/ai-quota-popup/main.py" \
      --prefix PATH : ${
        lib.makeBinPath [
          pkgs.curl
          pkgs.jq
        ]
      }
    runHook postInstall
  '';

  # The bar modules render the same providers and quota summary as the app.
  passthru = {
    inherit (shared)
      accents
      apiUrl
      updateInterval
      providers
      logos
      ;
    summaryFilter = ./summary.jq;
  };

  meta = {
    description = "Unified quota detail popup for desktop bars";
    mainProgram = "ai-quota-popup";
    platforms = lib.platforms.linux ++ lib.platforms.darwin;
  };
}
