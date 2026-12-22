{
  lib,
  colorScheme,
  baseColors,
  fontFamily,
  fontSize,
  autoClose,
  autoCloseMs,
  dimBackground,
  diffMode,
}:

let
  isLight = colorScheme == "light";
  pick = l: d: if isLight then l else d;

  pal =
    (pick
      {
        accent = "1e66f5";
        background = "eff1f5";
        foreground = "4c4f69";
        color0 = "bcc0cc";
        color1 = "d20f39";
        color2 = "40a02b";
        color3 = "df8e1d";
        color8 = "acb0be";
      }
      {
        accent = "7aa2f7";
        background = "1a1b26";
        foreground = "a9b1d6";
        color0 = "32344a";
        color1 = "f7768e";
        color2 = "9ece6a";
        color3 = "e0af68";
        color8 = "444b6a";
      }
    )
    // baseColors;

  hexToRgb =
    hex:
    let
      clean = lib.removePrefix "#" hex;
    in
    map (o: lib.fromHexString (lib.substring o 2 clean)) [
      0
      2
      4
    ];

  blendHex =
    baseHex: tintHex: ratio:
    let
      base = hexToRgb baseHex;
      tint = hexToRgb tintHex;
      mix =
        i:
        let
          b = builtins.elemAt base i;
          t = builtins.elemAt tint i;
          n = builtins.floor (b + (t - b) * ratio + 0.5);
        in
        lib.toLower (lib.fixedWidthString 2 "0" (lib.toHexString n));
    in
    lib.concatMapStrings mix [
      0
      1
      2
    ];

  surfaceHex = blendHex pal.background pal.color0 (pick 0.35 0.55);

  resolvedTheme = {
    background = "#${pick "f2" "eb"}${pal.background}";
    surface = "#${surfaceHex}";
    border = "#${blendHex pal.background pal.color8 (pick 0.45 0.55)}";
    scrim = "#${pick "40" "73"}000000";
    foreground = "#${pal.foreground}";
    muted = "#${pick "b3" "a6"}${pal.foreground}";
    accent = "#${pal.accent}";
    pending = "#${pal.color3}";
    saved = "#${pal.color2}";
    error = "#${pal.color1}";
    selectionBg = "#${blendHex surfaceHex pal.accent (pick 0.18 0.22)}";
    selectionFg = "#${pal.foreground}";

    diffAddBg = "#${blendHex pal.background pal.color2 (pick 0.14 0.16)}";
    diffAddWordBg = "#${blendHex pal.background pal.color2 (pick 0.28 0.34)}";
    diffAddFg = "#${pick (blendHex pal.foreground pal.color2 0.75) pal.color2}";
    diffAddText = "#${blendHex pal.foreground pal.color2 (pick 0.55 0.65)}";

    diffDelBg = "#${blendHex pal.background pal.color1 (pick 0.13 0.16)}";
    diffDelWordBg = "#${blendHex pal.background pal.color1 (pick 0.26 0.34)}";
    diffDelFg = "#${pick (blendHex pal.foreground pal.color1 0.75) pal.color1}";
    diffDelText = "#${blendHex pal.foreground pal.color1 (pick 0.55 0.65)}";
  };

  renderProps =
    qmlType: lib.mapAttrsToList (k: v: "    readonly property ${qmlType} ${k}: ${builtins.toJSON v}");

  themeLines =
    (renderProps "string" {
      inherit fontFamily;
      defaultDiffMode = diffMode;
    })
    ++ (renderProps "int" {
      inherit fontSize autoCloseMs;
      widgetWidth = 680;
      widgetMinWidth = 480;
      widgetMaxHeight = 400;
      pillHeight = 42;
      cardRadius = 12;
      cardPadding = 14;
    })
    ++ (renderProps "bool" { inherit autoClose dimBackground; })
    ++ (renderProps "real" { borderWidth = 1.5; })
    ++ (renderProps "color" resolvedTheme);
in

{
  inherit resolvedTheme;

  themeQmlText = ''
    pragma Singleton

    import QtQuick

    QtObject {
    ${lib.concatStringsSep "\n" themeLines}
    }
  '';
}
