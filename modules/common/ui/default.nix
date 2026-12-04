{
  colorTheme ? "tokyo-night",
  config,
  lib,
  pkgs,
  ...
}:

let
  themes = {
    catppuccin-latte = {
      backgroundImg = ./backgrounds/1-color-fade.webp;
      backgroundImgBlur = ./backgrounds/1-color-fade.webp;
      colorScheme = "light";

      neovimTheme =
        #lua
        ''
          vim.o.background = "light"
          vim.cmd("colorscheme catppuccin-latte")
        '';

      gtkTheme = {
        name = "Adwaita";
        package = pkgs.gnome-themes-extra;
      };

      iconTheme = {
        name = "Yaru-blue";
        package = pkgs.yaru-theme;
      };

      theme = {
        accent = "1e66f5";
        cursor = "dc8a78";

        foreground = "4c4f69";
        background = "eff1f5";

        selection_foreground = "eff1f5";
        selection_background = "dc8a78";

        color0 = "bcc0cc";
        color1 = "d20f39";
        color2 = "40a02b";
        color3 = "df8e1d";
        color4 = "1e66f5";
        color5 = "ea76cb";
        color6 = "179299";
        color7 = "5c5f77";
        color8 = "acb0be";
        color9 = "d20f39";
        color10 = "40a02b";
        color11 = "df8e1d";
        color12 = "1e66f5";
        color13 = "ea76cb";
        color14 = "179299";
        color15 = "6c6f85";
      };
    };

    tokyo-night = {
      backgroundImg = ./backgrounds/1-winding-road.webp;
      backgroundImgBlur = ./backgrounds/1-winding-road.webp;
      colorScheme = "dark";

      neovimTheme =
        #lua
        ''
          vim.o.background = "dark"
          vim.cmd("colorscheme tokyonight-night")
        '';

      gtkTheme = {
        name = "Adwaita-dark";
        package = pkgs.gnome-themes-extra;
      };

      iconTheme = {
        name = "Yaru-magenta";
        package = pkgs.yaru-theme;
      };

      theme = {
        accent = "7aa2f7";
        cursor = "c0caf5";

        foreground = "a9b1d6";
        background = "1a1b26";

        selection_foreground = "c0caf5";
        selection_background = "7aa2f7";

        color0 = "32344a";
        color1 = "f7768e";
        color2 = "9ece6a";
        color3 = "e0af68";
        color4 = "7aa2f7";
        color5 = "ad8ee6";
        color6 = "449dab";
        color7 = "787c99";
        color8 = "444b6a";
        color9 = "ff7a93";
        color10 = "b9f27c";
        color11 = "ff9e64";
        color12 = "7da6ff";
        color13 = "bb9af7";
        color14 = "0db9d7";
        color15 = "acb0d0";
      };
    };
  };
in

{
  options.ui = {
    scale = lib.mkOption {
      description = "Global ui scale factor shared across hyprland, greetd, and plymouth.";
      type = lib.types.number;
      default = 1.0;
    };

    gdkScale = lib.mkOption {
      description = "Integer gdk scale factor for gtk and xwayland applications.";
      type = lib.types.ints.positive;
      default = if config.ui.scale > 1.25 then 2 else 1;
    };

    backgroundImg = lib.mkOption {
      description = "Current ui wallpaper path.";
      type = lib.types.path;
    };

    backgroundImgBlur = lib.mkOption {
      description = "Current ui blurred wallpaper path.";
      type = lib.types.path;
    };

    colorScheme = lib.mkOption {
      description = "Color scheme polarity.";
      type = lib.types.enum [
        "light"
        "dark"
      ];
    };

    neovimTheme = lib.mkOption {
      description = "Lua snippet configuring neovim colorscheme.";
      type = lib.types.lines;
    };

    gtkTheme = lib.mkOption {
      description = "GTK theme configuration.";
      type = lib.types.attrsOf lib.types.anything;
    };

    iconTheme = lib.mkOption {
      description = "Icon theme configuration.";
      type = lib.types.attrsOf lib.types.anything;
    };

    theme = lib.mkOption {
      description = "Current ui color palette.";
      type = lib.types.attrsOf lib.types.str;
    };
  };

  config = {
    ui = themes.${colorTheme} or themes.tokyo-night;
  };
}
