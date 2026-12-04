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
}
