{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.profiles.login;
  theme = config.ui.theme;
  plymouthTheme = inputs.nixos-plymouth-theme.packages.${pkgs.stdenv.hostPlatform.system}.default;

  # Set session type and desktop before pam_systemd registers the session with
  # logind so greetd sessions register as wayland instead of tty.
  loginSessionEnv = pkgs.writeText "login-session.env" ''
    XDG_SESSION_TYPE DEFAULT=wayland
    XDG_SESSION_DESKTOP DEFAULT=Hyprland
  '';

  greeterWaitDrm = pkgs.writeShellApplication {
    name = "greeter-wait-drm";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.systemd
    ];
    text = builtins.readFile ./wait-drm.sh;
  };

  # Desktop session launched by greetd autologin and the quickshell greeter.
  # -g -1 skips waiting for graphical.target in uwsm (omarchy 4.6).
  greeterSession = pkgs.writeShellApplication {
    name = "greeter-login-session";
    runtimeInputs = [
      pkgs.bash
      pkgs.systemd
      pkgs.uwsm
    ];
    text = # bash
      ''
        exec systemd-cat --identifier=login-session bash -l -c 'exec uwsm start -g -1 -e -D Hyprland hyprland.desktop'
      '';
  };

  greeter = pkgs.greetd-nixos.override {
    scale = config.ui.scale;
    sessionCommand = lib.getExe greeterSession;
    inherit (cfg) compositorCommand logo;
  };
in

{
  options.profiles.login = {
    enable = lib.mkEnableOption "Enable greetd + quickshell login screen styled after nixos-plymouth-theme";

    user = lib.mkOption {
      type = lib.types.str;
      description = "Primary user for autologin and the login screen.";
    };

    autologin = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Auto-login on initial boot (when luks is the auth boundary).";
    };

    logo = lib.mkOption {
      type = lib.types.path;
      default = "${plymouthTheme}/share/plymouth/themes/nixos/logo.png";
      description = "Logo png displayed on the login screen (matches plymouth by default).";
    };

    compositorCommand = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = ''cage -s -- quickshell --path "$GREETER_UI_DIR/greeter.qml"'';
      description = ''
        Optional shell command used by greetd-nixos to launch the wayland
        compositor and quickshell greeter. When null (default), greetd-nixos
        bundles and launches minimal hyprland with greeter.lua.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    services.displayManager.defaultSession = lib.mkDefault "hyprland-uwsm";

    # Stable symlink refreshed on nixos-rebuild switch so the running greetd
    # daemon (restartIfChanged = false) picks up theme and greeter updates on
    # logout without terminating the active graphical session.
    environment.etc."greetd/greeter".source = lib.getExe greeter;

    services.greetd = {
      enable = true;

      settings = {
        default_session = {
          command = "/etc/greetd/greeter ${cfg.user}";
          user = "greeter";
        };
      }
      // lib.optionalAttrs cfg.autologin {
        initial_session = {
          command = "${lib.getExe greeterSession}";
          inherit (cfg) user;
        };
      };
    };

    systemd.services.greetd.serviceConfig = {
      # Avoid Type=idle's 5s startup delay while background boot units finish.
      Type = lib.mkForce "simple";
      ExecStartPre = [ "-${lib.getExe greeterWaitDrm}" ];
    };

    security.pam.services.greetd = {
      rules.session.wayland-env = {
        order = 10000;
        control = "required";
        modulePath = "${pkgs.pam}/lib/security/pam_env.so";
        args = [
          "conffile=${loginSessionEnv}"
          "readenv=0"
        ];
      };
    };
  };
}
