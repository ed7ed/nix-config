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

  themeQml = pkgs.writeText "Theme.qml" ''
    pragma Singleton

    import QtQuick

    QtObject {
        readonly property string fontFamily: ${builtins.toJSON monoFont.name}
        readonly property color background: "#eb${colors.background}"
        readonly property color foreground: "#${colors.foreground}"
        readonly property color muted: "#a6${colors.foreground}"
        readonly property color recording: "#${colors.color1}"
        readonly property color saved: "#${colors.color2}"
    }
  '';

  qmldirFile = pkgs.writeText "qmldir" ''
    singleton Theme 1.0 Theme.qml
  '';

  quickshellDir = pkgs.runCommand "wm-recorder-quickshell" { } ''
    mkdir -p "$out"
    cp ${./shell.qml} "$out/shell.qml"
    cp ${themeQml} "$out/Theme.qml"
    cp ${qmldirFile} "$out/qmldir"
  '';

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
