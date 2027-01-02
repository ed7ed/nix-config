{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.profiles.neovim;

  wrappedNeovim = pkgs.symlinkJoin {
    name = "neovim-with-sqlite-${pkgs.neovim.version}";
    paths = [ pkgs.neovim ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram "$out/bin/nvim" \
        --set-default LIBSQLITE "${pkgs.sqlite.out}/lib/libsqlite3.so"
    '';
    inherit (pkgs.neovim) meta;
  };
in

{
  options.profiles.neovim = {
    enable = lib.mkEnableOption "Enable neovim settings";

    package = lib.mkOption {
      type = lib.types.package;
      default = wrappedNeovim;
      description = "Neovim package to install and expose to shell/desktop integrations.";
    };
  };

  config = lib.mkIf cfg.enable {
    home = {
      packages = [ cfg.package ];
      sessionVariables = {
        NVIM_HIGHLIGHT_SITE = "${config.xdg.dataHome}/nvim/site";
        NVIM_HIGHLIGHT_THEME = "${config.xdg.stateHome}/nvim/theme.lua";
      };
    };

    xdg.stateFile."nvim/theme.lua".text = config.theme.neovim;

    xdg.mimeApps = {
      defaultApplications = {
        "application/json" = [ "neovim.desktop" ];
        "application/x-shellscript" = [ "neovim.desktop" ];
        "application/xml" = [ "neovim.desktop" ];
        "text/english" = [ "neovim.desktop" ];
        "text/plain" = [ "neovim.desktop" ];
        "text/x-c" = [ "neovim.desktop" ];
        "text/x-c++" = [ "neovim.desktop" ];
        "text/x-c++hdr" = [ "neovim.desktop" ];
        "text/x-c++src" = [ "neovim.desktop" ];
        "text/x-chdr" = [ "neovim.desktop" ];
        "text/x-csrc" = [ "neovim.desktop" ];
        "text/x-java" = [ "neovim.desktop" ];
        "text/x-makefile" = [ "neovim.desktop" ];
        "text/x-moc" = [ "neovim.desktop" ];
        "text/x-pascal" = [ "neovim.desktop" ];
        "text/x-tcl" = [ "neovim.desktop" ];
        "text/x-tex" = [ "neovim.desktop" ];
        "text/xml" = [ "neovim.desktop" ];
      };
    };

    profiles.nextcloud-sync = {
      items = {
        nvim-bookmarks = {
          local = "${config.home.homeDirectory}/.local/share/nvim/bookmarks.sqlite.db";
          remote = "sync/local/share/nvim/bookmarks.sqlite.db";
          checkCmd = ''count=$(sqlite3 -readonly -batch -list -noheader "$1" "SELECT count(*) FROM node_relationships;") && [ "$count" -gt 0 ]'';
        };

        nvim-spell = {
          local = "${config.home.homeDirectory}/.local/share/nvim/site/spell";
          remote = "sync/local/share/nvim/site/spell";
          dir = true;
        };
      };
    };
  };
}
