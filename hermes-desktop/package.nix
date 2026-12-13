# SPDX-License-Identifier: GPL-3.0-or-later
# SPDX-FileCopyrightText: 2026 KIM Hyunjae

{
  appimageTools,
  coreutils,
  curl,
  fetchurl,
  gnugrep,
  gnused,
  lib,
  makeDesktopItem,
  makeWrapper,
  nix-update,
  writeShellApplication,
  yq-go,
}:
let
  pname = "hermes-desktop";
  version = "1.0.3";

  # electron-builder's appId/desktopName for the bundled Linux variant, and the
  # StartupWMClass upstream ships in the AppImage's own desktop entry.
  appId = "com.nousresearch.hermes-bundled";

  # Stable artifacts are archived under the release attempt that produced them,
  # so the object key carries `rc.<N>` beside the version: `rc.N` counts attempts
  # of the same version, not channel (see upstream scripts/releases/entrypoint.py).
  # It moves independently of the version, so the update script rewrites it.
  attempt = "rc.1";

  src = fetchurl {
    url = "https://hermes-assets.nousresearch.com/releases/tag/${attempt}-v${version}/HermesBundled-${version}-linux-x86_64.AppImage";
    hash = "sha256-2juoCBvXjLxktUar7+UkypWjawjya+J0pX5bLv4V7sA=";
  };

  desktopItem = makeDesktopItem {
    name = appId;
    desktopName = "Hermes Agent";
    comment = "Native desktop shell for Hermes Agent";
    exec = "${appId} %U";
    icon = appId;
    startupWMClass = appId;
    categories = [ "Development" ];
    mimeTypes = [ "x-scheme-handler/hermes" ];
  };

  # nix-update cannot discover the latest version from the download endpoint and
  # cannot see the attempt key at all, so both come from the feed electron-updater
  # itself reads; only the version is left for nix-update to bump.
  updateScriptInner = writeShellApplication {
    name = "${pname}-update-script";
    runtimeInputs = [
      coreutils
      curl
      gnugrep
      gnused
      nix-update
      yq-go
    ];
    text = ''
      attr="''${1:-$UPDATE_NIX_ATTR_PATH}"
      if [ -z "$attr" ]; then
        echo "ERR: pass the attribute path, or set UPDATE_NIX_ATTR_PATH" >&2
        exit 1
      fi

      feed="https://hermes-assets.nousresearch.com/releases/linux/stable/stable-linux.yml"
      package_file="''${attr##*.}/package.nix"
      feed_yaml="$(mktemp)"
      trap 'rm -f "$feed_yaml"' EXIT

      curl --fail --silent --show-error --location --output "$feed_yaml" "$feed"
      version="$(yq -e -r '.version' "$feed_yaml")"
      path="$(yq -e -r '.path' "$feed_yaml")"

      case "$path" in
        /releases/tag/*) ;;
        *)
          echo "ERR: $feed points outside releases/tag: $path" >&2
          exit 1
          ;;
      esac

      tag="''${path#/releases/tag/}"
      tag="''${tag%%/*}"
      attempt="''${tag%-v"$version"}"
      if ! printf '%s' "$attempt" | grep --quiet --extended-regexp '^rc\.[0-9]+$'; then
        echo "ERR: $tag is not rc.<N>-v$version" >&2
        exit 1
      fi

      if [ ! -f "$package_file" ]; then
        echo "ERR: $package_file is missing; run from the repository root" >&2
        exit 1
      fi

      sed --in-place "s|^\( *\)attempt = \".*\";$|\1attempt = \"$attempt\";|" "$package_file"
      if ! grep --quiet --fixed-strings "attempt = \"$attempt\";" "$package_file"; then
        echo "ERR: could not rewrite attempt in $package_file" >&2
        exit 1
      fi

      exec nix-update --flake --version "$version" "$attr"
    '';
  };
in
appimageTools.wrapType2 (finalAttrs: {
  inherit pname version src;

  # Renames the FHS wrapper so the launcher, icon, StartupWMClass and
  # mainProgram all carry the app id.
  executableName = appId;

  nativeBuildInputs = [ makeWrapper ];

  extraInstallCommands = ''
    for icon in ${finalAttrs.contents}/usr/share/icons/hicolor/*/apps/'Hermes Agent.png'; do
      size="$(basename "$(dirname "$(dirname "$icon")")")"
      install -Dm644 "$icon" "$out/share/icons/hicolor/$size/apps/${appId}.png"
    done

    install -Dm644 ${desktopItem}/share/applications/${appId}.desktop \
      "$out/share/applications/${appId}.desktop"

    wrapProgram "$out/bin/${appId}" \
      --add-flags "--enable-features=WaylandWindowDecorations --ozone-platform-hint=auto --enable-wayland-ime --wayland-text-input-version=3"
  '';

  passthru.updateScript = "${updateScriptInner}/bin/${pname}-update-script";

  meta = {
    description = "Native desktop shell for Hermes Agent";
    homepage = "https://hermesagent.com/desktop";
    changelog = "https://github.com/NousResearch/hermes-agent/releases";
    license = lib.licenses.mit;
    mainProgram = appId;
    platforms = [ "x86_64-linux" ];
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
  };
})
