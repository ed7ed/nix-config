{
  lib,
  config,
  pkgs,
  ...
}:

let
  cfg = config.profiles.dev;
  agentsMd = ./agents/AGENTS.md;
  agyWrapped = pkgs.writeShellApplication {
    name = "agy";
    text = ''
      exec ${lib.getExe pkgs.antigravity-cli} --settings ${./agy/settings.json} "$@"
    '';
  };
in

{
  options.profiles.dev = {
    enable = lib.mkEnableOption "Enable programming settings";
  };

  config = lib.mkIf cfg.enable {
    profiles.lazysql.enable = true;

    nixpkgs.allowedUnfree = [
      "antigravity-cli"
      "ngrok"
      "terraform"
      "vagrant"
    ];

    home = {
      packages = with pkgs; [
        age
        agyWrapped
        bash-language-server
        beam29.elixir
        beam29.elixir-ls
        beam29.erlang
        beam29.expert
        beam29.rebar
        beam29.rebar3
        buf # work with protobuf apis
        dev-tools # see dev-tools/default.nix
        dive # visualize docker container
        docker-compose
        entr # watch for file changes (e.g., echo my_script.exs | entr -c elixir my_script.exs)
        erun # elixir script interface
        fennel-ls
        figlet # generate art-ascii from text
        fnlfmt # fennel formatter
        gettext
        git-crypt
        gnat
        gnumake # make
        go
        golangci-lint
        gomodifytags
        google-cloud-sdk-with-gke
        google-cloud-sql-proxy
        gopls # go lsp
        gore
        gotests
        gotools
        graphviz
        grpc-gateway
        html-tidy
        inotify-tools # required by elixir
        jq # cli json processor
        js-beautify
        krew # kubernetes plugin manager (usage: krew install oidc-login)
        kubectl
        kustomize_4
        lazydocker
        lcov # code coverage tool that enhances gnu gcov
        libxml2 # xmllint
        lua-language-server
        lua51Packages.fennel
        lua51Packages.lua
        mbake # makefile formatter
        mermaid-cli
        nixd # nix lsp
        nixfmt # nix formatter
        nodejs # javascript/typescript interpreter
        opencode
        openssl
        pandoc # convert/generate documents in different formats
        pgformatter # sql formatter
        pkg-config
        prettier
        prettier-plugin-tailwindcss
        prettierd
        protobuf
        protoc-gen-go
        protoc-gen-go-grpc
        pyright # python formatter
        python3
        rlwrap # wraps command with completion
        sbcl
        schemacrawler # generate graphs from sql databases
        shellcheck
        shfmt # shell files formatter
        skaffold
        sops
        sqlite
        ssh-to-age
        stylelint
        stylua
        texliveFull
        tree-sitter
        typescript
        typescript-language-server
        vscode-langservers-extracted # cssls
        watchman # required by elixir
        xxd # convert string to hex
        yamllint
        yapf
        yarn
        yq-go
        zig
        zk
      ];

      file = {
        ".gemini/config/AGENTS.md".source = agentsMd;
      };

      sessionPath = [
        "$HOME/go/bin"
        "$HOME/.krew/bin"
      ];

      sessionVariables = {
        ERL_AFLAGS = "-kernel shell_history enabled"; # iex history
      };
    };

    xdg.configFile = {
      "clang-format/clang-format".source = ./clang-format/clang-format;
      "eslint/eslintrc.json".source = ./eslint/eslintrc.json;
      "agents/AGENTS.md".source = agentsMd;
      "opencode/AGENTS.md".source = agentsMd;
      "opencode/opencode.jsonc".source = ./opencode/opencode.jsonc;
      "opencode/plugins/notify.js".source = ./opencode/plugins/notify.js;
      "prettier/prettier.config.js".source = ./prettier/prettier.config.js;
      "stylua/stylua.toml".source = ./stylua/stylua.toml;
      "yamllint/config.yaml".source = ./yamllint/config.yaml;
    };

    programs.zsh = {
      initContent = ''
        nixdevelop() {
          nix develop "$@" --command "$SHELL"
        }

        nixshell() {
          nix-shell "$@" --command "$SHELL"
        }
      '';

      shellAliases = {
        psqldev = "${pkgs.postgresql}/bin/psql -U postgres";
        urldecode = "${lib.getExe pkgs.python3} -c 'import sys, urllib.parse as ul; print(ul.unquote_plus(sys.stdin.read()))'";
        urlencode = "${lib.getExe pkgs.python3} -c 'import sys, urllib.parse as ul; print(ul.quote_plus(sys.stdin.read()))'";
        sqlite3 = "${lib.getExe pkgs.rlwrap} ${lib.getExe pkgs.sqlite}";
        nixrepl = "nix repl --file ${pkgs.path}";

        mixcheck = lib.concatStringsSep " && " [
          "mix deps.get --check-locked"
          "mix hex.audit"
          "mix deps.unlock --check-unused"
          "mix deps.audit --ignore-advisory-ids GHSA-4g2h-vm7x-747c"
          "mix format --check-formatted"
          "mix compile --all-warnings --warning-as-errors"
          "npm run prettier-fix --prefix assets"
          "MIX_ENV=test mix ecto.drop"
          "MIX_ENV=test mix ecto.create"
          "MIX_ENV=test mix ecto.migrate"
          "MIX_ENV=test mix ecto.rollback --all"
          "mix credo --all"
          "mix sobelow --config"
          "mix dialyzer --format github"
          "MIX_ENV=test mix test"
        ];

        mixsetup = "MIX_ENV=test mix ecto.drop && MIX_ENV=test mix ecto.create && MIX_ENV=test mix ecto.migrate";
        mixtest = "MIX_ENV=test mix test";
      };
    };
  };
}
