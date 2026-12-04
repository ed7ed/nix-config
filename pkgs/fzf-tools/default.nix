{
  lib,
  stdenv,
  pkgs,
  wm-tools,
}:

let
  runtimeDeps = with pkgs; [
    coreutils # dirname
    eza
    fd
    findutils # xargs
    fzf
    gawk
    gnupg
    libtinfo # tput
    perl
    python3
    wm-tools # wm-browser
    zsh
  ];
in

stdenv.mkDerivation rec {
  pname = "fzf-tools";
  version = "1.0.0";
  dontUnpack = true;
  nativeBuildInputs = [ pkgs.makeWrapper ];
  buildInputs = runtimeDeps;
  shareDir = "${placeholder "out"}/share/${pname}";

  installPhase = ''
    runHook preInstall

    mkdir -p "$shareDir"
    for src in ${./scripts}/*; do
      substituteAll "$src" "$shareDir/$(basename "$src")"
    done

    mkdir -p "$out/bin"
    for src in ${./bin}/*; do
      substituteAll "$src" "$out/bin/$(basename "$src")"
    done
    chmod a+x "$out/bin"/*
    for i in $out/bin/*; do
      wrapProgram "$i" \
        --prefix PATH : "${lib.makeBinPath runtimeDeps}"
    done

    runHook postInstall
  '';

  meta = {
    description = "Fzf wrappers and helpers for daily work.";
    license = lib.licenses.mit;
    platforms = lib.platforms.all;
    homepage = "https://eli.danko.me";
  };
}
