{
  lib,
  ...
}:

{
  options.profiles.identity = {
    zettelkastenDir = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = "Path to the zettelkasten notebook directory.";
    };

    obscureDir = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = "Path to the obscure directory.";
    };

    authorName = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = "Author name for zettelkasten and other tools.";
    };

    bookmarks = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = "Path to the bookmarks file.";
    };

    creds = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = "Path to the creds file.";
    };
  };
}
