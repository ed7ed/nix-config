# Usage: sudo systemctl [start|stop] wg-quick-wg0

{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.profiles.vpn.wireguard-client;
  hasConfig = cfg.serverPublicKey != null && cfg.privateKeyFile != null && cfg.endpointFile != null;
  hasIpv6 = lib.any (lib.hasInfix ":") cfg.address;
in

{
  options.profiles.vpn.wireguard-client = {
    enable = lib.mkEnableOption "Enable wireguard vpn client";

    interfaceName = lib.mkOption {
      type = lib.types.str;
      default = "wg0";
      description = "Name of the wireguard network interface.";
    };

    autostart = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Whether to start the wireguard interface automatically on boot.";
    };

    address = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Ip addresses assigned to the wireguard interface.";
    };

    dns = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Dns servers configured for the wireguard interface.";
    };

    serverPublicKey = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Public key of the wireguard peer.";
    };

    privateKeyFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = "Path to the wireguard private key file.";
    };

    endpointFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = "Path to a file containing the wireguard peer endpoint (host:port).";
    };
  };

  config = lib.mkIf (cfg.enable && hasConfig) {
    networking.wg-quick.interfaces.${cfg.interfaceName} = {
      inherit (cfg)
        autostart
        address
        dns
        privateKeyFile
        ;

      peers = [
        {
          publicKey = cfg.serverPublicKey;
          allowedIPs = [ "0.0.0.0/0" ];
          persistentKeepalive = 25;
        }
      ];

      postUp = ''
        ${pkgs.wireguard-tools}/bin/wg set ${cfg.interfaceName} peer "${cfg.serverPublicKey}" endpoint "$(cat ${cfg.endpointFile})"
      ''
      + lib.optionalString (!hasIpv6) ''
        ${pkgs.iproute2}/bin/ip -6 rule del priority 1001 2>/dev/null || true
        ${pkgs.iproute2}/bin/ip -6 rule del priority 1000 2>/dev/null || true
        ${pkgs.iproute2}/bin/ip -6 rule add priority 1000 to fe80::/10 lookup main || true
        ${pkgs.iproute2}/bin/ip -6 rule add priority 1001 from all unreachable || true
      '';

      postDown = lib.optionalString (!hasIpv6) ''
        ${pkgs.iproute2}/bin/ip -6 rule del priority 1001 2>/dev/null || true
        ${pkgs.iproute2}/bin/ip -6 rule del priority 1000 2>/dev/null || true
      '';
    };
  };
}
