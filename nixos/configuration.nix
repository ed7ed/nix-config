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
  theme = config.ui.theme;
  hostPath = ./${hostName};
  hostImports = map (name: hostPath + "/${name}") (
    builtins.filter (lib.hasSuffix ".nix") (builtins.attrNames (builtins.readDir hostPath))
  );
in

{
  imports = builtins.attrValues outputs.nixosModules ++ hostImports;

  nixpkgs = {
    overlays = [
      outputs.overlays.additions
      outputs.overlays.modifications
    ];
  };

  nix = {
    settings = {
      # Enable flakes and new 'nix' command
      experimental-features = [ "nix-command flakes" ];
    };
  };

  environment.systemPackages = with pkgs; [
    automake
    clang-tools
    cmake
    coreutils-full
    curl
    fastfetch
    fd
    fzf
    gettext
    git
    gnat
    gnumake
    home-manager
    impala
    inetutils
    iwd
    lf
    lshw
    lsof
    man-pages
    man-pages-posix
    neovim
    nmap
    openssl
    p7zip
    pkg-config
    python3
    ripgrep
    rsync
    tmux
    tree-sitter
    unzip
    usbutils
    wget
    zip
  ];

  profiles = {
    boot.enable = true;
    login = {
      enable = true;
      user = userName;
    };
    vpn.wireguard-client.enable = true;
  };

  users.users.${userName} = {
    isNormalUser = true;
    extraGroups = [
      "audio"
      "docker"
      "input"
      "libvirtd"
      "lp"
      "lpadmin"
      "networkmanager"
      "plugdev"
      "postgres"
      "power"
      "storage"
      "video"
      "wheel"
      "wireshark"
    ];
    shell = pkgs.zsh;
  };

  boot = {
    kernelPackages = pkgs.linuxPackages_latest;
    loader = {
      systemd-boot.enable = true;
      efi.canTouchEfiVariables = true;
      systemd-boot.consoleMode = "max";
    };
    plymouth = {
      enable = true;
      theme = "nixos";
      themePackages = [
        (inputs.nixos-plymouth-theme.packages.${pkgs.stdenv.hostPlatform.system}.default.override {
        })
      ];
    };
  };

  networking.hostName = hostName;

  time.timeZone = "Europe/Kyiv";

  i18n.defaultLocale = "en_US.UTF-8";

  i18n.extraLocaleSettings = {
    LANGUAGE = "en_US.UTF-8";
    LC_ALL = "en_US.UTF-8";
    LC_ADDRESS = "en_US.UTF-8";
    LC_IDENTIFICATION = "en_US.UTF-8";
    LC_MEASUREMENT = "en_US.UTF-8";
    LC_MONETARY = "en_US.UTF-8";
    LC_NAME = "en_US.UTF-8";
    LC_NUMERIC = "en_US.UTF-8";
    LC_PAPER = "en_US.UTF-8";
    LC_TELEPHONE = "en_US.UTF-8";
    LC_TIME = "en_US.UTF-8";
  };

  hardware.bluetooth = {
    enable = true;
    powerOnBoot = true;
  };

  # Enable printing.
  services.printing.enable = true;
  services.avahi = {
    enable = true;
    nssmdns4 = true;
    openFirewall = true;
  };

  # Enable sound with pipewire.
  services.pulseaudio.enable = false;
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
    wireplumber.enable = true;
  };

  programs.gnupg.agent = {
    enable = true;
    enableSSHSupport = true;
  };

  networking.wireless.iwd.enable = true;
  networking.wireless.iwd.settings = {
    Network = {
      EnableIPv6 = true;
    };
    Settings = {
      AutoConnect = true;
    };
  };

  programs.wireshark = {
    enable = true;
    package = pkgs.wireshark;
  };

  programs.zsh.enable = true;

  virtualisation.docker.enable = true;
  programs.virt-manager.enable = true;
  users.groups.libvirtd.members = [ userName ];
  virtualisation.libvirtd.enable = true;
  virtualisation.spiceUSBRedirection.enable = true;

  documentation = {
    man = {
      enable = true;
      cache.enable = true;
    };
    info.enable = true;
    doc.enable = true;
    dev.enable = true;
    nixos.enable = true;
  };

  security.sudo.wheelNeedsPassword = false;

  programs.hyprland = {
    enable = true;
    withUWSM = true; # recommended for most users
    xwayland.enable = true; # xwayland can be disabled.
  };

  xdg.portal = {
    enable = true;
    extraPortals = with pkgs; [
      xdg-desktop-portal-hyprland
      xdg-desktop-portal-gtk
    ];
    config.common = {
      default = [
        "gtk"
      ];
      "org.freedesktop.impl.portal.ScreenCast" = [ "hyprland" ];
      "org.freedesktop.impl.portal.Screenshot" = [ "hyprland" ];
    };
  };

  services.logind.settings.Login = {
    HandleLidSwitch = "suspend-then-hibernate";
    HandleLidSwitchExternalPower = "suspend-then-hibernate";
    HandleLidSwitchDocked = "ignore";
  };

  systemd.sleep.settings = {
    Sleep = {
      HibernateDelaySec = "15min";
    };
  };

  hardware.graphics = {
    enable = true;
    package = pkgs.mesa;

    enable32Bit = true;
    package32 = pkgs.pkgsi686Linux.mesa;
  };

  # Required by home-manager wayland.windowManager.sway.
  security.polkit.enable = true;
  security.polkit.extraConfig = ''
    polkit.addRule(function(action, subject) {
      if (subject.isInGroup("wheel") && subject.local && subject.active) {
        return polkit.Result.YES;
      }
    });
  '';

  # Required by xdg-portal.
  programs.dconf.enable = true;

  # Required by nautilus.
  services.gvfs.enable = true;

  services.gnome.gnome-keyring.enable = true;
  services.dbus.enable = true;
  services.upower.enable = true;
  services.udisks2.enable = true;

  # Keep an unencrypted default keyring (luks is the encryption boundary) and
  # disable pam_gnome_keyring so pam logins/unlocks never auto-create an
  # encrypted login.keyring that prompts after autologin.
  security.pam.services = {
    hyprlock = { };
    login.enableGnomeKeyring = lib.mkForce false;
  };

  services.postgresql = {
    enable = true;
    package = pkgs.postgresql_18;

    identMap = ''
      dev_map ${userName} postgres
      dev_map postgres postgres
      dev_map /^(.*)$/ \1
    '';

    authentication = lib.mkOverride 10 ''
      local all all              peer map=dev_map
      host  all all 127.0.0.1/32 scram-sha-256
      host  all all ::1/128      scram-sha-256
    '';
  };

  programs.nix-ld.enable = true;

  # Required by `nautilus` to process networking capabilities.
  services.gnome.glib-networking.enable = true;

  # Autochange chromium theme.
  environment.etc = {
    "chromium/policies/managed/color.json" = {
      text = ''
        {"BrowserThemeColor": "#${theme.background}", "BrowserColorScheme": "device"}
      '';
    };
  };

  # Expose elixir compiler source path (/build/source) for elixir-ls stdlib navigation.
  systemd.tmpfiles.rules = [
    "L+ /build/source - - - - ${pkgs.beam29.elixir.src}"
  ];

  # https://nixos.wiki/wiki/FAQ/When_do_I_update_stateVersion
  system.stateVersion = "26.05";
}
