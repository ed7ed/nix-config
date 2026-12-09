{
  description = ''
    Nixos and home manager configuration for linux.
  '';

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    home-manager.url = "github:nix-community/home-manager";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";
    obscure.url = "git+ssh://git@github.com/ed7ed/obscure.git";
    nixos-plymouth-theme.url = "github:ed7ed/nixos-plymouth-theme/main";
    nixos-plymouth-theme.inputs.nixpkgs.follows = "nixpkgs";
    sops-nix.url = "github:Mic92/sops-nix";
    sops-nix.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs =
    {
      home-manager,
      nixpkgs,
      self,
      sops-nix,
      ...
    }@inputs:
    let
      inherit (self) outputs;
      forAllSystems = nixpkgs.lib.genAttrs systems;
      lib = nixpkgs.lib.extend (import ./lib);
      systems = [ "x86_64-linux" ];
      userNames = [
        "ed7ed"
      ];

      availableThemes = [
        "catppuccin-latte"
        "tokyo-night"
      ];

      hosts = builtins.attrNames (
        lib.filterAttrs (_: type: type == "directory") (builtins.readDir ./nixos)
      );

      # Shared home manager arguments used by both nixos integration and standalone outputs.
      mkHomeConfigArgs =
        {
          colorTheme,
          hostName,
          userName,
        }:
        {
          extraSpecialArgs = {
            inherit
              colorTheme
              inputs
              outputs
              userName
              hostName
              ;

            lib = lib.extend (_: _: home-manager.lib);
          };

          modules = [
            ./home/hypr.nix
            inputs.obscure.homeManagerModules.default
            inputs.sops-nix.homeManagerModules.sops
            (
              { config, ... }:
              {
                sops.age.keyFile = "${config.home.homeDirectory}/.config/sops/age/keys.txt";
              }
            )
          ];
        };

      # Generators.
      makeNixosConfig =
        args@{
          colorTheme,
          hostName,
          userName,
        }:
        let
          hm = mkHomeConfigArgs args;
        in
        nixpkgs.lib.nixosSystem {
          specialArgs = {
            inherit
              colorTheme
              hostName
              inputs
              lib
              outputs
              self
              userName
              ;
          };
          modules = [
            ./nixos/configuration.nix
            inputs.obscure.nixosModules.default
            sops-nix.nixosModules.sops
            home-manager.nixosModules.home-manager
            {
              sops.age.keyFile = "/var/lib/sops-nix/key.txt";

              home-manager = {
                useUserPackages = true;
                backupFileExtension = "backup";
                inherit (hm) extraSpecialArgs;
                users.${userName}.imports = hm.modules ++ [
                  (
                    { osConfig, ... }:
                    {
                      profiles.laptop.enable = lib.mkDefault osConfig.profiles.laptop.enable;
                      ui.scale = lib.mkDefault osConfig.ui.scale;
                    }
                  )
                ];
              };
            }
          ];
        };

      makeHomeConfig =
        {
          system ? "x86_64-linux",
          pkgs ? nixpkgs.legacyPackages.${system},
          colorTheme,
          userName,
          hostName,
        }:
        let
          hm = mkHomeConfigArgs {
            inherit colorTheme hostName userName;
          };
          nixosConfig = outputs.nixosConfigurations."${hostName}+${userName}+${colorTheme}" or null;
        in
        home-manager.lib.homeManagerConfiguration {
          inherit pkgs;
          inherit (hm) extraSpecialArgs;
          modules =
            hm.modules
            ++ lib.optional (nixosConfig != null) {
              profiles.laptop.enable = lib.mkDefault nixosConfig.config.profiles.laptop.enable;
              ui.scale = lib.mkDefault nixosConfig.config.ui.scale;
            };
        };

      commonModules = lib.importModulesDeep { path = ./modules/common; };

    in

    {
      packages = forAllSystems (
        system:
        nixpkgs.lib.filterAttrs (_: nixpkgs.lib.isDerivation) (
          import ./pkgs (
            import nixpkgs {
              inherit system;
              config.allowUnfree = true;
            }
          )
        )
      );
      formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.nixfmt);
      overlays = import ./overlays { inherit inputs; };
      nixosModules = commonModules // lib.importModulesDeep { path = ./modules/nixos; };
      homeManagerModules = commonModules // lib.importModulesDeep { path = ./modules/home-manager; };

      # Dynamically generate the cartesian product of hosts, users, and themes.
      # You can run a configuration, as "make nixos honeycub+ed7ed+catppuccin-latte".
      nixosConfigurations = builtins.listToAttrs (
        lib.flatten (
          map (
            hostName:
            map (
              userName:
              map (
                colorTheme:
                lib.nameValuePair "${hostName}+${userName}+${colorTheme}" (makeNixosConfig {
                  inherit
                    colorTheme
                    userName
                    hostName
                    ;
                })
              ) availableThemes
            ) userNames
          ) hosts
        )
      );

      # Dynamically generate home manager configs for all available users and themes.
      # You can run a configuration, as "make home honeycub+ed7ed+catppuccin-latte".
      homeConfigurations = builtins.listToAttrs (
        lib.flatten (
          map (
            hostName:
            map (
              userName:
              map (
                colorTheme:
                lib.nameValuePair "${hostName}+${userName}+${colorTheme}" (makeHomeConfig {
                  inherit colorTheme userName hostName;
                })
              ) availableThemes
            ) userNames
          ) hosts
        )
      );
    };
}
