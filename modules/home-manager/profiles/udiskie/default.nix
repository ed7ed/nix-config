{ lib, config, ... }:

let
  cfg = config.profiles.udiskie;
in

{
  options.profiles.udiskie = {
    enable = lib.mkEnableOption "Enable udiskie settings";
  };

  config = lib.mkIf cfg.enable {
    services.udiskie = {
      enable = true;
      tray = "auto";
    };
  };
}
