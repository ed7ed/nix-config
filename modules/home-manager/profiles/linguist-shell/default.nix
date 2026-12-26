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

  configuredPackage = pkgs.linguist-shell.override (
    {
      hyprland = hyprlandPkg;
      inherit (pkgs) tmux;

      primaryLanguage = cfg.languages.primary;
      secondaryLanguage = cfg.languages.secondary;
      inherit (cfg.languages) envelop;

      speakCommand = cfg.speak.command;
      speakArgs = cfg.speak.args;
      speakFollow = cfg.speak.follow;

      inherit (config.theme) colorScheme;
      baseColors = config.theme.colors;
      inherit (cfg.ui) fontFamily;
    }
    // nonNullAttrs {
      aiEndpoint = cfg.ai.endpoint;
      aiModel = cfg.ai.model;
      aiTemperature = cfg.ai.temperature;
      checkPrompt = cfg.ai.checkPrompt;

      inherit (cfg.ui)
        fontSize
        autoClose
        autoCloseMs
        dimBackground
        diffMode
        ;
    }
  );
in

{
  options.profiles.linguist-shell = {
    enable = lib.mkEnableOption "Enable global linguist-shell popup for text refinement, translation, and speech";

    languages = {
      primary = mkOpt lib.types.str "english" "Primary language (used for check, speak, and translate).";
      secondary = mkNullOpt lib.types.str "Secondary language enabling `<primary> <-> <secondary>` translation.";
      envelop = mkOpt lib.types.bool true "Pre-fill `translate --from` input with the current selection when present.";
    };

    ai = {
      endpoint = mkNullOpt lib.types.str "Openai-compatible chat completions endpoint override.";
      model = mkNullOpt lib.types.str "Model identifier override.";
      temperature = mkNullOpt lib.types.float "Sampling temperature override for model requests.";
      checkPrompt = mkNullOpt lib.types.str "Prompt instruction override for spelling and grammar checks.";
    };

    speak = {
      command = mkNullOpt lib.types.str "Command executed to speak text (speech is disabled when null).";
      args =
        mkOpt (lib.types.listOf lib.types.str) [ ]
          "Arguments for `speak.command` (`{text}` placeholder or stdin pipe when omitted).";
      follow = mkOpt lib.types.bool true "Highlight spoken words as speech plays.";
    };

    ui = {
      fontFamily = mkOpt lib.types.str monoFont.name "Font family used inside the popup.";
      fontSize = mkNullOpt lib.types.int "Base font pixel size override in the popup.";
      autoClose = mkNullOpt lib.types.bool "Automatically close the popup when no changes are needed.";
      autoCloseMs = mkNullOpt lib.types.int "Auto-close delay in milliseconds when no changes are needed.";
      dimBackground = mkNullOpt lib.types.bool "Dim the rest of the screen while the popup is active.";
      diffMode = mkNullOpt (lib.types.enum [
        "line"
        "word"
      ]) "Initial diff view mode ('line' or 'word', toggleable live with `d`).";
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
