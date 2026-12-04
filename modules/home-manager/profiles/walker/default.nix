{
  lib,
  config,
  ...
}:

let
  cfg = config.profiles.walker;
  monoFont = config.profiles.fonts.mono;
  theme = config.ui.theme;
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
        @define-color selected-text #${theme.accent};
        @define-color text #${theme.foreground};
        @define-color base #${theme.background};
        @define-color border #${theme.foreground};
        @define-color foreground #${theme.foreground};
        @define-color background #${theme.background};

        * {
          all: unset;
          font-family: '${monoFont.name}';
        }
      '';
  };
}
