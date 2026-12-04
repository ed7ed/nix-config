{ lib, config, ... }:

let
  cfg = config.profiles.email;
in

{
  options.profiles.email = {
    enable = lib.mkEnableOption "Enable email configuration";
  };

  config = lib.mkIf cfg.enable {
    xdg.mimeApps = {
      enable = true;
      defaultApplications = {
        "x-scheme-handler/mailto" = [ "thunderbird.desktop" ];
        "x-scheme-handler/net.thunderbird" = [ "thunderbird.desktop" ];
        "message/rfc822" = [ "thunderbird.desktop" ];
      };
    };

    programs.thunderbird = {
      enable = true;
      profiles.default = {
        isDefault = true;
        settings = {
          "mail.shell.checkDefaultClient" = false;
        };
      };
    };
  };
}
