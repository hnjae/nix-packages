# SPDX-License-Identifier: GPL-3.0-or-later
# SPDX-FileCopyrightText: 2026 KIM Hyunjae

{
  _7zz,
  fetchurl,
  lib,
  nerd-font-patcher,
  nix-update-script,
  python3,
  stdenvNoCC,
}:
let
  # Every icon set except Material Design Icons: with it Sarasa Fixed K 1.0.43
  # already had 64774 of the 65535 glyphs a TrueType font can hold, and J has
  # about 1300 more glyphs than K.
  patcherFlags = [
    "--adjust-line-height" # Rounds an odd line height up to an even one, to center the Powerline separators. It does not change the line spacing otherwise.
    "--careful"
    "--codicons"
    "--fontawesome"
    "--fontawesomeext"
    "--fontlogos"
    "--octicons"
    "--pomicons"
    "--powerline"
    "--powerlineextra"
    "--powersymbols"
    "--removeligatures"
    "--weather"
    "--no-progressbars"
    "--quiet"
  ];
in
stdenvNoCC.mkDerivation rec {
  pname = "ttf-sarasa-fixed-nerd-font";
  version = "1.0.44";

  src = fetchurl {
    url = "https://github.com/be5invis/Sarasa-Gothic/releases/download/v${version}/SarasaFixed-TTF-${version}.7z";
    hash = "sha256-AojnBn/KLY4wVoUHbiu6t7A+QcueCEhhVP2Mt++81is=";
  };

  nativeBuildInputs = [
    _7zz
    nerd-font-patcher
    (python3.withPackages (ps: [ ps.fonttools ]))
  ];

  unpackPhase = ''
    runHook preUnpack
    7zz x "$src" 'SarasaFixedJ-*.ttf' 'SarasaFixedK-*.ttf'
    runHook postUnpack
  '';

  dontConfigure = true;

  buildPhase = ''
    runHook preBuild

    export HOME="$TMPDIR"
    mkdir patched final

    for font in *.ttf; do
      printf '%s\0' "''${font%.ttf}"
    done > fonts

    # font-patcher peaks at about 1 GB of memory per font.
    jobs=$((NIX_BUILD_CORES < 8 ? NIX_BUILD_CORES : 8))

    xargs -0 -P "$jobs" -I{} \
      nerd-font-patcher ${lib.escapeShellArgs patcherFlags} --outputdir patched/{} {}.ttf \
      < fonts
    xargs -0 -P "$jobs" -I{} \
      python3 ${./finalize.py} {}.ttf patched/{} final ${nerd-font-patcher.version} \
      < fonts

    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -m444 -Dt "$out/share/fonts/truetype" final/*.ttf
    runHook postInstall
  '';

  passthru.updateScript = nix-update-script {
    extraArgs = [
      "--flake"
      "--use-github-releases"
    ];
  };

  meta = {
    description = "Nerd Fonts patched Sarasa Fixed J and K";
    homepage = "https://github.com/be5invis/Sarasa-Gothic";
    license = lib.licenses.ofl;
    platforms = lib.platforms.all;
  };
}
