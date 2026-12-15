{
  config,
  lib,
  ...
}:

{
  options.host = {
    chassis = lib.mkOption {
      description = "Physical form factor of the host machine.";
      type = lib.types.enum [
        "desktop"
        "laptop"
      ];
      default = "desktop";
    };

    gpu = lib.mkOption {
      description = "Preferred gpu vendor for hardware-accelerated workloads.";
      type = lib.types.nullOr (
        lib.types.enum [
          "amd"
          "intel"
          "nvidia"
        ]
      );
      default = null;
    };

    scale = lib.mkOption {
      description = "Display scale factor shared across hyprland, greetd, and toolkits.";
      type = lib.types.number;
      default = 1.0;
    };

    gdkScale = lib.mkOption {
      description = "Integer gdk scale factor for gtk and xwayland applications.";
      type = lib.types.ints.positive;
      default = if config.host.scale > 1.25 then 2 else 1;
    };
  };
}
