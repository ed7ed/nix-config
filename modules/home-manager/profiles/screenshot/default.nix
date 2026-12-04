{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.profiles.screenshot;
in

{
  options.profiles.screenshot = {
    enable = lib.mkEnableOption "Enable screenshot settings";
  };

  options.profiles.screenshot.package = lib.mkOption {
    description = "Screenshot package.";
    type = lib.types.package;

    default = pkgs.writeShellScriptBin "wm-screenshot" ''
      exec ${lib.getExe pkgs.grimblast} --freeze save area - | ${lib.getExe pkgs.satty} --filename -
    '';
  };

  config = lib.mkIf cfg.enable {
    home.packages = with pkgs; [
      grim
      satty
      slurp
    ];

    programs.satty = {
      enable = true;

      settings = {
        general = {
          initial-tool = "brush";
          output-filename = "~/Pictures/screenshot-%Y-%m-%d_%H:%M:%S.png";
        };
      };
    };
  };
}
