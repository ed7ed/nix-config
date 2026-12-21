{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.profiles.menu;
  colors = config.theme.colors;
  identity = config.profiles.identity;
  pick = l: d: if config.theme.colorScheme == "light" then l else d;

  menuDir = lib.mkQuickshellDir {
    inherit pkgs;
    name = "wm-menu-quickshell";
    qmlFiles = lib.fileset.toList (lib.fileset.fileFilter (f: f.hasExt "qml") ./qml);
    themeStrings = {
      fontFamily = config.profiles.fonts.mono.name;
    };
    themeBools = {
      resize = cfg.resize;
    };
    themeInts = {
      gapsOut = 10;
      borderWidth = 2;
      fontSize = 15;
      fontSizeSmall = 12;
    };
    themeColors = {
      background = "#${colors.background}";
      foreground = "#${colors.foreground}";
      muted = "#${pick "b3" "a6"}${colors.foreground}";
      accent = "#${colors.accent}";
      selectedFill = "#${pick "24" "2e"}${colors.accent}";
      border = "#${pick "38" "40"}${colors.foreground}";
      scrim = "#${pick "40" "73"}000000";
    };
  };

  helperBins = pkgs.runCommand "wm-menu-bins" { } ''
    mkdir -p "$out/bin"
    cp ${./bin}/* "$out/bin/"
    chmod +x "$out/bin/"*
  '';

  runtimePath = lib.makeBinPath [
    config.wayland.windowManager.hyprland.package
    helperBins
    pkgs.bash
    pkgs.cliphist
    pkgs.coreutils
    pkgs.gawk
    pkgs.gnupg
    pkgs.gtk3
    pkgs.jq
    pkgs.libnotify
    pkgs.libxkbcommon
    pkgs.quickshell
    pkgs.systemd
    pkgs.wl-clipboard
    pkgs.wm-tools
    pkgs.xdg-utils
  ];

  menuRunner = pkgs.writeShellScript "wm-menu-daemon" ''
    export PATH="$PATH:${runtimePath}"
    exec ${lib.getExe pkgs.quickshell} -n -c menu
  '';

  cliphistRunner = pkgs.writeShellScript "wm-cliphist-watch" ''
    export PATH="$PATH:${
      lib.makeBinPath [
        pkgs.cliphist
        pkgs.wl-clipboard
        helperBins
      ]
    }"
    exec ${pkgs.wl-clipboard}/bin/wl-paste --watch cliphist-store
  '';

  wmMenuPkg = pkgs.writeShellApplication {
    name = "wm-menu";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.quickshell
      pkgs.systemd
    ];
    text = builtins.readFile ./bin/wm-menu;
  };
in

{
  options.profiles.menu = {
    enable = lib.mkEnableOption "Enable quickshell launcher and system menu";

    resize = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Auto-resize the menu height based on the number of visible items.";
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [
      pkgs.cliphist
      pkgs.quickshell
      wmMenuPkg
    ];

    home.sessionVariables = lib.mkIf (identity.vpnConfigPath != "") {
      VPN_CONFIG_PATH = identity.vpnConfigPath;
    };

    xdg.configFile."quickshell/menu".source = menuDir;

    systemd.user.services.menu = {
      Unit = {
        Description = "Quickshell launcher and system menu";
        PartOf = [ "graphical-session.target" ];
        After = [ "graphical-session.target" ];
        X-Restart-Triggers = [
          "${menuDir}"
          "${helperBins}"
        ];
      };

      Service = {
        Environment = [
          "QS_DISABLE_FILE_WATCHER=1"
          "QS_NO_RELOAD_POPUP=1"
          "QS_DISABLE_CRASH_HANDLER=1"
          "QT_NO_XDG_DESKTOP_PORTAL=1"
          "WM_MENU_BOOKMARKS=${identity.bookmarks}"
          "WM_MENU_PASSWORDS=${identity.passwords}"
        ]
        ++ lib.optional (identity.vpnConfigPath != "") "VPN_CONFIG_PATH=${identity.vpnConfigPath}";
        ExecStart = "${menuRunner}";
        Restart = "on-failure";
        RestartSec = 1;
      };

      Install = {
        WantedBy = [ "graphical-session.target" ];
      };
    };

    systemd.user.services.cliphist = {
      Unit = {
        Description = "Clipboard history watcher";
        PartOf = [ "graphical-session.target" ];
        After = [ "graphical-session.target" ];
      };

      Service = {
        ExecStart = "${cliphistRunner}";
        Restart = "on-failure";
        RestartSec = 1;
      };

      Install = {
        WantedBy = [ "graphical-session.target" ];
      };
    };
  };
}
