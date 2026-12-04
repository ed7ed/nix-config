{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.profiles.theme;
  uiCfg = config.ui;
  isDark = uiCfg.colorScheme == "dark";
in

{
  options.profiles.theme = {
    enable = lib.mkEnableOption "Enable theme configuration";
  };

  config = lib.mkIf cfg.enable {
    home = {
      packages = with pkgs; [
        gsettings-desktop-schemas
        glib
      ];

      pointerCursor = {
        enable = true;
        name = "Adwaita";
        package = pkgs.gnome-themes-extra;
        size = 24;
        gtk.enable = true;
        x11.enable = true;
      };

      sessionVariables = {
        QT_QPA_PLATFORMTHEME = "gtk3";
        QT_STYLE_OVERRIDE = if isDark then "adwaita-dark" else "adwaita";
      };
    };

    dconf = {
      enable = true;

      settings = {
        "org/gnome/desktop/interface" = {
          color-scheme = if isDark then "prefer-dark" else "prefer-light";
        };
      };
    };

    qt = {
      enable = true;
      platformTheme.name = "gtk3";
      style.name = if isDark then "adwaita-dark" else "adwaita";
    };

    gtk =
      let
        extraCss = builtins.readFile ./gtk-extra.css;
      in
      {
        enable = true;
        theme = uiCfg.gtkTheme;

        gtk3 = {
          enable = true;
          inherit (uiCfg) iconTheme;
          theme = uiCfg.gtkTheme;
          inherit extraCss; # disable border for floating apps.
        };

        gtk4 = {
          enable = true;
          inherit (uiCfg) iconTheme;
          theme = null;
          inherit extraCss;
        };
      };
  };
}
