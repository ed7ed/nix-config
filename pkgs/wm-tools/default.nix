{
  lib,
  stdenv,
  pkgs,
}:

let
  runtimeDeps = with pkgs; [
    bluetui
    chromium
    fastfetch
    gawk
    ghostty
    gnugrep
    hyprland
    impala
    jq
    libnotify # notify-send
    libxkbcommon
    terminaltexteffects
    upower
    util-linux # flock, setsid, rfkill
    uwsm
    wiremix
    xdg-terminal-exec
  ];

  wrapperDeps =
    runtimeDeps
    ++ (with pkgs; [
      coreutils
      hyprlock
      localsend
      procps
      quickshell
      systemd
      wl-clipboard
    ]);
in

stdenv.mkDerivation {
  pname = "wm-tools";
  version = "1.0.0";
  dontUnpack = true;
  nativeBuildInputs = [ pkgs.makeWrapper ];
  buildInputs = runtimeDeps;

  logo = ../../logo.txt;

  installPhase = ''
    mkdir -p "$out/bin"

    for src in ${./bin}/*; do
      substituteAll "$src" "$out/bin/$(basename "$src")"
    done

    chmod a+x "$out/bin"/*

    for i in $out/bin/*; do
      wrapProgram "$i" \
        --prefix PATH : "$out/bin:${lib.makeBinPath wrapperDeps}"
    done

    runHook postInstall
  '';
}
