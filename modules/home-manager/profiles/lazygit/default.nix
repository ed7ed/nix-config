{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.profiles.lazygit;
in

{
  options.profiles.lazygit = {
    enable = lib.mkEnableOption "Enable git tui";
  };

  config = lib.mkIf cfg.enable {
    xdg.configFile."lazygit/config.yml".source = ./config.yml;

    home.packages = with pkgs; [
      lazygit
    ];
  };
}
