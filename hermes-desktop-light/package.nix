# SPDX-License-Identifier: GPL-3.0-or-later
# SPDX-FileCopyrightText: 2026 KIM Hyunjae

{
  copyDesktopItems,
  electron_44,
  fetchFromGitHub,
  fetchPnpmDeps,
  formats,
  imagemagick,
  jq,
  lib,
  makeDesktopItem,
  makeWrapper,
  nix-update-script,
  node-gyp,
  nodejs_26,
  pnpm_12,
  pnpmConfigHook,
  python3,
  stdenv,
}:
let
  # The major version upstream pins in apps/desktop/package.json.
  electron = electron_44;

  # Upstream's identity for the light variant (apps/desktop/product-identity.cjs).
  appId = "com.nousresearch.hermes-light";
in
stdenv.mkDerivation (
  finalAttrs:
  let
    # Baked into the app at build time. `payload` selects the light variant, and
    # `updateMechanism` turns the in-app updater off.
    installStamp = (formats.json { }).generate "install-stamp.json" {
      schemaVersion = 2;
      commit = null;
      commitDate = null;
      branch = null;
      builtAt = null;
      dirty = false;
      source = "nix";
      distribution = "nix";
      updateMechanism = "external";
      baseVersion = finalAttrs.version;
      displayVersion = finalAttrs.version;
      distance = 0;
      payload = "light";
      tag = "v${finalAttrs.version}";
    };
  in
  {
    pname = "hermes-desktop-light";
    version = "1.1.1";

    src = fetchFromGitHub {
      owner = "NousResearch";
      repo = "hermes-agent";
      tag = "v${finalAttrs.version}";
      hash = "sha256-bak/RxrGK/Kq12yJQ5s3ACrW9XU5UsEUtqtFP8Y/PLs=";
    };

    patches = [ ./remote-only.patch ];
    # Updates merge without review, so a patch whose context changed upstream has
    # to fail the build instead of being fitted in.
    patchFlags = [
      "-p1"
      "--fuzz=0"
    ];

    # Some tests import workspace members that pnpmWorkspaces leaves out, which
    # fails the type check.
    postPatch = ''
      find apps/desktop -name '*.test.*' -delete
    '';

    # The braces make `...` select dependencies; pnpm reads a bare `./dir...` as
    # that directory alone.
    pnpmWorkspaces = [ "{./apps/desktop}..." ];

    pnpmDeps = fetchPnpmDeps {
      inherit (finalAttrs) pname version src;
      inherit (finalAttrs) pnpmWorkspaces;
      pnpm = pnpm_12;
      fetcherVersion = 5;
      # Upstream sets engineStrict with node >= 26, and the fetcher puts the
      # older node that runs pnpm first on PATH.
      prePnpmInstall = ''
        export PATH=${nodejs_26}/bin:$PATH
      '';
      hash = "sha256-B0Dld4af+M7gWY7l7BhnhneZNqiJg4+eW8AG2twu6A8=";
    };

    nativeBuildInputs = [
      copyDesktopItems
      imagemagick
      jq
      makeWrapper
      node-gyp
      nodejs_26
      pnpm_12
      pnpmConfigHook
      python3
    ];

    env.ELECTRON_SKIP_BINARY_DOWNLOAD = "1";

    buildPhase = ''
      runHook preBuild

      node-gyp rebuild \
        --directory=apps/desktop/node_modules/node-pty \
        --runtime=electron \
        --target=${electron.version} \
        --nodedir=${electron.headers} \
        --offline
      # The make leftovers would keep a reference to the node that runs node-gyp.
      find apps/desktop/node_modules/node-pty/build/Release \
        -mindepth 1 -maxdepth 1 ! -name pty.node -exec rm -r {} +
      node apps/desktop/scripts/stage-native-deps.mjs \
        --source "$PWD" --out "$TMPDIR/native-deps"

      node scripts/build/desktop.mjs \
        --source "$PWD" --out "$PWD/apps/desktop/dist" \
        --icons "$PWD" --stamp ${installStamp} \
        --native-deps "$TMPDIR/native-deps" \
        --typecheck
      # `--typecheck` covers the renderer only. Without this, an update that
      # breaks remote-only.patch in the main process would fail at run time.
      node apps/desktop/node_modules/typescript/lib/tsc.js \
        -p apps/desktop/tsconfig.electron.json --noEmit

      runHook postBuild
    '';

    # Electron takes the version and the Wayland app id from package.json.
    # `productName` stays "Hermes" as in upstream's own light build, because it
    # names the user data directory.
    installPhase = ''
      runHook preInstall

      app="$out/share/${finalAttrs.pname}"
      mkdir -p "$app"
      cp -r apps/desktop/dist "$app/"
      jq '.version = "${finalAttrs.version}" | .desktopName = "${appId}"' \
        apps/desktop/package.json > "$app/package.json"

      for size in 16 24 32 48 64 128 256 512; do
        icons="$out/share/icons/hicolor/''${size}x$size/apps"
        mkdir -p "$icons"
        magick apps/desktop/assets/icon.png -resize "''${size}x$size" "$icons/${appId}.png"
      done

      makeWrapper ${lib.getExe electron} "$out/bin/${appId}" \
        --add-flags "--enable-features=WaylandWindowDecorations --ozone-platform-hint=auto --enable-wayland-ime --wayland-text-input-version=3" \
        --add-flags "$app"

      runHook postInstall
    '';

    desktopItems = [
      (makeDesktopItem {
        name = appId;
        desktopName = "Hermes Light";
        comment = "Remote-only desktop client for Hermes Agent";
        exec = "${appId} %U";
        icon = appId;
        startupWMClass = appId;
        categories = [ "Development" ];
        mimeTypes = [ "x-scheme-handler/hermes" ];
      })
    ];

    # Upstream publishes canary builds daily, which push stable releases out of
    # the short feed nix-update reads by default.
    passthru.updateScript = nix-update-script {
      extraArgs = [
        "--flake"
        "--use-github-releases"
        "--version-regex=^v([0-9]{1,3}\\.[0-9]+\\.[0-9]+)$"
      ];
    };

    meta = {
      description = "Remote-only desktop client for Hermes Agent";
      homepage = "https://hermesagent.com/desktop";
      changelog = "https://github.com/NousResearch/hermes-agent/releases/tag/v${finalAttrs.version}";
      license = lib.licenses.mit;
      mainProgram = appId;
      platforms = [
        "x86_64-linux"
        "aarch64-linux"
      ];
    };
  }
)
