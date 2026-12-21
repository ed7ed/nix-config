final: prev: {

  importModulesDeep =
    { path }:

    let
      files =
        if builtins.pathExists path then
          prev.fileset.toList (prev.fileset.fileFilter (file: file.name == "default.nix") path)
        else
          [ ];

      prefix = "${toString path}/";

      toModuleName =
        file:
        let
          rel = prev.removePrefix prefix (toString file);
        in
        if rel == "default.nix" then
          "default"
        else
          builtins.replaceStrings [ "/" ] [ "-" ] (prev.removeSuffix "/default.nix" rel);
    in

    builtins.listToAttrs (map (file: prev.nameValuePair (toModuleName file) file) files);

  hexToRgb =
    hex:
    let
      clean = prev.removePrefix "#" hex;
      r = prev.fromHexString (prev.substring 0 2 clean);
      g = prev.fromHexString (prev.substring 2 2 clean);
      b = prev.fromHexString (prev.substring 4 2 clean);
    in
    "${toString r}, ${toString g}, ${toString b}";

  # Bundle a quickshell directory with a generated `Theme.qml` singleton and `qmldir`.
  mkQuickshellDir =
    {
      pkgs,
      name,
      qmlFiles,
      themeColors ? { },
      themeInts ? { },
      themeStrings ? { },
      themeBools ? { },
    }:
    let
      renderProp =
        qmlType: propName: val:
        "    readonly property ${qmlType} ${propName}: ${builtins.toJSON val}";

      themeLines =
        (prev.mapAttrsToList (renderProp "string") themeStrings)
        ++ (prev.mapAttrsToList (renderProp "int") themeInts)
        ++ (prev.mapAttrsToList (renderProp "bool") themeBools)
        ++ (prev.mapAttrsToList (renderProp "color") themeColors);

      themeQml = pkgs.writeText "${name}-Theme.qml" ''
        pragma Singleton

        import QtQuick

        QtObject {
        ${prev.concatStringsSep "\n" themeLines}
        }
      '';

      isComponentFile =
        file:
        let
          base = builtins.baseNameOf (toString file);
          first = prev.substring 0 1 base;
        in
        prev.hasSuffix ".qml" base && first != prev.toLower first;

      componentEntry =
        file:
        let
          base = builtins.baseNameOf (toString file);
          comp = prev.removeSuffix ".qml" base;
        in
        "${comp} 1.0 ${base}";

      qmldirLines = [
        "singleton Theme 1.0 Theme.qml"
      ]
      ++ map componentEntry (builtins.filter isComponentFile qmlFiles);

      qmldirFile = pkgs.writeText "${name}-qmldir" "${prev.concatStringsSep "\n" qmldirLines}\n";

      copyCmds = prev.concatMapStringsSep "\n" (
        file: ''cp ${file} "$out/${builtins.baseNameOf (toString file)}"''
      ) qmlFiles;
    in
    pkgs.runCommand name { } ''
      mkdir -p "$out"
      ${copyCmds}
      cp ${themeQml} "$out/Theme.qml"
      cp ${qmldirFile} "$out/qmldir"
    '';
}
