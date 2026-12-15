{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.profiles.ghostty;
  colors = config.theme.colors;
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
        background = "#${colors.background}";
        foreground = "#${colors.foreground}";
        "cursor-color" = "#${colors.cursor}";
        "selection-background" = "#${colors.selection_background}";
        "selection-foreground" = "#${colors.selection_foreground}";

        palette = [
          "0=#${colors.color0}"
          "1=#${colors.color1}"
          "2=#${colors.color2}"
          "3=#${colors.color3}"
          "4=#${colors.color4}"
          "5=#${colors.color5}"
          "6=#${colors.color6}"
          "7=#${colors.color7}"
          "8=#${colors.color8}"
          "9=#${colors.color9}"
          "10=#${colors.color10}"
          "11=#${colors.color11}"
          "12=#${colors.color12}"
          "13=#${colors.color13}"
          "14=#${colors.color14}"
          "15=#${colors.color15}"
        ];

        # Font
        "font-family" = monoFont.name;
        "font-style" = "Regular";
        "font-size" = 9;

        # Window
        "bell-features" = "no-attention";
        "confirm-close-surface" = false;
        "gtk-toolbar-style" = "flat";
        "resize-overlay" = "never";
        "scrollbar" = "never";
        "window-padding-x" = 10;
        "window-padding-y" = 10;
        "window-theme" = "ghostty";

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
