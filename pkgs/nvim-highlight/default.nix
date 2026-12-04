{
  lib,
  stdenv,
  pkgs,
}:

let
  treesitter = pkgs.vimPlugins.nvim-treesitter.withAllGrammars;

  treesitterBundle = pkgs.symlinkJoin {
    name = "nvim-highlight-treesitter";
    paths = [ treesitter ] ++ treesitter.dependencies;
  };
in

stdenv.mkDerivation {
  pname = "nvim-highlight";
  version = "1.0.0";
  dontUnpack = true;

  nativeBuildInputs = [
    pkgs.luajitPackages.fennel
    pkgs.makeWrapper
  ];

  buildPhase = ''
    runHook preBuild

    fennel \
      --globals vim \
      --no-metadata \
      --compile ${./nvim-highlight.fnl} > nvim-highlight.lua

    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall

    install -Dm644 nvim-highlight.lua "$out/share/nvim-highlight/nvim-highlight.lua"
    mkdir -p "$out/bin"
    makeWrapper "${lib.getExe pkgs.neovim}" "$out/bin/nvim-highlight" \
      --add-flag -l \
      --add-flag "$out/share/nvim-highlight/nvim-highlight.lua" \
      --set-default NVIM_HIGHLIGHT_FALLBACK_TREESITTER "${treesitterBundle}"

    runHook postInstall
  '';

  meta = {
    description = "Headless neovim tree-sitter syntax highlighter to 24-bit ansi.";
    license = lib.licenses.mit;
    platforms = lib.platforms.all;
    mainProgram = "nvim-highlight";
  };
}
