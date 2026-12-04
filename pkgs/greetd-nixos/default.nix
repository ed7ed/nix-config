{
  lib,
  stdenv,
  makeWrapper,
  writeShellApplication,
  cantarell-fonts,
  gawk,
  glibc,
  hyprland ? null,
  quickshell,
  systemd,
  backgroundColor ? "000000",
  textColor ? "ffffff",
  accentColor ? "4d6fb7", # Afghani blue. See https://brand.nixos.org/documents/nixos-branding-guide.pdf
  errorColor ? "f08d94", # Norwegian pink.
  logo ? null,
  font ? "${cantarell-fonts}/share/fonts/cantarell/Cantarell-VF.otf",
  scale ? 1.0,
  sessionCommand ? "hyprland",
  colorsPath ? null,
  compositorCommand ? null,
}:

let
  useDefaultHyprland = compositorCommand == null;
  stripHash = lib.removePrefix "#";
  bg = stripHash backgroundColor;
  fg = stripHash textColor;
  accent = stripHash accentColor;
  error = stripHash errorColor;

  greeterLayouts = writeShellApplication {
    name = "greeter-layouts";
    text = builtins.readFile ./layouts.sh;
  };

  greeterScript = writeShellApplication {
    name = "greetd-nixos";
    runtimeInputs = [
      greeterLayouts
      gawk
      glibc.getent
      quickshell
      systemd
    ]
    ++ lib.optionals useDefaultHyprland [
      (
        assert lib.assertMsg (
          hyprland != null
        ) "greetd-nixos: hyprland is required when compositorCommand is null";
        hyprland
      )
    ];
    text = builtins.readFile ./greeter.sh;
  };
in

stdenv.mkDerivation {
  pname = "greetd-nixos";
  version = "1.0.0";
  dontUnpack = true;
  nativeBuildInputs = [ makeWrapper ];

  installPhase = ''
    runHook preInstall

    share_dir="$out/share/greetd-nixos"
    mkdir -p "$out/bin" "$share_dir/ui"

    cp -r ${./ui}/* "$share_dir/ui/"
    chmod -R +w "$share_dir/ui"

    ${lib.optionalString (logo != null) ''
      ln -sf ${logo} "$share_dir/ui/logo.png"
    ''}

    ${lib.optionalString useDefaultHyprland ''
      cp ${./greeter.lua} "$share_dir/greeter.lua"
    ''}

    cat > "$share_dir/colors" <<EOF
    background=#${bg}
    foreground=#${fg}
    accent=#${accent}
    error=#${error}
    EOF

    cp "${lib.getExe greeterScript}" "$out/bin/greetd-nixos"
    chmod +x "$out/bin/greetd-nixos"

    wrapProgram "$out/bin/greetd-nixos" \
      ${
        if useDefaultHyprland then
          ''--set-default GREETER_HYPR_CONFIG "$share_dir/greeter.lua"''
        else
          "--set-default GREETER_COMPOSITOR_COMMAND ${lib.escapeShellArg compositorCommand}"
      } \
      --set-default GREETER_UI_DIR "$share_dir/ui" \
      --set-default GREETER_COLORS_PATH "${
        if colorsPath != null then colorsPath else "$share_dir/colors"
      }" \
      --set-default GREETER_FONT "file://${font}" \
      --set-default GREETER_BG_RGB "${bg}" \
      --set-default GREETER_SCALE "${toString scale}" \
      --set-default GREETER_SESSION "${sessionCommand}"

    runHook postInstall
  '';

  meta = {
    description = "Minimal quickshell greetd login screen styled after nixos-plymouth-theme.";
    mainProgram = "greetd-nixos";
    platforms = lib.platforms.linux;
  };
}
