{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.profiles.zk;
  cfgUsername = config.home.username;
in

{
  options.profiles.zk = {
    enable = lib.mkEnableOption "Enable zettelkasten settings";

    dateFormat = lib.mkOption {
      type = lib.types.str;
      default = "%Y-%m-%d %a";
      description = "Strftime date format used by zk notes (exported as ZK_DATE_FORMAT).";
    };
  };

  config = lib.mkIf cfg.enable {
    home.sessionVariables.ZK_DATE_FORMAT = cfg.dateFormat;

    programs.zk = {
      enable = true;

      settings = {
        notebook = {
          dir = config.profiles.identity.zettelkastenDir;
        };

        note = {
          language = "en";
          default-title = "Untitled";
          filename = "{{id}}";
          extension = "md";
          template = "default.md";
          id-charset = "alphanum";
          id-length = 4;
          id-case = "lower";
        };

        extra = {
          author = config.profiles.identity.authorName;
        };

        group = {
          journal = {
            paths = [
              "journal/weekly"
              "journal/daily"
            ];
            note = {
              filename = ''{{format-date now "${cfg.dateFormat}"}}'';
            };
          };
        };

        format = {
          markdown = {
            hashtags = true;
            colon-tags = true;
          };
        };

        tool = {
          editor = "nvim";
          shell = "/bin/sh";
          pager = "less -FIRX";
          fzf-preview = "${lib.getExe pkgs.bat} -p --color always {-1}";
        };

        filter = {
          recents = "--sort created- --created-after 'last two weeks'";
        };

        alias = {
          edlast = "zk edit --limit 1 --sort modified- $@";
          recent = "zk edit --sort created- --created-after 'last two weeks' --interactive";
          lucky = "zk list --quiet --format full --sort random --limit 1";
        };

        lsp = {
          diagnostics = {
            wiki-title = "hint";
            dead-link = "error";
          };
        };
      };
    };

  };
}
