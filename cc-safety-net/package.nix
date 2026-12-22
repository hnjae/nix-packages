# SPDX-License-Identifier: GPL-3.0-or-later
# SPDX-FileCopyrightText: 2026 KIM Hyunjae

{
  fetchurl,
  lib,
  nix-update-script,
  nodejs-slim,
  stdenvNoCC,
  versionCheckHook,
}:
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "cc-safety-net";
  version = "2.10.3";

  # The release tarball is a self-contained bundle: it imports only Node.js
  # built-ins, so no node_modules tree is needed.
  src = fetchurl {
    url = "https://github.com/kenryu42/cc-safety-net/releases/download/v${finalAttrs.version}/cc-safety-net-${finalAttrs.version}.tgz";
    hash = "sha256-Ofu8bqPdWj+0ZIaqLTSkcsC0ZUrC2QCtftxh9K0ErNo=";
  };

  buildInputs = [ nodejs-slim ];

  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall
    package="$out/lib/node_modules/cc-safety-net"
    mkdir -p "$package" "$out/bin"
    cp -r dist package.json "$package/"
    chmod +x "$package/dist/bin/cc-safety-net.js"
    ln -s ../lib/node_modules/cc-safety-net/dist/bin/cc-safety-net.js "$out/bin/cc-safety-net"
    ln -s cc-safety-net "$out/bin/ccsn"
    runHook postInstall
  '';

  doInstallCheck = true;
  nativeInstallCheckInputs = [ versionCheckHook ];

  passthru.updateScript = nix-update-script {
    extraArgs = [ "--flake" ];
  };

  meta = {
    description = "Coding agent hook that blocks destructive commands and secret file access";
    homepage = "https://github.com/kenryu42/cc-safety-net";
    changelog = "https://github.com/kenryu42/cc-safety-net/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.mit;
    mainProgram = "cc-safety-net";
    inherit (nodejs-slim.meta) platforms;
  };
})
