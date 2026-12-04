{
  lib,
  stdenv,
  pkgs,
}:

let
  runtimeDeps = with pkgs; [
    gnused
    jq
  ];
in

stdenv.mkDerivation {
  pname = "dev-tools";
  version = "1.0.0";
  dontUnpack = true;
  nativeBuildInputs = [ pkgs.makeWrapper ];
  buildInputs = runtimeDeps;

  installPhase = ''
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
}
