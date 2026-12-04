{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.profiles.browser;
in

{
  options.profiles.browser = {
    enable = lib.mkEnableOption "Enable browser settings";
  };

  config = lib.mkIf cfg.enable {
    home.sessionVariables = {
      BROWSER = "${pkgs.wm-tools}/bin/wm-browser";
    };

    home.packages = with pkgs; [ wm-tools ];

    xdg = {
      configFile."chromium-flags.conf".text = ''
        --ozone-platform=wayland
        --ozone-platform-hint=wayland
        --enable-features=TouchpadOverscrollHistoryNavigation
      '';

      desktopEntries.chromium-browser = {
        name = "Chromium";
        exec = "${pkgs.wm-tools}/bin/wm-browser %U";
        icon = "${pkgs.chromium}/share/icons/hicolor/256x256/apps/chromium.png";
        terminal = false;
        type = "Application";
        categories = [
          "Network"
          "WebBrowser"
        ];
        mimeType = [
          "text/html"
          "x-scheme-handler/about"
          "x-scheme-handler/http"
          "x-scheme-handler/https"
          "x-scheme-handler/unknown"
        ];
      };

      mimeApps = {
        enable = true;

        defaultApplications = {
          "x-scheme-handler/about" = lib.mkForce [ "chromium-browser.desktop" ];
          "x-scheme-handler/http" = lib.mkForce [ "chromium-browser.desktop" ];
          "x-scheme-handler/https" = lib.mkForce [ "chromium-browser.desktop" ];
          "x-scheme-handler/unknown" = lib.mkForce [ "chromium-browser.desktop" ];
          "text/html" = lib.mkForce [ "chromium-browser.desktop" ];
        };
      };
    };
  };
}
