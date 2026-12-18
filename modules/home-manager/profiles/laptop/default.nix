{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.profiles.laptop;
  lidMonitorConf = "${config.xdg.configHome}/hypr/lid_monitor.lua";
  scale = config.host.scale;
  lidHandler = "${pkgs.wm-tools}/bin/wm-lid-handler";
  toLua = lib.generators.toLua { };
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
    wayland.windowManager.hyprland.extraConfig = lib.mkAfter ''
      -- Laptop lid switch and internal display state.
      do
        local lid_config = loadfile(${toLua lidMonitorConf})
        if lid_config then
          lid_config()
        end
      end

      hl.bind(
        "switch:on:Lid Switch",
        hl.dsp.exec_cmd(${toLua "${lidHandler} \"${lidMonitorConf}\" close"}),
        { locked = true, description = "Sleep or disable internal display on lid close" }
      )
      hl.bind(
        "switch:off:Lid Switch",
        hl.dsp.exec_cmd(${toLua "${lidHandler} \"${lidMonitorConf}\" open ${toString scale}"}),
        { locked = true, description = "Enable internal display on lid open" }
      )
    '';

    home.activation.hyprlandLidState = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      $DRY_RUN_CMD ${lidHandler} "${lidMonitorConf}" init ${toString scale}
    '';
  };
}
