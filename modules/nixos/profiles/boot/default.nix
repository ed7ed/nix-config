{
  config,
  lib,
  ...
}:

let
  cfg = config.profiles.boot;
in

{
  options.profiles.boot = {
    enable = lib.mkEnableOption "Enable fast, quiet omarchy-style boot and shutdown configuration";
  };

  config = lib.mkIf cfg.enable {
    boot.kernelParams = [
      "quiet"
      "splash"
      "loglevel=0"
      "systemd.show_status=false"
      "rd.udev.log_level=0"
      "vt.global_cursor_default=0"
      "systemd.tty.term.console=dumb"
    ];

    # Don't let dhcp / wi-fi association block network-online.target or graphical.target.
    networking.dhcpcd.wait = lib.mkDefault "background";

    # Socket-activate docker and cups so neither blocks boot or stays resident until needed.
    virtualisation.docker.enableOnBoot = lib.mkIf config.virtualisation.docker.enable (
      lib.mkDefault false
    );
    services.printing.startWhenNeeded = lib.mkIf config.services.printing.enable (lib.mkDefault true);

    systemd = {
      settings.Manager.DefaultTimeoutStopSec = "10s";

      # Raise the mount event burst limit so local filesystems and binfmt
      # registration aren't deferred during boot.
      managerEnvironment.SYSTEMD_DEFAULT_MOUNT_RATE_LIMIT_BURST = "30";

      # Bound user-session teardown cleanly while allowing stateful apps to flush.
      user.settings.Manager.DefaultTimeoutStopSec = "5s";

      services = {
        "user@".serviceConfig.TimeoutStopSec = "10s";
      }
      // lib.optionalAttrs config.services.postgresql.enable {
        postgresql.serviceConfig.TimeoutStopSec = "60s";
      }
      // lib.optionalAttrs config.virtualisation.docker.enable {
        docker.unitConfig.DefaultDependencies = false;
        docker.serviceConfig.TimeoutStopSec = "30s";
        containerd.serviceConfig.TimeoutStopSec = "30s";
      }
      // lib.optionalAttrs config.virtualisation.libvirtd.enable {
        libvirtd.serviceConfig.TimeoutStopSec = "30s";
      };
    };
  };
}
