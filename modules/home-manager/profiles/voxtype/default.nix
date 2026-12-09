{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.profiles.voxtype;
  colors = config.theme.colors;
  monoFont = config.profiles.fonts.mono;
  toml = pkgs.formats.toml { };
  voxtypePackage = pkgs.voxtype;

  bgRgb = lib.hexToRgb colors.background;
  fgRgb = lib.hexToRgb colors.foreground;

  # Nixpkgs' voxtype does not install the quickshell qml tree, so copy it from
  # upstream source and match the configured monospace nerd font.
  quickshellDir = pkgs.runCommand "voxtype-quickshell" { } ''
    cp -r ${voxtypePackage.src}/quickshell "$out"
    chmod -R u+w "$out"
    substituteInPlace \
      "$out/OsdSurface.qml" \
      "$out/EnginePicker.qml" \
      "$out/MeetingControls.qml" \
      "$out/voxtype-shared/RecipeRenderer.qml" \
      --replace-fail "JetBrainsMono Nerd Font" ${lib.escapeShellArg monoFont.name}
  '';

  osdThemeManifest = toml.generate "voxtype-osd.toml" {
    name = "nix-theme";
    version = "1.0.0";
    palette = "package";

    colors = {
      accent = "#${colors.accent}";
      background = "rgba(${bgRgb}, 0.90)";
      surface = "rgba(${bgRgb}, 0.90)";
      foreground = "#${colors.foreground}";
      muted = "rgba(${fgRgb}, 0.65)";
      success = "#${colors.color2}";
      warning = "#${colors.color3}";
      error = "#${colors.color1}";
      recording = "#${colors.color1}";
      streaming = "#${colors.accent}";
      transcribing = "#${colors.color3}";
      idle = "rgba(${fgRgb}, 0.75)";
    };
  };
in

{
  options.profiles.voxtype = {
    enable = lib.mkEnableOption "Enable voxtype configuration";
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ pkgs.quickshell ];

    services.voxtype = {
      enable = true;
      package = voxtypePackage;
      loadModels = [ "base.en" ];

      environment.PATH = lib.makeBinPath [
        pkgs.coreutils
        pkgs.quickshell
        pkgs.which
        voxtypePackage
      ];

      settings = {
        state_file = "auto";

        hotkey = {
          enabled = false;
        };

        audio.pause_media = true;

        whisper = {
          model = "base.en";
          language = "en";
        };

        output = {
          type_delay_ms = 1;
          notification = {
            on_recording_start = false;
            on_recording_stop = false;
            on_transcription = false;
          };
        };

        osd = {
          frontend = "quickshell";
          style = "nix-theme";
        };
      };
    };

    xdg.dataFile."voxtype/quickshell".source = quickshellDir;
    xdg.configFile."voxtype/osd/nix-theme/voxtype-osd.toml".source = osdThemeManifest;

    systemd.user.services.voxtype.Unit.X-Restart-Triggers = [
      "${osdThemeManifest}"
      "${quickshellDir}"
    ];
  };
}
