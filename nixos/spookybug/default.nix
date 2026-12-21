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

  # Fix the flickering plymouth issue. Enable early KMS so Plymouth attaches directly to nvidia-drm
  # at native resolution instead of starting on simpledrm and redrawing on handoff.
  boot = {
    initrd.kernelModules = [
      "nvidia"
      "nvidia_modeset"
      "nvidia_drm"
    ];
    kernelParams = [ "plymouth.use-simpledrm=0" ];
  };

  hardware.nvidia = {
    modesetting.enable = true;
    powerManagement.enable = true;
    open = true;
    nvidiaSettings = true;
    package = config.boot.kernelPackages.nvidiaPackages.stable;
  };
}
