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
    export TTS_VOICE=${lib.escapeShellArg cfg.voice}
    export TTS_SPEED="${toString cfg.speed}"
    exec ${kokoroPython}/bin/python ${./tts.py}
  '';

  ttsTrigger = pkgs.writeShellScriptBin "tts" ''
    exec ${pkgs.python3}/bin/python -c '
    import os, socket, sys
    payload = " ".join(sys.argv[1:]).encode("utf-8") if sys.argv[1:] else sys.stdin.buffer.read()
    if not payload.strip():
        raise SystemExit(0)
    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
        s.connect(os.environ["XDG_RUNTIME_DIR"] + "/tts.sock")
        s.sendall(payload)
        s.shutdown(socket.SHUT_WR)
        for line in s.makefile("r", encoding="utf-8"):
            sys.stdout.write(line)
            sys.stdout.flush()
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
      description = "Text-to-speech streaming client command.";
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
