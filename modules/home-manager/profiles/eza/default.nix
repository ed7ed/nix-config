{ lib, config, ... }:

let
  cfg = config.profiles.eza;
in

{
  options.profiles.eza = {
    enable = lib.mkEnableOption "Enable eza settings";
  };

  config = lib.mkIf cfg.enable {
    programs.eza = {
      enable = true;
      extraOptions = [
        "--group-directories-first"
        "--header"
      ];
      icons = "auto";
    };
  };
}
