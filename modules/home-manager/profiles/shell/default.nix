{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.profiles.shell;
  nvimPkg = if config.profiles.neovim.enable then config.profiles.neovim.package else pkgs.neovim;
  nvimBin = lib.getExe nvimPkg;
in

{
  options.profiles.shell = {
    enable = lib.mkEnableOption "Enable shell profile";
  };

  config = lib.mkIf cfg.enable {
    home.packages = with pkgs; [
      nerd-fonts.symbols-only
    ];

    home.sessionVariables = {
      EDITOR = nvimBin;
      ELECTRON_OZONE_PLATFORM_HINT = "wayland";
      FZF_NOTES_DIRECTORY = config.profiles.identity.zettelkastenDir;
      GDK_BACKEND = "wayland,x11,*";
      MANPAGER = "${nvimBin} -c 'Man! | ZenModeToggle'";
      MANWIDTH = "80";
      MOZ_ENABLE_WAYLAND = 1;
      OZONE_PLATFORM = "wayland";
      QT_QPA_PLATFORM = "wayland;xcb";
      SDL_VIDEODRIVER = "wayland,x11";
      VISUAL = nvimBin;
      XCOMPOSEFILE = "${config.home.homeDirectory}/.XCompose";
      XDG_CURRENT_DESKTOP = "Hyprland";
      XDG_SESSION_DESKTOP = "Hyprland";
      XDG_SESSION_TYPE = "wayland";
      ZK_NOTEBOOK_DIR = config.profiles.identity.zettelkastenDir;
    };

    programs = {
      starship = {
        enable = true;
        presets = [ "nerd-font-symbols" ];

        settings = {
          gcloud = {
            disabled = true; # disable gcloud component
          };
        };
      };

      zsh = {
        enable = true;
        autosuggestion.enable = true;
        history.ignoreAllDups = true; # remove old duplicated entries
        defaultKeymap = "emacs";

        syntaxHighlighting = {
          enable = true;
        };

        initContent = ''
          . ${pkgs.fzf-tools}/share/fzf-tools/fzf-project.zsh
          bindkey '^g' _fzf_projects

          . ${pkgs.fzf-tools}/share/fzf-tools/fzf-notes.zsh
          stty -ixon # unbind ctrl-s
          bindkey '^s' _fzf_notes

          # Generate a random password (default 32 chars) from /dev/urandom.
          genpass() {
            LC_CTYPE=C LC_ALL=C tr -dc 'A-Za-z0-9_!-' </dev/urandom | head -c "''${1:-32}"
            echo
          }
        '';

        shellAliases = {
          e = "$EDITOR";
          bc = "${lib.getExe pkgs.bc} -l"; # the calculator with advanced capabilities.
          mime = "file --mime-type";
        };

        envExtra = ''
          zstyle ':completion:*' menu select                  # select menu enabled
          zstyle ':completion::complete:*' gain-privileges 1  # complete commands start with sudo
          zstyle ':completion:*' rehash true                  # automatically find executables.
          zstyle ':completion:*:*:make:*' tag-order 'targets' # makefiles completion

          setopt COMPLETE_ALIASES       # auto-complete aliases
          setopt interactivecomments    # enable hash comment command
        '';
      };

      direnv = {
        enable = true;
        nix-direnv.enable = true;
      };
    };
  };
}
