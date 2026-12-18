{
  config,
  hostName,
  inputs,
  lib,
  outputs,
  pkgs,
  userName,
  ...
}:

let
  colors = config.theme.colors;
  monoFont = config.profiles.fonts.mono;
  scale = config.host.scale;
  wallpaper = config.theme.wallpaper;

  syncSessionEnv = pkgs.writeShellApplication {
    name = "hypr-sync-session-env";
    runtimeInputs = [ pkgs.systemd ];
    text = builtins.readFile ./hypr/sync-session-env.sh;
  };

  # hl.env() sets raw environment values without shell expansion, so exclude
  # PATH and shell-expanded sessionVariables (e.g., Home Manager's TMUX_TMPDIR).
  isShellExpanded = v: lib.hasInfix "$(" (toString v) || lib.hasInfix "\${" (toString v);

  hyprSessionVars = lib.filterAttrs (
    n: v: n != "PATH" && !isShellExpanded v
  ) config.home.sessionVariables;

  hyprExtraEnv = {
    GDK_SCALE = toString config.host.gdkScale;
  }
  // lib.optionalAttrs (config.host.gpu == "nvidia") {
    GSK_RENDERER = "gl";
    NVD_BACKEND = "direct";
    LIBVA_DRIVER_NAME = "nvidia";
    __GLX_VENDOR_LIBRARY_NAME = "nvidia";
  };

  hyprEnv = lib.mapAttrs (_: toString) hyprSessionVars // hyprExtraEnv;
  envNames = lib.concatStringsSep " " (lib.attrNames hyprEnv);

  activationVars = lib.removeAttrs config.home.sessionVariables [ "PATH" ] // hyprExtraEnv;
  activationEnvNames = lib.concatStringsSep " " (lib.attrNames activationVars);
  activationEnvExports = lib.concatStringsSep "\n" (
    lib.mapAttrsToList (
      n: v:
      if isShellExpanded v then
        ''export ${n}="${toString v}"''
      else
        "export ${n}=${lib.escapeShellArg (toString v)}"
    ) activationVars
  );

in

