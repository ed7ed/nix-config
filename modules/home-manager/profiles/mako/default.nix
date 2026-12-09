{ lib, config, ... }:

let
  cfg = config.profiles.mako;
  colors = config.theme.colors;
in

{
  options.profiles.mako = {
    enable = lib.mkEnableOption "Enable mako settings";
  };

  config = lib.mkIf cfg.enable {
    services.mako = {
      enable = true;
      settings = {
        text-color = "#${colors.foreground}";
        border-color = "#${colors.accent}";
        background-color = "#${colors.background}";

        anchor = "top-right";
        group-by = "app-name,summary,body";
        default-timeout = 5000;
        width = 420;
        outer-margin = 20;
        padding = "10,15";
        border-size = 2;
        max-icon-size = 32;
        font = "sans-serif 14px";

        "urgency=critical" = {
          default-timeout = 0;
          layer = "overlay";
        };
      };
    };

  };
}
