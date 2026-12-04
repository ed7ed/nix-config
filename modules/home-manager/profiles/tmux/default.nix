{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.profiles.tmux;

  tmuxTogglePane = pkgs.writeShellApplication {
    name = "tmux-toggle-pane";

    runtimeInputs = [
      pkgs.tmux
      pkgs.gnugrep
      pkgs.gawk
      pkgs.lazygit
    ];

    text = builtins.readFile ./tmux-toggle-pane.sh;
  };
in

{
  options.profiles.tmux = {
    enable = lib.mkEnableOption "Enable tmux configuration.";
  };

  config = lib.mkIf cfg.enable {
    programs.tmux = {
      enable = true;
      extraConfig = builtins.readFile ./tmux.conf;
    };

    home.packages = with pkgs; [
      tmuxTogglePane
      lf
    ];
  };
}
