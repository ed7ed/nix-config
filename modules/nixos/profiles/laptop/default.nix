{
  config,
  lib,
  ...
}:

let
  cfg = config.profiles.laptop;
in

{
  options.profiles.laptop = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = config.host.chassis == "laptop";
      description = "Whether to enable laptop power and lid switch management.";
    };
  };

  config = lib.mkIf cfg.enable {
    services.logind.settings.Login = {
      HandleLidSwitch = "suspend";
      HandleLidSwitchExternalPower = "suspend";
      HandleLidSwitchDocked = "ignore";
      LidSwitchIgnoreInhibited = "yes";
    };
  };
}
