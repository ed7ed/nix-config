{ config, pkgs, ... }:

{
  host = {
    gpu = "nvidia";
    scale = 1.6;
  };

  profiles = {
    ollama = {
      enable = true;
      offline = false;
    };
  };

  nixpkgs.allowedUnfree = [
    "nvidia-settings"
    "nvidia-x11"
  ];

  hardware.graphics = {
    enable = true;
    enable32Bit = true;
    extraPackages = with pkgs; [
      nvidia-vaapi-driver
    ];
  };

  services.xserver.videoDrivers = [ "nvidia" ];

  hardware.nvidia = {
    modesetting.enable = true;
    powerManagement.enable = true;
    open = true;
    nvidiaSettings = true;
    package = config.boot.kernelPackages.nvidiaPackages.stable;
  };
}
