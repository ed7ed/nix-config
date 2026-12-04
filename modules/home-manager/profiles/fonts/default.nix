{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.profiles.fonts;
in

{
  options.profiles.fonts = {
    enable = lib.mkEnableOption "Enable font settings";
  };

  options.profiles.fonts.mono = {
    package = lib.mkOption {
      type = lib.types.package;
      description = "Monospaced package.";
      default = pkgs.nerd-fonts.caskaydia-mono;
    };

    name = lib.mkOption {
      type = lib.types.str;
      description = "Monospaced font name.";
      default = "CaskaydiaMono Nerd Font";
    };
  };

  config = lib.mkIf cfg.enable {
    xdg.configFile."fontconfig/conf.d/99-custom-aliases.conf".source = ./99-custom-aliases.conf;

    nixpkgs.allowedUnfree = [
      "corefonts"
      "symbola"
    ];

    home.packages = with pkgs; [
      cfg.mono.package
      corefonts
      liberation_ttf
      noto-fonts
      noto-fonts-color-emoji
      symbola # fallback font for doom emacs
    ];

    fonts.fontconfig = {
      enable = true;
      antialiasing = true;
      hinting = "slight";

      defaultFonts = {
        sansSerif = [ "Liberation Sans" ];
        serif = [ "Liberation Serif" ];
        monospace = [ cfg.mono.name ];
        emoji = [ "Noto Color Emoji" ];
      };
    };
  };
}
