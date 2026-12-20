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

    passwords = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = "Path to the passwords file.";
    };

    vpnConfigPath = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = "Path to the directory containing VPN scripts (status|start|stop).";
    };
  };
}
