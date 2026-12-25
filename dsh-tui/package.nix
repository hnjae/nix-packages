# SPDX-License-Identifier: GPL-3.0-or-later
# SPDX-FileCopyrightText: 2026 KIM Hyunjae

{
  fetchurl,
  lib,
  makeWrapper,
  nix-update-script,
  nodejs_24,
  pnpm_11,
  stdenvNoCC,
  versionCheckHook,
}:
let
  runtimePath = lib.makeBinPath [
    nodejs_24
    pnpm_11
  ];
in
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "dsh-tui";
  version = "0.21.4";

  # Installs the global launcher. The launcher bootstraps its per-user profile
  # copy through `dsh plugin` on first run; `dsh` comes from the user's
  # installation on PATH and that bootstrap needs network access.
  src = fetchurl {
    url = "https://registry.npmjs.org/@deepseek-harness-tui/dsh-tui/-/dsh-tui-${finalAttrs.version}.tgz";
    hash = "sha256-AYeKO6ZXp30MgFIgqmWfa3a+zwDAvm7Yr6lwQY3RQMs=";
  };

  nativeBuildInputs = [ makeWrapper ];

  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall
    package="$out/lib/node_modules/@deepseek-harness-tui/dsh-tui"
    mkdir -p "$package" "$out/bin"
    cp -r . "$package/"
    makeWrapper ${nodejs_24}/bin/node "$out/bin/dsh-tui" \
      --add-flags "$package/bin/dsh-tui.js" \
      --prefix PATH : ${runtimePath}
    ln -s dsh-tui "$out/bin/dst"
    runHook postInstall
  '';

  doInstallCheck = true;
  nativeInstallCheckInputs = [ versionCheckHook ];

  passthru.updateScript = nix-update-script {
    extraArgs = [ "--flake" ];
  };

  meta = {
    description = "Interactive terminal interface for DeepSeek Harness";
    homepage = "https://github.com/ccch1mneyyy/dsh-TUI";
    changelog = "https://github.com/ccch1mneyyy/dsh-TUI/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.mit;
    mainProgram = "dsh-tui";
    inherit (nodejs_24.meta) platforms;
  };
})
