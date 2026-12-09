{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.profiles.laptop;
  lidMonitorConf = "${config.xdg.configHome}/hypr/lid_monitor.conf";
  scale = config.host.scale;
in

{
  options.profiles.laptop = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = config.host.chassis == "laptop";
      description = "Whether to enable laptop lid switch and internal display management.";
    };
  };

  config = lib.mkIf cfg.enable {
    wayland.windowManager.hyprland.settings = {
      source = lib.mkAfter [ lidMonitorConf ];

      bindld = [
        ", switch:on:Lid Switch, Sleep or disable internal display on lid close, exec, ${pkgs.wm-tools}/bin/wm-lid-handler \"${lidMonitorConf}\" close"
        ", switch:off:Lid Switch, Enable internal display on lid open, exec, ${pkgs.wm-tools}/bin/wm-lid-handler \"${lidMonitorConf}\" open ${toString scale}"
      ];
    };

    home.activation.hyprlandLidState = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      $DRY_RUN_CMD ${pkgs.wm-tools}/bin/wm-lid-handler "${lidMonitorConf}" init ${toString scale}
    '';
  };
}
