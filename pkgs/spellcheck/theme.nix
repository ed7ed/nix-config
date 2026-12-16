{
  lib,
  colorScheme,
  baseColors,
  theme,
  fontSize,
  widget,
}:

let
  isLight = colorScheme == "light";

  defaultBaseColors =
    if isLight then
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
    else
      {
        accent = "7aa2f7";
        background = "1a1b26";
        foreground = "a9b1d6";
        color0 = "32344a";
        color1 = "f7768e";
        color2 = "9ece6a";
        color3 = "e0af68";
        color8 = "444b6a";
      };

  pal = defaultBaseColors // baseColors;

  hexToRgb =
    hex:
    let
      clean = lib.removePrefix "#" hex;
    in
    map (offset: lib.fromHexString (lib.substring offset 2 clean)) [
      0
      2
      4
    ];

  byteToHex = n: lib.toLower (lib.fixedWidthString 2 "0" (lib.toHexString n));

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
        in
        byteToHex (builtins.floor (b + (t - b) * ratio + 0.5));
    in
    lib.concatMapStrings mix [
      0
      1
      2
    ];

  resolvedWidget = {
    width = 680;
    minWidth = 480;
    maxHeight = 400;
    pillHeight = 42;
    radius = 12;
    borderWidth = 1.5;
    padding = 14;
    autoClose = true;
    autoCloseMs = 1350;
    diffMode = "line";
  }
  // widget;

  surfaceHex = blendHex pal.background pal.color0 (if isLight then 0.35 else 0.55);

  resolvedTheme = {
    fontFamily = "monospace";
    background = if isLight then "#f2${pal.background}" else "#eb${pal.background}";
    surface = "#${surfaceHex}";
    border = "#${blendHex pal.background pal.color8 (if isLight then 0.45 else 0.55)}";
    foreground = "#${pal.foreground}";
    muted = if isLight then "#b3${pal.foreground}" else "#a6${pal.foreground}";
    accent = "#${pal.accent}";
    pending = "#${pal.color3}";
    saved = "#${pal.color2}";
    error = "#${pal.color1}";
    selectionBg = "#${blendHex surfaceHex pal.accent (if isLight then 0.18 else 0.22)}";
    selectionFg = "#${pal.foreground}";

    diffAddBg = "#${blendHex pal.background pal.color2 (if isLight then 0.14 else 0.16)}";
    diffAddWordBg = "#${blendHex pal.background pal.color2 (if isLight then 0.28 else 0.34)}";
    diffAddFg = "#${if isLight then blendHex pal.foreground pal.color2 0.75 else pal.color2}";
    diffAddText = "#${blendHex pal.foreground pal.color2 (if isLight then 0.55 else 0.65)}";

    diffDelBg = "#${blendHex pal.background pal.color1 (if isLight then 0.13 else 0.16)}";
    diffDelWordBg = "#${blendHex pal.background pal.color1 (if isLight then 0.26 else 0.34)}";
    diffDelFg = "#${if isLight then blendHex pal.foreground pal.color1 0.75 else pal.color1}";
    diffDelText = "#${blendHex pal.foreground pal.color1 (if isLight then 0.55 else 0.65)}";
  }
  // theme;

  renderProp =
    qmlType: propName: val:
    "    readonly property ${qmlType} ${propName}: ${builtins.toJSON val}";

  stringProps = {
    inherit (resolvedTheme) fontFamily;
    defaultDiffMode = resolvedWidget.diffMode;
  };

  intProps = {
    inherit fontSize;
    inherit (resolvedWidget) pillHeight autoCloseMs;
    widgetWidth = resolvedWidget.width;
    widgetMinWidth = resolvedWidget.minWidth;
    widgetMaxHeight = resolvedWidget.maxHeight;
    cardRadius = resolvedWidget.radius;
    cardPadding = resolvedWidget.padding;
  };

  themeColors = removeAttrs resolvedTheme [ "fontFamily" ];

  themeLines =
    (lib.mapAttrsToList (renderProp "string") stringProps)
    ++ (lib.mapAttrsToList (renderProp "int") intProps)
    ++ [
      (renderProp "bool" "autoClose" resolvedWidget.autoClose)
      (renderProp "real" "borderWidth" resolvedWidget.borderWidth)
    ]
    ++ (lib.mapAttrsToList (renderProp "color") themeColors);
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
