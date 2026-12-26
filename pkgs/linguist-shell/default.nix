{
  lib,
  stdenv,
  makeWrapper,
  python3,
  quickshell,
  wl-clipboard,
  hyprland ? null,
  tmux ? null,

  # Primary language (used for check, speak, and translate) and optional secondary language.
  primaryLanguage ? "english",
  secondaryLanguage ? null,
  envelop ? true,

  # Local openai-compatible endpoint settings.
  aiEndpoint ? "http://127.0.0.1:11434/v1/chat/completions",
  aiModel ? "gemma4:12b",
  aiTemperature ? 0.2,
  checkPrompt ? lib.concatStringsSep "\n" [
    "Fix spelling, punctuation, and grammar errors in the following ${primaryLanguage} text,"
    "and refine awkward phrasing so it reads like natural, idiomatic native ${primaryLanguage}"
    "while keeping the original meaning and tone."
  ],

  # Optional speech tool (`{text}` placeholder in args or stdin pipe when omitted).
  speakCommand ? null,
  speakArgs ? [ ],
  speakFollow ? true,

  # Theme polarity, palette, font, and popup behavior.
  colorScheme ? "dark",
  baseColors ? { },
  fontFamily ? "monospace",
  fontSize ? 11,
  autoClose ? true,
  autoCloseMs ? 1350,
  dimBackground ? true,
  diffMode ? "line",
}:

let
  inherit
    (import ./theme.nix {
      inherit
        lib
        colorScheme
        baseColors
        fontFamily
        fontSize
        autoClose
        autoCloseMs
        dimBackground
        diffMode
        ;
    })
    resolvedTheme
    themeQmlText
    ;

  qmldirText = ''
    singleton Theme 1.0 Theme.qml
    Backend 1.0 Backend.qml
    CardHeader 1.0 CardHeader.qml
    DiffView 1.0 DiffView.qml
    KeyHints 1.0 KeyHints.qml
    PulseDot 1.0 PulseDot.qml
    StatusPill 1.0 StatusPill.qml
    TextBoxEditor 1.0 TextBoxEditor.qml
  '';

  configJsonText = builtins.toJSON {
    tools = {
      hyprctl = if hyprland != null then lib.getExe' hyprland "hyprctl" else "hyprctl";
      tmux = if tmux != null then lib.getExe tmux else "tmux";
      wl_copy = lib.getExe' wl-clipboard "wl-copy";
      wl_paste = lib.getExe' wl-clipboard "wl-paste";
      quickshell = lib.getExe quickshell;
      qml_dir = "${placeholder "out"}/share/linguist-shell/qml";
    };
    languages = {
      primary = primaryLanguage;
      secondary = secondaryLanguage;
      inherit envelop;
    };
    ai = {
      endpoint = aiEndpoint;
      model = aiModel;
      temperature = aiTemperature;
      check_prompt = checkPrompt;
    };
    speak =
      if speakCommand != null then
        {
          command = speakCommand;
          args = speakArgs;
          follow = speakFollow;
        }
      else
        null;
    palette = {
      add_fg = resolvedTheme.diffAddFg;
      add_word_bg = resolvedTheme.diffAddWordBg;
      del_fg = resolvedTheme.diffDelFg;
      del_word_bg = resolvedTheme.diffDelWordBg;
    };
  };
in

stdenv.mkDerivation {
  pname = "linguist-shell";
  version = "1.0.0";
  dontUnpack = true;
  nativeBuildInputs = [ makeWrapper ];

  passAsFile = [
    "configJson"
    "qmldir"
    "themeQml"
  ];
  configJson = configJsonText;
  qmldir = qmldirText;
  themeQml = themeQmlText;

  installPhase = ''
    runHook preInstall

    share_dir="$out/share/linguist-shell"
    py_dir="$out/lib/linguist-shell"
    mkdir -p "$out/bin" "$share_dir/qml" "$py_dir"

    cp -r ${./py}/linguist_shell "$py_dir/"
    cp ${./qml}/*.qml "$share_dir/qml/"
    cp "$themeQmlPath" "$share_dir/qml/Theme.qml"
    cp "$qmldirPath" "$share_dir/qml/qmldir"
    cp "$configJsonPath" "$share_dir/config.json"

    makeWrapper "${lib.getExe python3}" "$out/bin/linguist-shell" \
      --add-flag -m \
      --add-flag linguist_shell \
      --set-default LINGUIST_SHELL_WORKER "$out/bin/linguist-shell" \
      --set-default LINGUIST_SHELL_CONFIG "$share_dir/config.json" \
      --prefix PYTHONPATH : "$py_dir"

    runHook postInstall
  '';

  meta = {
    description = "Wayland quickshell popup for ai text refinement, diffs, tts, and translation.";
    mainProgram = "linguist-shell";
    platforms = lib.platforms.linux;
  };
}
