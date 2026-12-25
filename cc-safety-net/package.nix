# SPDX-License-Identifier: GPL-3.0-or-later
# SPDX-FileCopyrightText: 2026 KIM Hyunjae

{
  bun,
  fetchFromGitHub,
  lib,
  nix-update-script,
  nodejs-slim,
  stdenvNoCC,
  versionCheckHook,
  writableTmpDirAsHomeHook,
}:
let
  version = "2.11.1";

  src = fetchFromGitHub {
    owner = "kenryu42";
    repo = "cc-safety-net";
    tag = "v${version}";
    hash = "sha256-SeOVVYAxKSpbBuRulrd+zcSC+ZlaNnBCcRcwaCTSayU=";
  };

  nodeModules = stdenvNoCC.mkDerivation {
    pname = "cc-safety-net-node_modules";
    inherit version src;

    nativeBuildInputs = [
      bun
      writableTmpDirAsHomeHook
    ];

    dontConfigure = true;
    # A fixed-output derivation must not reference store paths from the source.
    dontFixup = true;

    impureEnvVars = lib.fetchers.proxyImpureEnvVars ++ [
      "GIT_PROXY_COMMAND"
      "SOCKS_SERVER"
    ];

    buildPhase = ''
      runHook preBuild

      export BUN_INSTALL_CACHE_DIR=$(mktemp -d)
      # Fetch every platform's packages so the output hash is identical on all
      # supported systems.
      bun install \
        --frozen-lockfile \
        --ignore-scripts \
        --no-progress \
        --os="*" \
        --cpu="*" \
        --libc="*"

      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall

      mkdir -p $out
      find . -type d -name node_modules -exec cp -R --parents {} $out \;

      runHook postInstall
    '';

    outputHash = "sha256-8Kl2QMYJDmBAzIsRjYtt3/jkZABs9Z6yXvUMvFYbjOQ=";
    outputHashAlgo = "sha256";
    outputHashMode = "recursive";
  };
in
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "cc-safety-net";
  inherit version src;

  node_modules = nodeModules;

  nativeBuildInputs = [
    bun
    nodejs-slim
  ];

  buildInputs = [ nodejs-slim ];

  postPatch = ''
    # The build script fetches the bun named in packageManager from npm when the
    # running bun differs. Build with the bun from nixpkgs instead.
    substituteInPlace scripts/project-bun.ts \
      --replace-fail 'Bun.version === pkg.packageManager.slice(4)' 'true'
  '';

  configurePhase = ''
    runHook preConfigure

    cp -R ${nodeModules}/. .
    chmod -R u+w node_modules
    patchShebangs node_modules

    runHook postConfigure
  '';

  buildPhase = ''
    runHook preBuild

    bun run build

    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall

    package="$out/lib/node_modules/cc-safety-net"
    mkdir -p "$package" "$out/bin"
    cp -R dist package.json "$package/"
    find "$package/dist" -type d -empty -delete
    chmod +x "$package/dist/bin/cc-safety-net.js"
    ln -s ../lib/node_modules/cc-safety-net/dist/bin/cc-safety-net.js "$out/bin/cc-safety-net"
    ln -s cc-safety-net "$out/bin/ccsn"

    runHook postInstall
  '';

  doInstallCheck = true;
  nativeInstallCheckInputs = [ versionCheckHook ];

  passthru.updateScript = nix-update-script {
    extraArgs = [
      "--flake"
      "--subpackage"
      "node_modules"
    ];
  };

  meta = {
    description = "Coding agent hook that blocks destructive commands and secret file access";
    homepage = "https://github.com/kenryu42/cc-safety-net";
    changelog = "https://github.com/kenryu42/cc-safety-net/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.mit;
    mainProgram = "cc-safety-net";
    inherit (bun.meta) platforms;
  };
})
