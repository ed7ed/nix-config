{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.profiles.secrets;

  initKeyring = pkgs.writeShellApplication {
    name = "init-unencrypted-keyring";
    runtimeInputs = [ pkgs.coreutils ];
    text = builtins.readFile ./init-keyring.sh;
  };
in

{
  options.profiles.secrets = {
    enable = lib.mkEnableOption "Enable secrets settings";
  };

  config = lib.mkIf cfg.enable {
    programs.gpg = {
      enable = true;
    };

    home.sessionVariables = {
      "SSH_ASKPASS" = "${lib.getExe pkgs.lxqt.lxqt-openssh-askpass}";
    };

    services.gpg-agent = {
      enable = true;
      pinentry.package = pkgs.pinentry-gnome3;
      enableSshSupport = true;
    };

    programs.ssh = {
      enable = true;
      enableDefaultConfig = false;

      settings."*" = {
        addKeysToAgent = "yes";
        compression = false;
        controlMaster = "no";
        controlPath = "~/.ssh/master-%r@%n:%p";
        controlPersist = "no";
        forwardAgent = false;
        hashKnownHosts = false;
        identityFile = "~/.ssh/id_ed25519";
        serverAliveCountMax = 3;
        serverAliveInterval = 0;
        userKnownHostsFile = "~/.ssh/known_hosts";
      };
    };

    # Bootstrap unencrypted defaults and login keyrings.
    home.activation.unencryptedKeyring = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      $DRY_RUN_CMD ${lib.getExe initKeyring} "${config.xdg.dataHome}/keyrings"
    '';
  };
}
