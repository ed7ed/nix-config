{
  config,
  lib,
  ...
}:

let
  cfg = config.profiles.git;
  cfgUsername = config.home.username;
in

{
  options.profiles.git = {
    enable = lib.mkEnableOption "Enable git settings";
  };

  config = lib.mkIf cfg.enable {
    profiles.lazygit.enable = true;

    programs.diff-highlight.enable = true;

    programs.git = {
      enable = true;

      settings = {
        alias = {
          br = "branch";
          ci = "commit";
          co = "checkout";
          ll = "log --pretty=format:%h%x09%an%x09%ad%x09%s";
          lf = "log --pretty=format:%H%x09%an%x09%ad%x09%s";
          ss = "!git log -p --all -S";
          st = "status";
          stash = "stash --include-untracked";
        };

        user = {
          name = cfgUsername;
          email = "eli@danko.me";
        };

        core = {
          editor = "nvim";
          whitespace = "trailing-space,space-before-tab";
        };

        init = {
          defaultBranch = "main";
        };

        pull = {
          rebase = false;
        };

        diff = {
          tool = "nvim";
        };

        "difftool \"nvim\"" = {
          cmd = "nvim -d $LOCAL $REMOTE";
        };

        merge = {
          tool = "nvim";
        };

        "mergetool \"nvim\"" = {
          cmd = "nvim -d $LOCAL $BASE $REMOTE $MERGED -c '$wincmd w' -c 'wincmd J'";
        };

        advice = {
          skippedCherryPicks = false;
        };

        url = {
          "ssh://git@github.com/" = {
            insteadOf = "https://github.com/";
          };
        };
      };
    };
  };
}
