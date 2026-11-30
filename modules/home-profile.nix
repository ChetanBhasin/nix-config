{ config, inputs, ... }:
let
  modules = config.flake.modules;
in
{
  flake.modules.homeManager.personal =
    {
      config,
      pkgs,
      lib,
      ...
    }:
    with lib;
    let
      cfg = config.home-config-manager;
      lazyjjJj = pkgs.writeShellScript "lazyjj-jj" ''
        exec ${lib.getExe pkgs.jujutsu} \
          --config lazyjj.diff-format=git \
          --config lazyjj.layout=horizontal \
          --config lazyjj.layout-percent=30 \
          --config 'lazyjj.highlight-color="${config.lib.stylix.palette.primarySurface}"' \
          --config 'lazyjj.keybinds.log_tab.open-files=["enter", "o"]' \
          "$@"
      '';
      lazyjj = pkgs.writeShellScriptBin "lazyjj" ''
        exec ${lib.getExe pkgs.lazyjj} --jj-bin ${lazyjjJj} "$@"
      '';
      slackOfficialCli = pkgs.callPackage ../packages/slack-official-cli.nix { };
      slackTui = pkgs.callPackage ../packages/slack-tui.nix { };
      zen = pkgs.callPackage ../packages/zen.nix { };
    in
    {
      options.home-config-manager = {
        includeFonts = lib.mkEnableOption "fonts";
        isDarwin = lib.mkEnableOption "include darwin configuration";
        enableExtras = lib.mkEnableOption "enable extra packages";
        enableHyprland = lib.mkEnableOption "Hyprland desktop session";
        tmuxFleetSshTargets = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "Configured tmux-fleet SSH inventory destinations";
        };
      };

      imports = [
        modules.homeManager.theme
        modules.homeManager.personal-app-themes
        modules.homeManager.terminal-personal
        modules.homeManager.neovim-personal
        modules.homeManager.tmux-personal
        modules.homeManager.telegram
        modules.homeManager.zen
        modules.homeManager.karabiner
        modules.homeManager.hyprland
        modules.homeManager.quickshell
      ];

      config = {
        programs.neovim.extraPackages = [ lazyjj ];
        stylix = {
          enable = true;
          targets = {
            alacritty.enable = true;
            bat.enable = true;
            fzf.enable = true;
            starship.enable = true;
            fontconfig.enable = pkgs.stdenv.hostPlatform.isLinux;
            gtk.enable = cfg.enableHyprland;
            qt.enable = cfg.enableHyprland;
          };
        };
        fonts.fontconfig = lib.mkIf cfg.includeFonts { enable = true; };

        home.file."Pictures/Wallpapers/current.png" = lib.mkIf (config.stylix.image != null) {
          source = config.stylix.image;
        };

        launchd.agents.wallpaper =
          lib.mkIf (pkgs.stdenv.hostPlatform.isDarwin && config.stylix.image != null)
            {
              enable = true;
              config = {
                ProgramArguments = [
                  "/usr/bin/osascript"
                  "-l"
                  "JavaScript"
                  "${../home/wallpapers/set-wallpaper.js}"
                  (toString config.stylix.image)
                ];
                RunAtLoad = true;
                StartInterval = 30;
                ProcessType = "Background";
              };
            };

        home.packages =
          with pkgs;
          [
            # User-specific CLI tools
            hl-log-viewer
            bazelisk
            duckdb
            gh
            bitwarden-cli
            slackOfficialCli
            slackTui

            # Cross-platform desktop applications
            firefox
            google-chrome
            lens
            obsidian
            slack

            # User shell and terminal utilities
            zsh-completions
            carapace
            jj-starship

            # Enhanced CLI Tools (user-specific)
            ripgrep # Better grep
            eza # Better ls
            fd # Better find
            dust # Better du
            duf # Better df
            procs # Better ps

            # Development Utilities (user-specific)
            nixfmt
            tokei # Code statistics
            hyperfine # Benchmarking
            sccache # Compilation cache
            samply # Sampling profiler

            # Python ecosystem (user-specific)
            poetry
            python313Packages.pipx
            python313Packages.virtualenv

            # File Format and Data Processing (user-specific)
            sops
            poppler-utils

            # Compression and Archive Tools (user-specific)
            gzip

            # Version Control and Project Management (user-specific)
            jujutsu
            lazyjj
            gitoxide

            # System Utilities (user-specific)
            cachix
            pv
            tldr
            watch

            # Other development tools (user-specific)
            gnuplot
            graphviz
            awscli2
            kubelogin-oidc # Provides the kubectl oidc-login plugin
            openbao
            gawk
            gettext
            gnupg
            wasm-pack

            # File format utilities (user-specific)
            sqlx-cli

          ]
          ++ lib.optionals cfg.includeFonts [
            nerd-fonts.symbols-only
          ]
          ++ lib.optionals cfg.enableExtras [
            # Extra packages when enableExtras is true
            beamPackages.elixir
            beamPackages.rebar3
            beamPackages.erlang
            ngrok
            flyctl
            nodenv
            discord
            proton-pass
            proton-vpn
            protonmail-desktop
            signal-desktop
            spotify
          ]
          ++ lib.optionals (cfg.enableExtras && pkgs.stdenv.hostPlatform.isLinux) [
            figma-linux
            ticktick
            yubioath-flutter
          ]
          ++ lib.optionals pkgs.stdenv.hostPlatform.isDarwin [
            # Darwin-specific packages that need special handling
            pam-reattach
            libiconv
            vlc-bin
          ]
          ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [
            # Linux-specific packages
            systemd
            vlc
            openlogi
            zen
          ];

        home.stateVersion = "23.05";
      };
    };
}
