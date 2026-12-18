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

  envNames = lib.concatStringsSep " " (lib.attrNames config.home.sessionVariables);

  activationVars = lib.removeAttrs config.home.sessionVariables [ "PATH" ];
  activationEnvNames = lib.concatStringsSep " " (lib.attrNames activationVars);
  activationEnvExports = lib.concatStringsSep "\n" (
    lib.mapAttrsToList (n: v: ''export ${n}="${toString v}"'') activationVars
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
      walkerArgs = "--width 644 --maxheight 300 --minheight 300";
      clipboardMenu = "${lib.getExe pkgs.walker} ${walkerArgs} -m clipboard";
      appMenu = "${lib.getExe pkgs.walker} ${walkerArgs}";
      term = "${pkgs.wm-tools}/bin/wm-terminal";
      osdclient = "${pkgs.swayosd}/bin/swayosd-client --monitor \"$(${pkgs.wm-tools}/bin/wm-monitor-focused)\"";
      tmux = "${lib.getExe pkgs.tmux}";
    in
    {
      enable = true;
      configType = "hyprlang";
      systemd.enable = false;

      settings = {
        source = [
          "${config.xdg.configHome}/hypr/static.conf"
        ];

        env = [
          "GDK_SCALE,${toString config.host.gdkScale}"
        ]
        ++ lib.mapAttrsToList (n: v: "${n},${toString v}") config.home.sessionVariables;

        monitor = [ ",preferred,auto,${toString scale}" ];
        general."col.active_border" = "rgb(${colors.accent})";
        group."col.border_active" = "rgb(${colors.accent})";

        exec-once = [
          "${lib.getExe syncSessionEnv} ${envNames}"
        ];

        bindd = [
          "SUPER CTRL, V, Clipboard manager, exec, uwsm-app -- ${clipboardMenu}"
          "SUPER, SPACE, Launch apps, exec, ${appMenu}"
          "SUPER SHIFT, COMMA, Dismiss all notifications, exec, ${pkgs.wm-tools}/bin/wm-toggle-notification-silencing"
          ", PRINT, Screenshot, exec, ${lib.getExe config.profiles.screenshot.package}"
          "ALT SHIFT, SPACE, Toggle recording, exec, ${lib.getExe config.profiles.recorder.package} toggle"
          "SUPER ALT, SPACE, Speak text, exec, ${lib.getExe config.profiles.linguist-shell.package} --speech"
          "SUPER CTRL, SPACE, Check spelling, exec, ${lib.getExe config.profiles.linguist-shell.package}"
          "SUPER CTRL ALT, SPACE, Translate text, exec, ${lib.getExe config.profiles.linguist-shell.package} --translate"
          "SUPER, RETURN, Terminal, exec, ${term}"
          "SUPER ALT, RETURN, Tmux, exec, ${term} -e sh -c \"${tmux} has-session -t default 2>/dev/null || (${tmux} new-session -d -s work); exec ${tmux} new-session -A -s default\""
          "SUPER CTRL, M, System Monitor, exec, ${pkgs.wm-tools}/bin/wm-launch-about"
          "SUPER SHIFT, M, Music, exec, ${pkgs.gtk3}/bin/gtk-launch youtubemusic-web"
          "SUPER SHIFT, G, WhatsApp, exec, ${pkgs.gtk3}/bin/gtk-launch whatsapp-web"
          "SUPER SHIFT, SLASH, Passwords, exec, ${pkgs.walker-tools}/bin/walker-creds-clipboard '${walkerArgs}' ${config.profiles.identity.creds}"
          "SUPER SHIFT, U, Bookmarks, exec, ${pkgs.walker-tools}/bin/walker-bookmarks-picker '${walkerArgs}' ${config.profiles.identity.bookmarks}"
          "SUPER SHIFT, A, Gemini, exec, ${pkgs.gtk3}/bin/gtk-launch gemini-web"
          "SUPER SHIFT, Y, YouTube, exec, ${pkgs.gtk3}/bin/gtk-launch youtube-web"
        ]
        ++ lib.optionals (hostName == "woobark") [
          # BUG: used in conjunction with keyd daemon to bypass the copilot key issue.
          ", F24, Switch Keyboard Layout, exec, hyprctl switchxkblayout keyd-virtual-keyboard next"
        ];

        bindeld = [
          ",XF86AudioRaiseVolume, Volume up, exec, ${osdclient} --output-volume raise"
          ",XF86AudioLowerVolume, Volume down, exec, ${osdclient} --output-volume lower"
          ",XF86AudioMute, Mute, exec, ${osdclient} --output-volume mute-toggle"
          ",XF86AudioMicMute, Mute microphone, exec, ${osdclient} --input-volume mute-toggle"
          ",XF86MonBrightnessUp, Brightness up, exec, ${osdclient} --brightness raise"
          ",XF86MonBrightnessDown, Brightness down, exec, ${osdclient} --brightness lower"
          ",XF86KbdBrightnessUp, Keyboard brightness up, exec, ${osdclient} --brightness raise --device \"*kbd_backlight\""
          ",XF86KbdBrightnessDown, Keyboard brightness down, exec, ${osdclient} --brightness lower --device \"*kbd_backlight\""
        ];

        bindld = [
          ", XF86AudioNext, Next track, exec, ${osdclient} --playerctl next"
          ", XF86AudioPause, Pause, exec, ${osdclient} --playerctl play-pause"
          ", XF86AudioPlay, Play, exec, ${osdclient} --playerctl play-pause"
          ", XF86AudioPrev, Previous track, exec, ${osdclient} --playerctl previous"
        ];
      };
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
          path = "${toString wallpaper}";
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
        after_sleep_cmd = "sleep 1 && hyprctl dispatch dpms on";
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
          on-timeout = "hyprctl dispatch dpms off";
          on-resume = "hyprctl dispatch dpms on && { brightnessctl -r || true; }";
        }
      ];
    };
  };

  xdg.configFile = {
    "hypr/static.conf".source = ./hypr/static.conf;

    # Do not ask for screensharing permission everytime.
    "hypr/xdph.conf".text = ''
      screencopy {
          allow_token_by_default = true
      }
    '';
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
  home.stateVersion = "26.05";
}
