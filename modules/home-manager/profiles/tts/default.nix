{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.profiles.tts;

  kokoroPython = pkgs.python3.withPackages (ps: [
    ps.kokoro
    ps.spacy-models.en_core_web_sm
  ]);

  ttsDaemon = pkgs.writeShellScriptBin "tts-daemon" ''
    export TTS_PW_PLAY="${pkgs.pipewire}/bin/pw-play"
    export TTS_WL_PASTE="${pkgs.wl-clipboard}/bin/wl-paste"
    export TTS_NOTIFY="${pkgs.libnotify}/bin/notify-send"
    export TTS_VOICE=${lib.escapeShellArg cfg.voice}
    export TTS_SPEED="${toString cfg.speed}"
    exec ${kokoroPython}/bin/python ${./tts.py}
  '';

  ttsTrigger = pkgs.writeShellScriptBin "tts" ''
    exec ${pkgs.python3}/bin/python -c '
    import os, socket, sys
    if len(sys.argv) > 1:
        payload = " ".join(sys.argv[1:]).encode("utf-8")
    elif not sys.stdin.isatty():
        payload = sys.stdin.buffer.read().strip()
    else:
        payload = b""
    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
        s.connect(os.environ["XDG_RUNTIME_DIR"] + "/tts.sock")
        if payload:
            s.sendall(payload)
    ' "$@"
  '';
in

{
  options.profiles.tts = {
    enable = lib.mkEnableOption "Enable local english text-to-speech daemon";

    voice = lib.mkOption {
      type = lib.types.str;
      default = "af_heart"; # af_heart|bf_emma|af_bella
      description = "Default kokoro voice for english speech.";
    };

    speed = lib.mkOption {
      type = lib.types.float;
      default = 1.0;
      description = "Default speech speed multiplier.";
    };

    package = lib.mkOption {
      type = lib.types.package;
      default = ttsTrigger;
      description = "Text-to-speech toggle command.";
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ cfg.package ];

    systemd.user.services.tts = {
      Unit = {
        Description = "Local english text-to-speech daemon";
        PartOf = [ "graphical-session.target" ];
        After = [
          "graphical-session.target"
          "pipewire.service"
        ];
      };

      Service = {
        ExecStart = "${ttsDaemon}/bin/tts-daemon";
        Restart = "on-failure";
        RestartSec = 2;
      };

      Install = {
        WantedBy = [ "graphical-session.target" ];
      };
    };
  };
}
