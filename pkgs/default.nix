pkgs:
let
  myPkgs = {
    agy = pkgs.callPackage ./agy { };
    desktop-apps = pkgs.callPackage ./desktop-apps { inherit (myPkgs) wm-tools; };
    dev-tools = pkgs.callPackage ./dev-tools { };
    erun = pkgs.callPackage ./erun { inherit (myPkgs) beam29; };
    fzf-tools = pkgs.callPackage ./fzf-tools { inherit (myPkgs) wm-tools; };
    greetd-nixos = pkgs.callPackage ./greetd-nixos { };
    linguist-shell = pkgs.callPackage ./linguist-shell { };
    nvim-highlight = pkgs.callPackage ./nvim-highlight { };
    walker-tools = pkgs.callPackage ./walker-tools { };
    wm-tools = pkgs.callPackage ./wm-tools { };

    google-cloud-sdk-with-gke = pkgs.google-cloud-sdk.withExtraComponents [
      pkgs.google-cloud-sdk.components.gke-gcloud-auth-plugin
    ];

    # Due to nix build system restrictions (as a core feature), "source" info is stripped from
    # *.beam  files by default. Remove the default "deterministic" erlang build flag to privent the
    # compiler from stripping this meta info, which is required by elixir lsp for stdlib source
    # detection (located at /build/source).
    #
    # This can be use in conjuction with "oneshot nixos systemd" service to create a symlink to
    # elixir sources, such as `ln -sf ${pkgs.beam29.elixir.src} /build/source`.
    #
    # Verify path: `elixir -e 'IO.inspect :code.lib_dir(:elixir)`.
    # Verify meta: `elixir -e 'IO.inspect Enum.module_info(:compile)`.
    elixir = pkgs.beam29Packages.elixir_1_20.overrideAttrs (old: {
      env = (old.env or { }) // {
        ERL_COMPILER_OPTIONS = "[debug_info]";
      };
      dontStrip = true;
    });

    beam29 = pkgs.beam29Packages.overrideScope (final: prev: { inherit (myPkgs) elixir; });
  };
in
myPkgs
