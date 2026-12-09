{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.profiles.herdr;
  colors = config.theme.colors;

  herdrPkg = pkgs.herdr.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [
      ./tab-bar.patch
      ./tab-close-focus.patch
    ];
  });

  herdrIsEditor = pkgs.writeShellApplication {
    name = "herdr-is-editor";

    runtimeInputs = [
      herdrPkg
      pkgs.jq
    ];

    text = builtins.readFile ./herdr-is-editor.sh;
  };

  herdrTogglePane = pkgs.writeShellApplication {
    name = "herdr-toggle-pane";

    runtimeInputs = [
      herdrPkg
      herdrIsEditor
      pkgs.coreutils
      pkgs.jq
      pkgs.lazygit
      pkgs.lf
    ];

    text = builtins.readFile ./herdr-toggle-pane.sh;
  };

  herdrPaneNav = pkgs.writeShellApplication {
    name = "herdr-pane-nav";

    runtimeInputs = [
      herdrPkg
      herdrIsEditor
      pkgs.jq
    ];

    text = builtins.readFile ./herdr-pane-nav.sh;
  };

  herdrTheme = builtins.replaceStrings (map (k: "@${k}@") (
    builtins.attrNames colors
  )) (builtins.attrValues colors) (builtins.readFile ./theme.toml);

  herdrConfig = pkgs.writeText "herdr-config.toml" (
    builtins.replaceStrings [ "# @include theme.toml" ] [ (lib.removeSuffix "\n" herdrTheme) ] (
      builtins.readFile ./config.toml
    )
  );
in

{
  options.profiles.herdr = {
    enable = lib.mkEnableOption "Enable herdr ai agent terminal workspace manager.";
  };

  config = lib.mkIf cfg.enable {
    home.packages = with pkgs; [
      herdrPkg
      herdrPaneNav
      herdrTogglePane
      lazygit
      lf
      libnotify
      wm-tools
    ];

    xdg = {
      configFile."herdr/config.toml".source = herdrConfig;

      desktopEntries.wm-herdr = {
        name = "Herdr";
        genericName = "AI Agent Terminal";
        comment = "Terminal workspace manager for AI agents";
        exec = "${pkgs.wm-tools}/bin/wm-launch-or-focus-tui ${lib.getExe herdrPkg}";
        icon = "utilities-terminal";
        terminal = false;
        type = "Application";
        categories = [
          "Development"
          "System"
          "TerminalEmulator"
        ];
        settings = {
          Keywords = "herdr;terminal;tmux;ai;agent;workspace;";
          StartupWMClass = "org.wm.herdr";
        };
      };
    };
  };
}
