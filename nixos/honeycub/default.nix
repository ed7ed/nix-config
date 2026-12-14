{ pkgs, ... }:

{
  host.scale = 1.6;

  hardware.graphics = {
    enable = true;
    package = pkgs.mesa;

    enable32Bit = true;
    package32 = pkgs.pkgsi686Linux.mesa;
  };

}
