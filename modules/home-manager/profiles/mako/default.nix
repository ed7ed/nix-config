{ lib, config, ... }:

let
  cfg = config.profiles.mako;
  cfgTheme = config.ui.theme;
in

{
  options.profiles.mako = {
    enable = lib.mkEnableOption "Enable mako settings";
  };

  config = lib.mkIf cfg.enable {
    services.mako = {
      enable = true;
      settings = {
        text-color = "#${cfgTheme.foreground}";
        border-color = "#${cfgTheme.accent}";
        background-color = "#${cfgTheme.background}";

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
