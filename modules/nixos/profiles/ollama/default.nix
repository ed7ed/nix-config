{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.profiles.ollama;

  pkgsCuda = import inputs.nixpkgs {
    system = pkgs.stdenv.hostPlatform.system;
    config.allowUnfree = true;
  };

  ollamaPackage = if cfg.cudaSupport then pkgsCuda.ollama-cuda else pkgs.ollama;
in

{
  options.profiles.ollama = {
    enable = lib.mkEnableOption "Enable local Ollama LLM service";

    cudaSupport = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Enable NVIDIA CUDA acceleration for Ollama.";
    };

    offline = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Block all outbound network access for ollama.service via systemd IP filtering.
        Enable only after required models have been pulled (and clear services.ollama.loadModels).
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = !(cfg.offline && config.services.ollama.loadModels != [ ]);
        message = "profiles.ollama.offline cannot be enabled while services.ollama.loadModels is non-empty (ollama pull requires network access).";
      }
    ];

    nix.settings = lib.mkIf cfg.cudaSupport {
      extra-substituters = [
        "https://cache.nixos-cuda.org"
      ];
      extra-trusted-public-keys = [
        "cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M="
      ];
    };

    services.ollama = {
      enable = true;
      package = lib.mkDefault ollamaPackage;
      environmentVariables = {
        OLLAMA_CONTEXT_LENGTH = "32768";
        OLLAMA_FLASH_ATTENTION = lib.mkDefault "1";
        OLLAMA_KEEP_ALIVE = lib.mkDefault "45m";
        OLLAMA_KV_CACHE_TYPE = lib.mkDefault "q8_0";
        OLLAMA_NO_CLOUD = "1";
      };
    };

    # Apply OLLAMA_NO_CLOUD to interactive CLI invocations as well, not just ollama.service.
    environment.variables.OLLAMA_NO_CLOUD = "1";

    systemd.services.ollama.serviceConfig = lib.mkIf cfg.offline {
      IPAddressDeny = "any";
      IPAddressAllow = "localhost";
    };
  };
}
