{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.profiles.fzf-search;

  rootPatternsExtra = [
    "vendor"
    "deps"
    "node_modules"
    "dist"
    "venv"
    "elm-stuff"
    ".clj-kondo"
    ".lsp"
    ".cpcache"
    ".ccls-cache"
    "_build"
    ".elixir_ls"
    ".cache"
    "elpaca"
    "eln-cache"
  ];

  rootPatterns = rootPatternsExtra ++ [
    "SCCS"
    "RCS"
    "CVS"
    "MCVS"
    ".git"
    ".svn"
    ".hg"
    ".bzr"
  ];

  patternsEnv = lib.concatStringsSep "," rootPatterns;
  rgIgnoreFilter = "--glob='!{${patternsEnv}}'";
  rgCommand = "${lib.getExe pkgs.ripgrep} --files --hidden ${rgIgnoreFilter}";

  fzfFilePreview = pkgs.writeShellApplication {
    name = "fzf-file-preview";
    runtimeInputs = with pkgs; [
      eza
      file
      nvim-highlight
    ];
    text = builtins.readFile ./fzf-file-preview.sh;
  };

in

{
  options.profiles.fzf-search = {
    enable = lib.mkEnableOption "Enable text search and fzf options";
  };

  config = lib.mkIf cfg.enable {
    home.packages = with pkgs; [
      nvim-highlight
      ripgrep
    ];

    home.sessionVariables = {
      PROJECT_ROOT_PATTERNS = patternsEnv;
      RIPGREP_IGNORE_SEARCH_FILTER = rgIgnoreFilter;

      # Used by the "fzf-project" utility.
      FZF_PROJECTS_ROOT_DIRECTORY = config.home.homeDirectory;
      FZF_PROJECTS_FD_IGNORE_FILTER = lib.concatMapStrings (str: " --exclude '${str}'") rootPatternsExtra;
      FZF_PROJECTS_SEARCH_PATTERN = "^.git$|^.hg$|^.bzr$|^.svn$";
      CLIPBOARD_COPY_COMMAND = "${pkgs.wl-clipboard}/bin/wl-copy";
    };

    programs.fzf = {
      enable = true;
      defaultCommand = rgCommand;
      fileWidget = {
        command = rgCommand;
        options = [
          "--preview='${lib.getExe fzfFilePreview} {}'"
          "--preview-window='right,50%,<100(down,50%)'"
        ];
      };

      # FZF_DEFAULT_OPTS environment variable.
      defaultOptions = [
        "--bind='ctrl-a:toggle-all'"
        "--bind='ctrl-b:half-page-up'"
        "--bind='ctrl-d:preview-half-page-down'"
        "--bind='ctrl-f:half-page-down'"
        "--bind='ctrl-u:preview-half-page-up'"
        "--bind='ctrl-y:execute-silent(echo -n {} | $CLIPBOARD_COPY_COMMAND)'"
        "--marker='● '"
        "--marker-multi-line='●●●'"
        "--gutter=' '"
        "--pointer=' '"
        "--no-mouse"
        "--border"
        "--no-hscroll"
        "--no-scrollbar"
        "--reverse"
        "--color=fg:-1,fg+:-1,bg+:0,hl:11,hl+:9,label:4,border:4"
      ];
    };

    programs.fd.enable = true;
  };
}
