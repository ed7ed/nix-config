{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.profiles.waybar;
  colors = config.theme.colors;
  monoFont = config.profiles.fonts.mono;

  weatherIcon = pkgs.writeShellApplication {
    name = "weather-icon";
    runtimeInputs = with pkgs; [
      coreutils
      curl
      jq
    ];
    text = builtins.readFile ./bin/weather-icon;
  };

  notificationSilencing = pkgs.writeShellApplication {
    name = "notification-silencing";
    runtimeInputs = with pkgs; [
      gnugrep
      mako
    ];
    text = builtins.readFile ./bin/notification-silencing;
  };

  weatherIndicator = pkgs.writeShellApplication {
    name = "weather-indicator";
    runtimeInputs = [ weatherIcon ];
    text = builtins.readFile ./bin/weather-indicator;
  };

  weatherStatus = pkgs.writeShellApplication {
    name = "weather-status";
    runtimeInputs = [
      weatherIcon
      pkgs.coreutils
      pkgs.curl
    ];
    text = builtins.readFile ./bin/weather-status;
  };

in
{
  options.profiles.waybar = {
    enable = lib.mkEnableOption "Enable wayland waybar settings";
  };

  config = lib.mkIf cfg.enable {
    home.packages = with pkgs; [
      btop
      curl
      jq
      libnotify
      pamixer
      upower
      wm-tools
    ];

    programs.waybar = {
      enable = true;
      systemd.enable = true;

      settings = {
        mainBar = {
          reload_style_on_change = true;
          layer = "top";
          position = "top";
          spacing = 0;
          height = 26;
          width = 0;

          modules-left = [
            "custom/nixos"
            "hyprland/workspaces"
          ];

          modules-center = [
            "custom/weather"
            "clock#horizontal"
            "clock#vertical"
            "custom/notification-silencing-indicator"
          ];

          modules-right = [
            "group/tray-expander"
            "bluetooth"
            "network"
            "pulseaudio"
            "cpu"
            "battery"
          ];

          "custom/nixos" = {
            format = "<span>󱄅</span>";
            on-click = "${pkgs.wm-tools}/bin/wm-launch-about";
            on-click-right = "wm-launch-or-focus-tui btop";
            tooltip-format = "About\n\nSuper + Ctrl + m";
          };

          "hyprland/workspaces" = {
            on-click = "activate";
            format = "{icon}";
            format-icons = {
              default = "󰄯";
              "1" = "1";
              "2" = "2";
              "3" = "3";
              "4" = "4";
              "5" = "5";
              "6" = "6";
              "7" = "7";
              "8" = "8";
              "9" = "9";
              "10" = "0";
              active = "󰄯";
            };
            persistent-workspaces = {
              "1" = [ ];
              "2" = [ ];
              "3" = [ ];
              "4" = [ ];
              "5" = [ ];
            };
          };

          "custom/weather" = {
            exec = "${lib.getExe weatherIndicator}";
            return-type = "json";
            interval = 60;
            tooltip = false;
            on-click = "notify-send -u low \"$(${lib.getExe weatherStatus})\"";
          };

          "clock#horizontal" = {
            format = "{:L%a %H:%M}";
            format-alt = "{:L%d %B %Y}";
            tooltip = false;
          };

          "clock#vertical" = {
            format = "{:%H\n  —\n%M}";
            format-alt = "{:L%d %B %Y}";
            tooltip = false;
          };

          "custom/notification-silencing-indicator" = {
            on-click = "${pkgs.wm-tools}/bin/wm-toggle-notification-silencing";
            exec = "${lib.getExe notificationSilencing}";
            signal = 10;
            return-type = "json";
          };

          cpu = {
            interval = 5;
            format = "󰍛";
            on-click = "wm-launch-or-focus-tui btop";
            on-click-right = "${pkgs.wm-tools}/bin/wm-terminal";
          };

          network = {
            format-icons = [
              "󰤯"
              "󰤟"
              "󰤢"
              "󰤥"
              "󰤨"
            ];
            format = "{icon}";
            format-wifi = "{icon}";
            format-ethernet = "󰀂";
            format-disconnected = "󰤮";
            tooltip-format-wifi = "{essid} ({frequency} GHz)";
            tooltip-format-ethernet = "Connected";
            tooltip-format-disconnected = "Disconnected";
            interval = 3;
            spacing = 1;
            on-click = "wm-launch-wifi";
          };

          battery = {
            format = "{capacity}% {icon}";
            format-discharging = "{icon}";
            format-charging = "{icon}";
            format-plugged = "";
            format-icons = {
              charging = [
                "󰢜"
                "󰂆"
                "󰂇"
                "󰂈"
                "󰢝"
                "󰂉"
                "󰢞"
                "󰂊"
                "󰂋"
                "󰂅"
              ];
              default = [
                "󰁺"
                "󰁻"
                "󰁼"
                "󰁽"
                "󰁾"
                "󰁿"
                "󰂀"
                "󰂁"
                "󰂂"
                "󰁹"
              ];
            };
            format-full = "󰂅";
            tooltip-format-discharging = "{power:>1.0f}W↓ {capacity}%";
            tooltip-format-charging = "{power:>1.0f}W↑ {capacity}%";
            interval = 5;
            on-click = "notify-send -u low \"$(${pkgs.wm-tools}/bin/wm-battery-status)\"";
            states = {
              warning = 20;
              critical = 10;
            };
          };

          bluetooth = {
            format = "";
            format-off = "󰂲";
            format-disabled = "󰂲";
            format-connected = "󰂱";
            format-no-controller = "";
            tooltip-format = "Devices connected: {num_connections}";
            on-click = "wm-launch-bluetooth";
          };

          pulseaudio = {
            format = "{icon}";
            on-click = "wm-launch-audio";
            on-click-right = "pamixer -t";
            tooltip-format = "Playing at {volume}%";
            scroll-step = 5;
            format-muted = "";
            format-icons = {
              headphone = "";
              headset = "";
              default = [
                ""
                ""
                ""
              ];
            };
          };

          "group/tray-expander" = {
            orientation = "inherit";
            drawer = {
              transition-duration = 600;
              children-class = "tray-group-item";
            };
            modules = [
              "group/expand-icons"
              "tray"
            ];
          };

          "group/expand-icons" = {
            orientation = "inherit";
            modules = [
              "custom/expand-icon#horizontal"
              "custom/expand-icon#vertical"
            ];
          };

          "custom/expand-icon#horizontal" = {
            format = "";
            tooltip = false;
            on-scroll-up = "";
            on-scroll-down = "";
            on-scroll-left = "";
            on-scroll-right = "";
          };

          "custom/expand-icon#vertical" = {
            format = "";
            rotate = 270;
            tooltip = false;
            on-scroll-up = "";
            on-scroll-down = "";
            on-scroll-left = "";
            on-scroll-right = "";
          };

          tray = {
            icon-size = 12;
            spacing = 17;
          };
        };
      };

      style = ./style.css;
    };

    xdg.configFile."waybar/theme.css".text =
      #css
      ''
        @define-color foreground #${colors.foreground};
        @define-color background #${colors.background};

        * {
          font-family: '${monoFont.name}';
        }
      '';

    # Home manager's waybar module only watches style.css, not @imported theme.css.
    systemd.user.services.waybar.Unit.X-Reload-Triggers = [
      config.xdg.configFile."waybar/theme.css".source
    ];
  };
}
