{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.profiles.linguist-shell;
  monoFont = config.profiles.fonts.mono;

  hyprlandPkg =
    if config.wayland.windowManager.hyprland.package != null then
      config.wayland.windowManager.hyprland.package
    else
      pkgs.hyprland;

  nonNullAttrs = lib.filterAttrs (_: v: v != null);

  mkOpt =
    type: default: description:
    lib.mkOption { inherit type default description; };

  mkNullOpt = type: description: mkOpt (lib.types.nullOr type) null description;

  mkRunnerOpts = cmdDesc: argsDesc: {
    command = mkNullOpt lib.types.str cmdDesc;
    args = mkOpt (lib.types.listOf lib.types.str) [ ] argsDesc;
  };

  optionalOverrides = nonNullAttrs {
    inherit (cfg) fontSize;
    aiEndpoint = cfg.ai.endpoint;
    aiModel = cfg.ai.model;
    aiTemperature = cfg.ai.temperature;
    aiPrompt = cfg.ai.prompt;
  };

  configuredPackage = pkgs.linguist-shell.override (
    {
      hyprland = hyprlandPkg;
      inherit (pkgs) tmux;

      aiCommand = cfg.ai.command;
      aiArgs = cfg.ai.args;

      speakCommand = cfg.speak.command;
      speakArgs = cfg.speak.args;
      speakFollow = cfg.speak.follow;

      translatePrimary = cfg.translate.primary;
      translateSecondary = cfg.translate.secondary;
      translateModels = cfg.translate.models;
      translateCommand = cfg.translate.command;
      translateArgs = cfg.translate.args;
      translatePrompt = cfg.translate.prompt;

      pasteCommand = cfg.paste.command;
      pasteArgs = cfg.paste.args;

      widget = nonNullAttrs cfg.widget;
      theme = nonNullAttrs cfg.theme;
      inherit (config.theme) colorScheme;
      baseColors = config.theme.colors;
    }
    // optionalOverrides
  );
in

{
  options.profiles.linguist-shell = {
    enable = lib.mkEnableOption "Enable global linguist-shell popup for english refinement, translation, and speech";

    fontSize = mkNullOpt lib.types.int "Base font pixel size override in the quickshell popup.";

    ai =
      (mkRunnerOpts "Optional external ai cli command (uses built-in local ollama http client when null)." "Arguments for `ai.command` (`{prompt}`, `{system}`, `{instruction}`, `{text}` supported).")
      // {
        endpoint = mkNullOpt lib.types.str "Openai-compatible chat completions endpoint override.";
        model = mkNullOpt lib.types.str "Model identifier override used when `ai.command` is null.";
        temperature = mkNullOpt lib.types.float "Sampling temperature override for built-in model requests.";
        prompt = mkNullOpt lib.types.str "Prompt instruction override for english spelling and grammar refinement.";
      };

    speak =
      (mkRunnerOpts "Command executed to speak text on `s` (speech is disabled when null)." "Arguments for `speak.command` (`{text}` placeholder or stdin pipe when omitted).")
      // {
        follow = mkOpt lib.types.bool true "Highlight spoken words as speech plays.";
      };

    translate =
      (mkRunnerOpts "Optional external translation cli command (`{language}` and `{text}` placeholders supported)." "Arguments for `translate.command` (`{language}` and `{text}` placeholders or stdin pipe when omitted).")
      // {
        primary = mkOpt lib.types.str "english" "Primary language (used for speech and grammar).";
        secondary = mkNullOpt lib.types.str "Secondary language for `<primary> <-> <secondary>` translation.";
        models = mkOpt (lib.types.attrsOf lib.types.str) { } "Per-language model overrides when translating into that language (falls back to `ai.model`).";
        prompt = mkNullOpt lib.types.str "Custom prompt override for `ai` translation.";
      };

    paste = mkRunnerOpts "Optional custom paste command (defaults to hyprctl `SHIFT, Insert` under hyprland)." "Arguments for `paste.command` (`{address}` placeholder supported).";

    widget = {
      width = mkNullOpt lib.types.int "Maximum popup card width in pixels.";
      minWidth = mkNullOpt lib.types.int "Minimum popup card width in pixels.";
      maxHeight = mkNullOpt lib.types.int "Maximum scrollable diff viewport height in pixels.";
      pillHeight = mkNullOpt lib.types.int "Compact status pill height in pixels.";
      radius = mkNullOpt lib.types.int "Popup card corner radius in pixels.";
      borderWidth = mkNullOpt lib.types.float "Popup card border thickness in pixels.";
      padding = mkNullOpt lib.types.int "Popup card inner margin in pixels.";
      autoClose = mkNullOpt lib.types.bool "Automatically close the popup when no changes are needed.";
      autoCloseMs = mkNullOpt lib.types.int "Auto-close delay in milliseconds when no changes are needed.";
      dimBackground = mkNullOpt lib.types.bool "Dim the rest of the screen while the popup is active.";
      diffMode = mkNullOpt (lib.types.enum [
        "line"
        "word"
      ]) "Initial diff view mode ('line' or 'word', toggleable live with `d`).";
    };

    theme = {
      fontFamily = mkOpt lib.types.str monoFont.name "Font family used inside the popup.";
      background = mkNullOpt lib.types.str "Popup card background color override.";
      surface = mkNullOpt lib.types.str "Elevated input surface color override.";
      border = mkNullOpt lib.types.str "Subtle divider color override.";
      scrim = mkNullOpt lib.types.str "Screen dimming overlay color override.";
      foreground = mkNullOpt lib.types.str "Primary text color override.";
      muted = mkNullOpt lib.types.str "Secondary label color override.";
      accent = mkNullOpt lib.types.str "Accent highlight color override.";
      pending = mkNullOpt lib.types.str "Loading indicator color override.";
      saved = mkNullOpt lib.types.str "Unchanged confirmation color override.";
      error = mkNullOpt lib.types.str "Error state color override.";
      selectionBg = mkNullOpt lib.types.str "Editor selection background override.";
      selectionFg = mkNullOpt lib.types.str "Editor selection foreground override.";
      diffAddBg = mkNullOpt lib.types.str "Added diff row background override.";
      diffAddWordBg = mkNullOpt lib.types.str "Added token highlight background override.";
      diffAddFg = mkNullOpt lib.types.str "Added diff sign and accent bar color override.";
      diffAddText = mkNullOpt lib.types.str "Added diff row text color override.";
      diffDelBg = mkNullOpt lib.types.str "Deleted diff row background override.";
      diffDelWordBg = mkNullOpt lib.types.str "Deleted token highlight background override.";
      diffDelFg = mkNullOpt lib.types.str "Deleted diff sign and accent bar color override.";
      diffDelText = mkNullOpt lib.types.str "Deleted diff row text color override.";
    };

    package = mkOpt lib.types.package configuredPackage "Configured linguist-shell package.";
  };

  config = lib.mkIf cfg.enable {
    home.packages = [
      cfg.package
      pkgs.quickshell
    ];
  };
}
