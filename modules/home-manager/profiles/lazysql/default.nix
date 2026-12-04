{
  config,
  lib,
  ...
}:

let
  cfg = config.profiles.lazysql;
in

{
  options.profiles.lazysql = {
    enable = lib.mkEnableOption "Enable lazysql tui";
  };

  config = lib.mkIf cfg.enable {
    programs.lazysql = {
      enable = true;
    };
  };
}
