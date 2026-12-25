{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.profiles.nextcloud-sync;
  hasConfig = cfg.url != null && cfg.user != null && cfg.passwordFile != null;

  itemType = lib.types.submodule {
    options = {
      local = lib.mkOption {
        type = lib.types.str;
        description = "Absolute local path to sync.";
      };

      remote = lib.mkOption {
        type = lib.types.str;
        description = "Remote path relative to the Nextcloud root.";
      };

      dir = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Whether the item is a directory.";
      };

      checkCmd = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "Optional shell command receiving the local file path as $1; defaults to checking that the file exists.";
      };
    };
  };

  itemCalls = lib.concatStringsSep "\n" (
    lib.mapAttrsToList (
      name: item:
      let
        isDir = item.dir;
        src = if isDir then item.local else dirOf item.local;
        dst = "nextcloud:${if isDir then item.remote else dirOf item.remote}";
        file = if isDir then "" else baseNameOf item.local;
        hash = builtins.substring 0 12 (builtins.hashString "sha256" "${src}\t${dst}");
      in
      ''
        # shellcheck disable=SC2016
        sync_item ${
          lib.escapeShellArgs [
            name
            src
            dst
            file
            hash
            (if item.checkCmd != null then item.checkCmd else "")
          ]
        } || failed=1''
    ) cfg.items
  );

  syncScript = pkgs.writeShellApplication {
    name = "nextcloud-sync";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.libnotify
      pkgs.rclone
      pkgs.sqlite
    ];
    text = ''
      ${builtins.readFile ./sync.sh}

      failed=0
      ${itemCalls}
      exit "$failed"
    '';
  };
in

{
  options.profiles.nextcloud-sync = {
    enable = lib.mkEnableOption "Sync selected files and directories with Nextcloud";

    url = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "WebDAV URL for the Nextcloud instance.";
    };

    user = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Nextcloud username for WebDAV authentication.";
    };

    passwordFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = "Path to a file containing the Nextcloud password.";
    };

    backupRemote = lib.mkOption {
      type = lib.types.str;
      default = ".backups";
      description = "Remote backup directory relative to the Nextcloud root.";
    };

    items = lib.mkOption {
      type = lib.types.attrsOf itemType;
      default = { };
      description = "Files and directories to bidirectionally sync with Nextcloud.";
    };
  };

  config = lib.mkIf (cfg.enable && hasConfig) {
    systemd.user.services.nextcloud-sync = {
      Unit = {
        Description = "Bidirectionally sync files with Nextcloud";
        After = [
          "network-online.target"
          "sops-nix.service"
        ];
        Wants = [
          "network-online.target"
          "sops-nix.service"
        ];
      };
      Service = {
        Type = "oneshot";
        Environment = [
          "RCLONE_CONFIG_NEXTCLOUD_TYPE=webdav"
          "RCLONE_CONFIG_NEXTCLOUD_URL=${cfg.url}"
          "RCLONE_CONFIG_NEXTCLOUD_VENDOR=nextcloud"
          "RCLONE_CONFIG_NEXTCLOUD_USER=${cfg.user}"
          "NEXTCLOUD_PASSWORD_FILE=${toString cfg.passwordFile}"
          "BISYNC_WORKDIR=${config.xdg.cacheHome}/rclone/bisync"
          "BACKUP_LOCAL=${config.xdg.stateHome}/nextcloud-sync/backups"
          "BACKUP_REMOTE=nextcloud:${cfg.backupRemote}"
        ];
        ExecStart = lib.getExe syncScript;
      };
    };

    systemd.user.timers.nextcloud-sync = {
      Unit.Description = "Periodic Nextcloud sync";
      Timer = {
        OnBootSec = "2m";
        OnUnitActiveSec = "2m";
        Persistent = true;
      };
      Install.WantedBy = [ "timers.target" ];
    };
  };
}
