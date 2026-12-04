{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.profiles.ghostty;
  theme = config.ui.theme;
  monoFont = config.profiles.fonts.mono;
in

{
  options.profiles.ghostty = {
    enable = lib.mkEnableOption "Enable ghostty settings";
  };

  config = lib.mkIf cfg.enable {
    home.packages = with pkgs; [
      chafa
    ];

    programs.ghostty = {
      enable = true;

      settings = {
        background = "#${theme.background}";
        foreground = "#${theme.foreground}";
        "cursor-color" = "#${theme.cursor}";
        "selection-background" = "#${theme.selection_background}";
        "selection-foreground" = "#${theme.selection_foreground}";

        palette = [
          "0=#${theme.color0}"
          "1=#${theme.color1}"
          "2=#${theme.color2}"
          "3=#${theme.color3}"
          "4=#${theme.color4}"
          "5=#${theme.color5}"
          "6=#${theme.color6}"
          "7=#${theme.color7}"
          "8=#${theme.color8}"
          "9=#${theme.color9}"
          "10=#${theme.color10}"
          "11=#${theme.color11}"
          "12=#${theme.color12}"
          "13=#${theme.color13}"
          "14=#${theme.color14}"
          "15=#${theme.color15}"
        ];

        # Font
        "font-family" = monoFont.name;
        "font-style" = "Regular";
        "font-size" = 9;

        # Window
        "window-theme" = "ghostty";
        "window-padding-x" = 10;
        "window-padding-y" = 10;
        "scrollbar" = "never";
        "confirm-close-surface" = false;
        "resize-overlay" = "never";
        "gtk-toolbar-style" = "flat";

        # Cursor styling
        "cursor-style" = "block";
        "cursor-style-blink" = false;

        # Cursor styling + ssh session terminfo.
        # (all shell integration options must be passed together).
        "shell-integration-features" = "no-cursor,ssh-env";

        # Keyboard bindings
        keybind = [
          "shift+insert=paste_from_clipboard"
          "control+insert=copy_to_clipboard"
          "super+control+shift+alt+arrow_down=resize_split:down,100"
          "super+control+shift+alt+arrow_up=resize_split:up,100"
          "super+control+shift+alt+arrow_left=resize_split:left,100"
          "super+control+shift+alt+arrow_right=resize_split:right,100"
        ];

        # Slowdown mouse scrolling.
        "mouse-scroll-multiplier" = 0.95;

        # Fix general slowness on hyprland (https://github.com/ghostty-org/ghostty/discussions/3224).
        "async-backend" = "epoll";
      };
    };

    home.activation.restartGhostty = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      $DRY_RUN_CMD ${pkgs.procps}/bin/pkill -SIGUSR2 ghostty || true
    '';
  };
}
