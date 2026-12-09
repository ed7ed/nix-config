{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.profiles.swayosd;
  colors = config.theme.colors;
  monoFont = config.profiles.fonts.mono;

  themeCss = pkgs.writeText "theme.css" ''
    @define-color background-color #${colors.background};
    @define-color border-color #${colors.foreground};
    @define-color label #${colors.foreground};
    @define-color image #${colors.foreground};
    @define-color progress #${colors.accent};

    label {
      font-family: '${monoFont.name}';
    }
  '';

  styleDir = pkgs.runCommand "swayosd-style" { } ''
    mkdir -p "$out"
    cp ${./style.css} "$out/style.css"
    cp ${themeCss} "$out/theme.css"
  '';
in

{
  options.profiles.swayosd = {
    enable = lib.mkEnableOption "Enable swayosd settings";
  };

  config = lib.mkIf cfg.enable {
    services.swayosd = {
      enable = true;
      stylePath = "${styleDir}/style.css";
    };
  };
}
