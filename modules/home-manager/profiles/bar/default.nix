{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.profiles.bar;
  colors = config.theme.colors;
  pick = l: d: if config.theme.colorScheme == "light" then l else d;

  wifiStatus = pkgs.writeShellApplication {
    name = "bar-wifi-status";
    runtimeInputs = with pkgs; [
      gawk
      iproute2
      iw
    ];
    text = builtins.readFile ./bin/wifi-status;
  };

  barDir = lib.mkQuickshellDir {
    inherit pkgs;
    name = "wm-bar-quickshell";
    qmlFiles = lib.fileset.toList (lib.fileset.fileFilter (f: f.hasExt "qml") ./qml);
    themeStrings = {
      fontFamily = config.profiles.fonts.mono.name;
      weatherCity = cfg.weather.city;
      weatherLat = if cfg.weather.latitude != null then toString cfg.weather.latitude else "";
      weatherLon = if cfg.weather.longitude != null then toString cfg.weather.longitude else "";
    };
    themeInts = {
      barHeight = 26;
      gapsOut = 10;
      borderWidth = 2;
      fontSize = 12;
      fontSizeSmall = 11;
    };
    themeColors = {
      background = "#${colors.background}";
      foreground = "#${colors.foreground}";
      muted = "#${pick "b3" "a6"}${colors.foreground}";
      accent = "#${colors.accent}";
      urgent = "#${colors.color1}";
      surface = "#${pick "14" "1a"}${colors.foreground}";
      hoverFill = "#${pick "18" "1f"}${colors.foreground}";
      selectedFill = "#${pick "24" "2e"}${colors.accent}";
      border = "#${pick "38" "40"}${colors.foreground}";
    };
  };

  runtimePath = lib.makeBinPath [
    config.wayland.windowManager.hyprland.package
    wifiStatus
    pkgs.curl
    pkgs.libnotify
    pkgs.mako
    pkgs.wm-tools
  ];

  barRunner = pkgs.writeShellScript "wm-bar" ''
    export PATH="$PATH:${runtimePath}"
    exec ${lib.getExe pkgs.quickshell} -n -c bar
  '';
in

{
  options.profiles.bar = {
    enable = lib.mkEnableOption "Enable quickshell top status bar";

    weather = {
      city = lib.mkOption {
        type = lib.types.str;
        default = "";
        description = "Optional display city name for the weather popup.";
      };

      latitude = lib.mkOption {
        type = lib.types.nullOr lib.types.number;
        default = config.profiles.screen-temperature.latitude;
        description = "Latitude for weather forecast (defaults to screen-temperature or IP geolocation).";
      };

      longitude = lib.mkOption {
        type = lib.types.nullOr lib.types.number;
        default = config.profiles.screen-temperature.longitude;
        description = "Longitude for weather forecast (defaults to screen-temperature or IP geolocation).";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ pkgs.quickshell ];

    xdg.configFile."quickshell/bar".source = barDir;

    systemd.user.services.bar = {
      Unit = {
        Description = "Quickshell status bar";
        PartOf = [ "graphical-session.target" ];
        After = [ "graphical-session.target" ];
        X-Restart-Triggers = [ "${barDir}" ];
      };

      Service = {
        Environment = [
          "QS_DISABLE_FILE_WATCHER=1"
          "QS_NO_RELOAD_POPUP=1"
          "QS_DISABLE_CRASH_HANDLER=1"
          "QT_NO_XDG_DESKTOP_PORTAL=1"
        ];
        ExecStart = "${barRunner}";
        Restart = "on-failure";
        RestartSec = 1;
      };

      Install = {
        WantedBy = [ "graphical-session.target" ];
      };
    };
  };
}
