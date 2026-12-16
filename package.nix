{
  lib,
  stdenv,
  fetchurl,
  dpkg,
  autoPatchelfHook,
  makeShellWrapper,
  wrapGAppsHook3,
  addDriverRunpath,
  alsa-lib,
  at-spi2-atk,
  at-spi2-core,
  atk,
  bubblewrap,
  cairo,
  cups,
  dbus,
  expat,
  glib,
  gtk3,
  libayatana-appindicator,
  libcap_ng,
  libdrm,
  libgbm,
  libglvnd,
  libnotify,
  libpulseaudio,
  libsecret,
  libseccomp,
  libuuid,
  libx11,
  libxcb,
  libxcomposite,
  libxdamage,
  libxext,
  libxfixes,
  libxkbcommon,
  libxrandr,
  libxshmfence,
  libxtst,
  nspr,
  nss,
  openssh,
  pango,
  pipewire,
  socat,
  systemd,
  vulkan-loader,
  wayland,
  xdg-utils,
}:

let
  sources = lib.importJSON ./sources.json;
  source =
    sources.${stdenv.hostPlatform.system}
      or (throw "claude-desktop: unsupported system ${stdenv.hostPlatform.system}");
in
stdenv.mkDerivation {
  pname = "claude-desktop";
  inherit (sources) version;

  src = fetchurl {
    url = "https://downloads.claude.ai/claude-desktop/apt/stable/${source.path}";
    inherit (source) hash;
  };

  nativeBuildInputs = [
    dpkg
    autoPatchelfHook
    makeShellWrapper
    wrapGAppsHook3
  ];

  buildInputs = [
    alsa-lib
    at-spi2-atk
    at-spi2-core
    atk
    cairo
    cups
    dbus
    expat
    glib
    gtk3
    libcap_ng
    libgbm
    libseccomp
    libx11
    libxcb
    libxcomposite
    libxdamage
    libxext
    libxfixes
    libxkbcommon
    libxrandr
    nspr
    nss
    pango
    pipewire
    stdenv.cc.cc.lib
    systemd
  ];

  # Libraries Chromium and Electron open with dlopen at run time.
  runtimeDependencies = [
    libayatana-appindicator
    libdrm
    libglvnd
    libnotify
    libpulseaudio
    libsecret
    libuuid
    libxshmfence
    libxtst
    vulkan-loader
    wayland
  ];

  appendRunpaths = [ "${addDriverRunpath.driverLink}/lib" ];

  dontWrapGApps = true;
  # The Electron binary is 200+ MB; stripping would only slow the build.
  dontStrip = true;

  unpackPhase = "dpkg-deb --fsys-tarfile $src | tar -x --no-same-permissions --no-same-owner";

  installPhase = ''
    runHook preInstall

    mkdir -p $out/lib $out/share/mime/packages
    cp -r usr/lib/claude-desktop $out/lib/
    cp -r usr/share/applications usr/share/icons usr/share/pixmaps $out/share/
    cp usr/lib/claude-desktop/resources/linux-mime/com.anthropic.Claude.xml $out/share/mime/packages/

    # The setuid helper cannot exist in the store; Chromium falls back to user namespaces.
    rm $out/lib/claude-desktop/chrome-sandbox

    runHook postInstall
  '';

  postFixup = ''
    makeShellWrapper $out/lib/claude-desktop/claude-desktop $out/bin/claude-desktop \
      "''${gappsWrapperArgs[@]}" \
      --prefix PATH : ${
        lib.makeBinPath [
          bubblewrap
          openssh
          socat
          xdg-utils
        ]
      } \
      --add-flags "\''${NIXOS_OZONE_WL:+\''${WAYLAND_DISPLAY:+--ozone-platform=wayland --enable-features=WaylandWindowDecorations}}"
  '';

  passthru.updateScript = ./update.sh;

  meta = {
    description = "Desktop application for Claude.ai (official Linux beta)";
    homepage = "https://claude.ai/download";
    license = lib.licenses.unfree;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    mainProgram = "claude-desktop";
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
    ];
  };
}
