{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  glibc,
  zlib,
}:

stdenv.mkDerivation rec {
  pname = "agy";
  version = "1.5.16";

  src = fetchurl {
    url = "https://github.com/google-antigravity/antigravity-cli/releases/download/${version}/agy_cli_linux_x64.tar.gz";
    hash = "sha256-m9qyNNBrrRphviMhByZS6wa+eLr/Gsv65HMx2loJCrw=";
  };

  nativeBuildInputs = [ autoPatchelfHook ];
  buildInputs = [
    glibc
    zlib
  ];

  sourceRoot = ".";

  installPhase = ''
    runHook preInstall

    mkdir -p $out/bin
    cp antigravity $out/bin/agy
    chmod +x $out/bin/agy

    runHook postInstall
  '';

  meta = with lib; {
    description = "Google antigravity cli.";
    homepage = "https://github.com/google-antigravity/antigravity-cli";
    license = licenses.unfree;
    platforms = [ "x86_64-linux" ];
    mainProgram = "agy";
  };
}
