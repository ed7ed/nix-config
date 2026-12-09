{
  lib,
  config,
  ...
}:

let
  cfg = config.profiles.walker;
  colors = config.theme.colors;
  monoFont = config.profiles.fonts.mono;
in

{
  options.profiles.walker = {
    enable = lib.mkEnableOption "Enable wayland walker settings";
  };

  config = lib.mkIf cfg.enable {
    # Walker backend.
    services.elephant = {
      enable = true;
    };

    services.walker = {
      enable = true;
      systemd.enable = true;

      settings = {
        systemd.enable = true;
        force_keyboard_focus = true;
        selection_wrap = true;
        hide_action_hints = true;

        placeholders = {
          default = {
            input = " Search...";
            list = "No Results";
          };
        };

        keybinds = {
          quick_activate = [ ];
          next = [
            "Down"
            "ctrl n"
          ];
          previous = [
            "Up"
            "ctrl p"
          ];
        };

        columns = {
          symbols = 1;
        };

        providers = {
          max_results = 256;
          default = [
            "desktopapplications"
            "websearch"
          ];

          # Remap conflict "ctrl n" and "ctrl p" actions.
          actions = {
            desktopapplications = [
              {
                action = "pin";
                bind = "ctrl shift p";
              }
              {
                action = "unpin";
                bind = "ctrl shift p";
              }
              {
                action = "pinup";
                bind = "ctrl shift n";
              }
              {
                action = "pindown";
                bind = "ctrl shift m";
              }
            ];
          };

          prefixes = [
            {
              prefix = "/";
              provider = "providerlist";
            }
            {
              prefix = ".";
              provider = "files";
            }
            {
              prefix = ":";
              provider = "symbols";
            }
            {
              prefix = "=";
              provider = "calc";
            }
            {
              prefix = "@";
              provider = "websearch";
            }
            {
              prefix = "$";
              provider = "clipboard";
            }
          ];
        };

        emergencies = [
          {
            text = "Restart Walker";
            command = "systemctl --user restart walker.service";
          }
        ];
      };

      theme.layout = {
        "item" = ./layout.xml;
      };

      theme.style = builtins.readFile ./style.css;
    };

    xdg.configFile."walker/themes/nixos/theme.css".text =
      #css
      ''
        @define-color selected-text #${colors.accent};
        @define-color text #${colors.foreground};
        @define-color base #${colors.background};
        @define-color border #${colors.foreground};
        @define-color foreground #${colors.foreground};
        @define-color background #${colors.background};

        * {
          all: unset;
          font-family: '${monoFont.name}';
        }
      '';
  };
}
