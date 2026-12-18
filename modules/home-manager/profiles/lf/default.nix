{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.profiles.lf;

  imagePreview = pkgs.writeShellApplication {
    name = "image-preview";
    runtimeInputs = with pkgs; [
      coreutils
      gawk
      perl
    ];
    text = ''
      export LF_MAGICK="${lib.getExe' pkgs.imagemagick "magick"}"
      export LF_PDFTOPPM="${lib.getExe' pkgs.poppler-utils "pdftoppm"}"
      export LF_GS="${lib.getExe' pkgs.ghostscript "gs"}"
      export LF_FFMPEG="${lib.getExe' pkgs.ffmpeg-headless "ffmpeg"}"
      export LF_KITTY_GRAPHICS="${./kitty-graphics.sh}"
      exec ${lib.getExe pkgs.bash} ${./image-preview.sh} "$@"
    '';
  };

  cleaner = pkgs.writeShellScript "lf-cleaner" ''
    exec ${lib.getExe imagePreview} clean
  '';

  previewer = pkgs.writeShellScript "lf-previewer" (
    builtins.replaceStrings
      [ "@nvimHighlight@" "@imagePreview@" "@eza@" ]
      [ "${lib.getExe pkgs.nvim-highlight}" "${lib.getExe imagePreview}" "${lib.getExe pkgs.eza}" ]
      (builtins.readFile ./lf-previewer.sh)
  );

  lfCommandsApp = pkgs.writeShellApplication {
    name = "lf-commands";
    runtimeInputs = with pkgs; [
      coreutils
      curl
      file
      fzf
      lf
      meld
      ripdrag
      wm-tools
      xdg-utils
      zsh
    ];
    text = builtins.readFile ./lf-commands.sh;
  };

  lfCommands = pkgs.writeShellScriptBin "lf-commands" ''
    export LF_CLEANER="${cleaner}"
    export LF_PREVIEWER="${previewer}"
    export LF_FZF_PROJECT_ZSH="${pkgs.fzf-tools}/share/fzf-tools/fzf-project.zsh"
    exec ${lib.getExe lfCommandsApp} "$@"
  '';
in

{
  options.profiles.lf = {
    enable = lib.mkEnableOption "Enable lf tui file manager settings";
  };

  config = lib.mkIf cfg.enable {
    home.packages = with pkgs; [
      atool
      catdoc
      djvulibre
      elinks
      exiftool
      file
      jq
      libarchive
      lynx
      mediainfo
      meld
      mu
      odt2txt
      ouch
      p7zip
      pandoc
      poppler-utils
      python3
      ripdrag
      transmission_4
      w3m
      wm-tools
      xlsx2csv
    ];

    xdg = {
      configFile."lf/icons".source = ./icons;

      desktopEntries.wm-lf = {
        name = "lf";
        genericName = "File Manager";
        comment = "Terminal file manager";
        exec = "${pkgs.wm-tools}/bin/wm-launch-tui ${lib.getExe pkgs.lf} %f";
        icon = "system-file-manager";
        terminal = false;
        type = "Application";
        mimeType = [ "inode/directory" ];
        categories = [
          "System"
          "FileTools"
          "FileManager"
        ];
      };

      # Hide nixpkgs' built-in lf.desktop (lacks %f and uses Terminal=true).
      dataFile."applications/lf.desktop".text = ''
        [Desktop Entry]
        Type=Application
        Name=lf
        NoDisplay=true
      '';

      mimeApps = {
        enable = true;

        defaultApplications = {
          "inode/directory" = [
            "wm-lf.desktop"
            "org.gnome.Nautilus.desktop"
          ];
        };
      };
    };

    programs.lf = {
      enable = true;

      settings = {
        shell = "sh";
        shellopts = "-eu";
        ifs = "\\n";
        scrolloff = 10;
        icons = true;
        preview = false;
        dirpreviews = true;
        previewer = toString previewer;
        cleaner = toString cleaner;
        info = "size:time";
        hidden = true;
        ratios = [ 1 ];
        user_preview_offset = "0";
      };

      commands =
        let
          cmd = lib.getExe lfCommands;
        in
        {
          on-init = "&${cmd} sync-preview";
          on-redraw = "&${cmd} sync-preview";
          on-select = "&${cmd} on-select";
          preview-scroll-down = "&${cmd} preview-scroll-down";
          preview-scroll-up = "&${cmd} preview-scroll-up";
          copy-clipboard = "&${cmd} copy-clipboard \"$@\"";
          open = "&${cmd} open";
          drag-out = "&${cmd} drag-out";
          drag-in = "&${cmd} drag-in";
          share = "&${cmd} share";
          meld-diff = "&${cmd} meld-diff";
          fzf-projects = "$" + "${cmd} fzf-projects";
          fzf-select = "$" + "${cmd} fzf-select";
        };

      keybindings = {
        "+" = "push %mkdir<space>-p<space>";
        "." = "set hidden!";
        "<a-d>" = "drag-out";
        "<a-i>" = "drag-in";
        "<a-s>" = "share";
        "<a-w>" = "copy-clipboard --full-path";
        "<c-b>" = "half-up";
        "<c-c>" = "quit";
        "<c-d>" = "preview-scroll-down";
        "<c-f>" = "half-down";
        "<c-g>" = "fzf-projects";
        "<c-t>" = "fzf-select";
        "<c-u>" = "preview-scroll-up";
        "<c-y>" = "copy-clipboard";
        "<enter>" = "shell";
        "A" = "push %touch<space>";
        "D" = "delete";
        "M" = "meld-diff";
        "R" = "reload";
        "X" = "!$f";
        "gc" = "cd ~/.config";
        "gd" = "cd ~/Documents";
        "gi" = "cd ~/Pictures";
        "gl" = "cd ~/Downloads";
        "gm" = "cd ~/Music";
        "gr" = "cd ~/Music/recordings";
        "gv" = "cd ~/Videos";
        "x" = "$$f";
      };
    };
  };
}
