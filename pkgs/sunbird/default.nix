{
  lib,
  stdenvNoCC,
  fetchurl,
  discord-phoenix,
  sunbirdSrc,
  sunbirdLoader,
  makeDesktopItem,
  glib,
  libnotify,
  wl-clipboard,
}:

let
  version = (lib.importTOML "${sunbirdSrc}/Cargo.toml").workspace.package.version;

  # Read the Linux x86_64 Discord Phoenix build pinned by this Sunbird release.
  discordPin = (lib.importJSON "${sunbirdSrc}/web/discord.json").distros.linux-x86_64;

  discordPhoenixSrc = fetchurl {
    name = "discord-phoenix-stable-${discordPin.version}-x86_64-linux.distro";
    inherit (discordPin) url sha256;
  };

  discordPhoenixPinned = discord-phoenix.overrideAttrs {
    inherit (discordPin) version;
    src = discordPhoenixSrc;
  };

  sunbirdIcon = builtins.toFile "tools.sunbird.Sunbird.svg" ''
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 120 120">
      <rect x="4" y="4" width="112" height="112" rx="26" fill="#2b2d31"/>
      <circle cx="74" cy="36" r="17" fill="#f2b04e"/>
      <path d="M16 82 C 35 56, 52 56, 63 74 C 74 56, 91 54, 105 66" fill="none" stroke="#f2f2f0" stroke-width="9" stroke-linecap="round" stroke-linejoin="round"/>
    </svg>
  '';

  desktopItem = makeDesktopItem {
    name = "sunbird";
    desktopName = "Sunbird";
    genericName = "Instant Messenger";
    comment = "Discord Phoenix with Sunbird";
    exec = "sunbird %U";
    icon = "tools.sunbird.Sunbird";
    mimeTypes = [ "x-scheme-handler/discord" ];
    startupWMClass = "com.discord.libdiscord";
    categories = [
      "Network"
      "InstantMessaging"
    ];
    keywords = [
      "discord"
      "phoenix"
      "sunbird"
      "messenger"
    ];
  };

  gateOnlyDesktopItem = makeDesktopItem {
    name = "sunbird-gate-only";
    desktopName = "Sunbird (access gate only)";
    genericName = "Instant Messenger";
    comment = "Discord Phoenix past the access gate, without plugins";
    exec = "sunbird --gate-only %U";
    icon = "tools.sunbird.Sunbird";
    startupWMClass = "com.discord.libdiscord";
    categories = [
      "Network"
      "InstantMessaging"
    ];
  };

  runtimeTools = lib.makeBinPath [
    glib.bin
    libnotify
    wl-clipboard
  ];
in
stdenvNoCC.mkDerivation {
  pname = "sunbird";
  inherit version;

  dontUnpack = true;
  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/bin" \
      "$out/lib" \
      "$out/share/applications" \
      "$out/share/icons/hicolor/scalable/apps"

    install -Dm644 "${sunbirdLoader}" "$out/lib/libphoenix.so"

    cat > "$out/bin/sunbird" <<'EOF'
    #!/bin/sh
    set -eu

    data=''${XDG_DATA_HOME:-''${HOME:+$HOME/.local/share}}
    if [ -n "$data" ]; then
      shim="$data/sunbird/sunbird"
      if [ "$(readlink "$shim" 2>/dev/null || true)" != "@self@" ]; then
        mkdir -p "$data/sunbird"
        ln -sfn "@self@" "$shim"
      fi
    fi

    while [ "''${1:-}" = "--gate-only" ] || [ "''${1:-}" = "--no-runtime" ]; do
      export SUNBIRD_GATE_ONLY=1
      shift
    done

    export PATH="$PATH:@runtimeTools@"
    export LD_PRELOAD="@loader@''${LD_PRELOAD:+:$LD_PRELOAD}"

    exec "@discord@" "$@"
    EOF

    substituteInPlace "$out/bin/sunbird" \
      --replace-fail "@self@" "$out/bin/sunbird" \
      --replace-fail "@loader@" "$out/lib/libphoenix.so" \
      --replace-fail "@discord@" "${lib.getExe discordPhoenixPinned}" \
      --replace-fail "@runtimeTools@" "${runtimeTools}"

    chmod +x "$out/bin/sunbird"

    ln -s "${desktopItem}/share/applications/sunbird.desktop" \
      "$out/share/applications/sunbird.desktop"
    ln -s "${gateOnlyDesktopItem}/share/applications/sunbird-gate-only.desktop" \
      "$out/share/applications/sunbird-gate-only.desktop"
    install -Dm644 "${sunbirdIcon}" \
      "$out/share/icons/hicolor/scalable/apps/tools.sunbird.Sunbird.svg"

    runHook postInstall
  '';

  passthru = {
    discord-phoenix = discordPhoenixPinned;
  };

  meta = {
    description = "Client modification and plugin platform for Discord Phoenix";
    homepage = "https://sunbird.tools/";
    changelog = "https://github.com/sunbird-tools/sunbird/releases/tag/v${version}";
    license = lib.licenses.eupl12;
    platforms = [ "x86_64-linux" ];
    mainProgram = "sunbird";
  };
}
