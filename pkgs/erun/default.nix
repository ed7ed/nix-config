{
  lib,
  stdenv,
  pkgs,
  beam29,
}:

let
  runtimeDeps = [ beam29.elixir ];
in

stdenv.mkDerivation {
  pname = "erun";
  version = "1.0.0";
  # Avoid the "> variable $src or $srcs should point to the source" error.
  dontUnpack = true;
  nativeBuildInputs = [ pkgs.makeWrapper ];
  buildInputs = runtimeDeps;

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/bin"
    mkdir -p "$out/opt/erun"
    substituteAll "${./erun.sh}" "$out/bin/erun"
    cp -r "${./scripts}" "$out/opt/erun/scripts"
    chmod a+x "$out/bin"/*

    for i in $out/bin/*; do
      wrapProgram "$i" \
        --prefix PATH : "${lib.makeBinPath runtimeDeps}"
    done

    runHook postInstall
  '';
}
