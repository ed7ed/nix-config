{
  lib,
  config,
  pkgs,
  ...
}:

let
  cfg = config.profiles.mimetypes;
in

{
  options.profiles.mimetypes = {
    enable = lib.mkEnableOption "Enable mimetypes settings.";
  };

  config = lib.mkIf cfg.enable {
    home.sessionVariables = {
      OPENER = "${pkgs.xdg-utils}/bin/xdg-open";
    };

    xdg.mimeApps = {
      enable = true;

      defaultApplications = {
        "inode/directory" = lib.mkDefault [ "org.gnome.Nautilus.desktop" ];
        "application/pdf" = [ "org.gnome.Evince.desktop" ];

        "image/bmp" = [ "imv.desktop" ];
        "image/gif" = [ "imv.desktop" ];
        "image/jpeg" = [ "imv.desktop" ];
        "image/png" = [ "imv.desktop" ];
        "image/svg+xml" = [ "imv.desktop" ];
        "image/tiff" = [ "imv.desktop" ];
        "image/webp" = [ "imv.desktop" ];

        "video/mp4" = [ "mpv.desktop" ];
        "video/x-msvideo" = [ "mpv.desktop" ];
        "video/x-matroska" = [ "mpv.desktop" ];
        "video/x-flv" = [ "mpv.desktop" ];
        "video/x-ms-wmv" = [ "mpv.desktop" ];
        "video/mpeg" = [ "mpv.desktop" ];
        "video/ogg" = [ "mpv.desktop" ];
        "video/webm" = [ "mpv.desktop" ];
        "video/quicktime" = [ "mpv.desktop" ];
        "video/3gpp" = [ "mpv.desktop" ];
        "video/3gpp2" = [ "mpv.desktop" ];
        "video/x-ms-asf" = [ "mpv.desktop" ];
        "video/x-ogm+ogg" = [ "mpv.desktop" ];
        "video/x-theora+ogg" = [ "mpv.desktop" ];
        "application/ogg" = [ "mpv.desktop" ];

        "x-scheme-handler/msteams" = [ "teams-for-linux.desktop" ];

        "x-scheme-handler/tg" = [ "org.telegram.desktop.desktop" ];
        "x-scheme-handler/tonsite" = [ "org.telegram.desktop.desktop" ];

        "x-scheme-handler/viber" = [ "viber.desktop" ];
      };
    };
  };
}
