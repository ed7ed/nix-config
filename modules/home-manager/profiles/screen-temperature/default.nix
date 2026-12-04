{ lib, config, ... }:

let
  cfg = config.profiles.screen-temperature;
  hasCoords = cfg.latitude != null && cfg.longitude != null;
in

{
  options.profiles.screen-temperature = {
    enable = lib.mkEnableOption "Enable screen-temperature settings";

    latitude = lib.mkOption {
      type = lib.types.nullOr lib.types.number;
      default = null;
      description = "Geographic latitude for sunrise/sunset calculation.";
    };

    longitude = lib.mkOption {
      type = lib.types.nullOr lib.types.number;
      default = null;
      description = "Geographic longitude for sunrise/sunset calculation.";
    };
  };

  config = lib.mkIf cfg.enable {
    services.wlsunset = {
      enable = true;

      temperature = {
        day = 6500;
        night = 2500;
      };
    }
    // (
      if hasCoords then
        {
          inherit (cfg) latitude longitude;
        }
      else
        {
          sunrise = "07:00";
          sunset = "19:00";
        }
    );
  };
}
