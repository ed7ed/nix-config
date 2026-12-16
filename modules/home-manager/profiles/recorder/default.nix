{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.profiles.recorder;
  colors = config.theme.colors;
  monoFont = config.profiles.fonts.mono;

  quickshellDir = lib.mkQuickshellDir {
    inherit pkgs;
    name = "wm-recorder-quickshell";
    qmlFiles = [ ./shell.qml ];
    themeStrings.fontFamily = monoFont.name;
    themeColors = {
      background = "#eb${colors.background}";
      foreground = "#${colors.foreground}";
      muted = "#a6${colors.foreground}";
      recording = "#${colors.color1}";
      saved = "#${colors.color2}";
    };
  };

  recorderPackage = pkgs.writeShellScriptBin "wm-recorder" ''
    export WM_RECORDER_FFMPEG="${pkgs.ffmpeg}/bin/ffmpeg"
    export WM_RECORDER_QUICKSHELL="${pkgs.quickshell}/bin/quickshell"
    export WM_RECORDER_QML_DIR="${quickshellDir}"
    export WM_RECORDER_WL_COPY="${pkgs.wl-clipboard}/bin/wl-copy"
    export WM_RECORDER_OUTPUT_DIR=${lib.escapeShellArg cfg.outputDir}
    exec ${pkgs.bash}/bin/bash ${./recorder.sh} "$@"
  '';
in

{
  options.profiles.recorder = {
    enable = lib.mkEnableOption "Enable personal audio recorder";

    outputDir = lib.mkOption {
      type = lib.types.str;
      default = "${config.home.homeDirectory}/Music/recordings";
      description = "Directory where mp3 recordings are saved.";
    };

    package = lib.mkOption {
      type = lib.types.package;
      default = recorderPackage;
      description = "Audio recorder cli package.";
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [
      cfg.package
      pkgs.quickshell
    ];
  };
}
