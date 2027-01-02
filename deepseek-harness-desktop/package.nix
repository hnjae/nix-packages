# SPDX-License-Identifier: GPL-3.0-or-later
# SPDX-FileCopyrightText: 2027 KIM Hyunjae

{
  appimageTools,
  coreutils,
  curl,
  fetchurl,
  imagemagick,
  lib,
  makeDesktopItem,
  makeWrapper,
  nix-update,
  writeShellApplication,
  yq-go,
}:
let
  pname = "deepseek-harness-desktop";
  version = "0.4.0-rc.2";

  # electron-builder's executableName/desktopName, the AppImage's own desktop
  # entry, and its StartupWMClass all use this id.
  appId = "deepseek-harness";

  src = fetchurl {
    url = "https://download.deepseek.com/dsh-desk/bin/linux-x64/stable/deepseek-harness-${version}-linux-x86_64.AppImage";
    hash = "sha256-Er1cYKOTscvg/KoqOc4Y5KwKgs4FJLM3SPtmLuBki0s=";
  };

  desktopItem = makeDesktopItem {
    name = appId;
    desktopName = "DeepSeek Harness";
    comment = "Electron desktop shell for a bundled dsh runtime and external plugins";
    exec = "${appId} %U";
    icon = appId;
    startupWMClass = appId;
    categories = [ "Development" ];
    mimeTypes = [ "x-scheme-handler/dsh" ];
  };

  # The download endpoint cannot tell nix-update the version, so read it from
  # the feed electron-updater reads; the path check keeps src on the same URL
  # pattern the feed publishes.
  updateScriptInner = writeShellApplication {
    name = "${pname}-update-script";
    runtimeInputs = [
      coreutils
      curl
      nix-update
      yq-go
    ];
    text = ''
      attr="''${1:-$UPDATE_NIX_ATTR_PATH}"
      if [ -z "$attr" ]; then
        echo "ERR: pass the attribute path, or set UPDATE_NIX_ATTR_PATH" >&2
        exit 1
      fi

      feed="https://download.deepseek.com/dsh-desk/feeds/linux-x64/stable-linux.yml"
      feed_yaml="$(mktemp)"
      trap 'rm -f "$feed_yaml"' EXIT

      curl --fail --silent --show-error --location --output "$feed_yaml" "$feed"
      version="$(yq -e -r '.version' "$feed_yaml")"
      path="$(yq -e -r '.path' "$feed_yaml")"

      expected="https://download.deepseek.com/dsh-desk/bin/linux-x64/stable/deepseek-harness-$version-linux-x86_64.AppImage"
      if [ "$path" != "$expected" ]; then
        echo "ERR: $feed path is $path; expected $expected" >&2
        exit 1
      fi

      exec nix-update --flake --version "$version" "$attr"
    '';
  };
in
appimageTools.wrapAppImage (finalAttrs: {
  inherit pname version src;

  # The app enables electron-updater only when resources/app-update.yml exists
  # (apps/desktop/src/update-coordinator.ts), so remove it during extraction.
  contents = appimageTools.extract {
    inherit (finalAttrs) pname version src;
    postExtract = ''
      rm -f "$out/resources/app-update.yml"
    '';
  };

  # The command sandbox tries bwrap from PATH before it falls back to Landlock.
  extraPkgs = pkgs: [ pkgs.bubblewrap ];

  # Renames the FHS wrapper so the launcher, icon, StartupWMClass and
  # mainProgram all carry the app id.
  executableName = appId;

  nativeBuildInputs = [
    imagemagick
    makeWrapper
  ];

  extraInstallCommands = ''
    # Upstream ships only a 1024x1024 icon; generate the standard sizes.
    for size in 16 24 32 48 64 128 256 512 1024; do
      icons="$out/share/icons/hicolor/''${size}x$size/apps"
      mkdir -p "$icons"
      magick ${finalAttrs.contents}/usr/share/icons/hicolor/1024x1024/apps/${appId}.png \
        -resize "''${size}x$size" "$icons/${appId}.png"
    done

    install -Dm644 ${desktopItem}/share/applications/${appId}.desktop \
      "$out/share/applications/${appId}.desktop"

    wrapProgram "$out/bin/${appId}" \
      --add-flags "--enable-features=WaylandWindowDecorations --ozone-platform-hint=auto --enable-wayland-ime --wayland-text-input-version=3"
  '';

  passthru = {
    inherit src;
    updateScript = "${updateScriptInner}/bin/${pname}-update-script";
  };

  meta = {
    description = "Electron desktop shell for a bundled dsh runtime and external plugins";
    homepage = "https://github.com/deepseek-ai/deepseek-harness";
    changelog = "https://github.com/deepseek-ai/deepseek-harness/releases/tag/dsh-v${version}";
    license = lib.licenses.mit;
    mainProgram = appId;
    platforms = [ "x86_64-linux" ];
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
  };
})
