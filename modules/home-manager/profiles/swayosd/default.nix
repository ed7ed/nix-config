{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.profiles.swayosd;
  monoFont = config.profiles.fonts.mono;
  theme = config.ui.theme;

  themeCss = pkgs.writeText "theme.css" ''
    @define-color background-color #${theme.background};
    @define-color border-color #${theme.foreground};
    @define-color label #${theme.foreground};
    @define-color image #${theme.foreground};
    @define-color progress #${theme.accent};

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