{
  imports = builtins.attrValues outputs.homeManagerModules;

  nixpkgs = {
    overlays = [
      outputs.overlays.additions
      outputs.overlays.modifications
      inputs.obscure.overlays.default
    ];
  };

  home = {
    username = userName;
    homeDirectory = "/home/${userName}";
  };

  nixpkgs.allowedUnfree = [
    "discord"
    "discord-unwrapped"
    "slack"
    "viber"
  ];

  home.packages = with pkgs; [
    brightnessctl
    cliamp
    desktop-apps
    discord
    espeak # speach-module for speechd
    evince
    firefox
    foliate # awz3 books viewer
    fzf-tools
    gimp
    gnome-calculator
    hyprpicker
    imagemagick
    imv
    inkscape
    kdePackages.kdenlive # video editor
    libreoffice-stable
    mpv
    nautilus
    obs-studio # record camera and desktop
    qbittorrent
    slack
    speechd # speech-dispatcher for foliate
    swaybg
    teams-for-linux
    telegram-desktop
    viber
    walker-tools
    wl-clipboard
    wm-tools
    yt-dlp
  ];

  profiles = {
    browser.enable = true;
    btop.enable = true;
    dev.enable = true;
    email.enable = true;
    eza.enable = true;
    fonts.enable = true;
    fzf-search.enable = true;
    ghostty.enable = true;
    git.enable = true;
    lf.enable = true;
    linguist-shell = {
      enable = true;
      speak.command = lib.getExe config.profiles.tts.package;
      translate.language = "ukrainian";
      widget.autoClose = false;
      fontSize = 12;
    };
    mako.enable = true;
    mimetypes.enable = true;
    neovim.enable = true;
    recorder.enable = true;
    screen-temperature.enable = true;
    screenshot.enable = true;
    secrets.enable = true;
    shell.enable = true;
    swayosd.enable = true;
    theme.enable = true;
    tmux.enable = true;
    tts.enable = true;
    udiskie.enable = true;
    voxtype.enable = true;
    walker.enable = true;
    waybar.enable = true;
    zk.enable = true;
  };

  wayland.windowManager.hyprland =
    let
      hyprNixConfig = {
        accent = "rgb(${colors.accent})";
        background = "rgb(${colors.background})";
        inherit scale;
        keyd_f24_switch = hostName == "woobark";
        sync_session_env = "${lib.getExe syncSessionEnv} ${envNames}";
        env = hyprEnv;
        bins = {
          gtk_launch = "${pkgs.gtk3}/bin/gtk-launch";
          linguist = lib.getExe config.profiles.linguist-shell.package;
          recorder = lib.getExe config.profiles.recorder.package;
          screenshot = lib.getExe config.profiles.screenshot.package;
          swayosd_client = "${pkgs.swayosd}/bin/swayosd-client";
          tmux = lib.getExe pkgs.tmux;
          walker = lib.getExe pkgs.walker;
          walker_bookmarks = "${pkgs.walker-tools}/bin/walker-bookmarks-picker";
          walker_creds = "${pkgs.walker-tools}/bin/walker-creds-clipboard";
          wm_about = "${pkgs.wm-tools}/bin/wm-launch-about";
          wm_monitor_focused = "${pkgs.wm-tools}/bin/wm-monitor-focused";
          wm_terminal = "${pkgs.wm-tools}/bin/wm-terminal";
          wm_toggle_notifications = "${pkgs.wm-tools}/bin/wm-toggle-notification-silencing";
        };
        paths = {
          bookmarks = toString config.profiles.identity.bookmarks;
          creds = toString config.profiles.identity.creds;
        };
      };
    in
    {
      enable = true;
      configType = "lua";
      systemd.enable = false;

      # Do not ask for screensharing permission everytime.
      xdph.settings.screencopy.allow_token_by_default = true;

      extraConfig = ''
        local nix = ${lib.generators.toLua { } hyprNixConfig}

        ${builtins.readFile ./hypr/hyprland.lua}
      '';
    };

  programs.hyprlock = {
    enable = true;
    settings = {
      general = {
        ignore_empty_input = true;
      };

      background = [
        {
          monitor = "";
          color = "rgba(${lib.hexToRgb colors.background}, 1.0)";
          path = "${wallpaper}";
          blur_passes = 3;
        }
      ];

      animations = {
        enabled = false;
      };

      "input-field" = [
        {
          monitor = "";
          size = "650, 100";
          position = "0, 0";
          halign = "center";
          valign = "center";

          inner_color = "rgba(${lib.hexToRgb colors.background}, 0.8)";
          outer_color = "rgba(${lib.hexToRgb colors.foreground}, 1.0)";
          outline_thickness = 4;

          font_family = monoFont.name;
          font_color = "rgba(${lib.hexToRgb colors.foreground}, 1.0)";

          placeholder_text = "Enter Password";
          check_color = "rgba(${lib.hexToRgb colors.accent}, 1.0)";
          fail_text = "<i>$FAIL ($ATTEMPTS)</i>";

          rounding = 0;
          shadow_passes = 0;
          fade_on_empty = false;
        }
      ];

      auth = {
        "fingerprint:enabled" = false;
      };
    };
  };

  services.hypridle = {
    enable = true;
    settings = {
      general = {
        lock_cmd = "wm-system-lock";
        before_sleep_cmd = "loginctl lock-session";
        after_sleep_cmd = "sleep 1 && hyprctl dispatch 'hl.dsp.dpms({ action = \"on\" })'";
        inhibit_sleep = 3;
      };
      listener = [
        {
          timeout = 300;
          on-timeout = "pidof hyprlock || wm-launch-screensaver";
        }
        {
          timeout = 301;
          on-timeout = "loginctl lock-session";
        }
        {
          timeout = 530;
          on-timeout = "brightnessctl -sd '*::kbd_backlight' set 0 || true";
          on-resume = "brightnessctl -rd '*::kbd_backlight' || true";
        }
        {
          timeout = 530;
          on-timeout = "hyprctl dispatch 'hl.dsp.dpms({ action = \"off\" })'";
          on-resume = "hyprctl dispatch 'hl.dsp.dpms({ action = \"on\" })' && { brightnessctl -r || true; }";
        }
      ];
    };
  };

  systemd.user.services.swaybg = {
    Unit = {
      Description = "Swaybg wallpaper daemon";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };
    Service = {
      ExecStart = "${pkgs.swaybg}/bin/swaybg -i ${wallpaper} -m fill";
      Restart = "always";
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  home.activation.restartXdgPortals = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    ${activationEnvExports}
    $DRY_RUN_CMD ${lib.getExe syncSessionEnv} --require-graphical ${activationEnvNames}
  '';

  programs.home-manager.enable = true;
  systemd.user.startServices = "sd-switch";
  home.stateVersion = "27.05";
}
