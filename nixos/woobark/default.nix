{ pkgs, ... }:

{
  host = {
    chassis = "laptop";
    scale = 1.6;
  };

  profiles = {
    ollama = {
      enable = true;
      offline = false;
    };
  };

  hardware.graphics = {
    enable = true;
    package = pkgs.mesa;

    enable32Bit = true;
    package32 = pkgs.pkgsi686Linux.mesa;
  };

  services.keyd = {
    enable = true;
    keyboards = {
      default = {
        ids = [ "*" ];
        settings = {
          main = {
            "leftshift+leftmeta+f23" = "leftcontrol";
          };
          shift = {
            leftshift = "f24";
            rightshift = "f24";
          };
        };
      };
    };
  };
}
