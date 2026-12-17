{
  flake.modules.homeManager.tmux-personal =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      tmuxPackage = import ../../packages/tmux-pane-borders.nix { inherit pkgs; };
      renamePopup = pkgs.writeShellScript "tmux-rename-popup" (
        builtins.readFile ../../home/tmux/rename-popup.bash
      );
      tmuxFleet = pkgs.callPackage ../../packages/tmux-fleet.nix { };
      tmuxFleetPlugin = pkgs.tmuxPlugins.mkTmuxPlugin {
        pluginName = "tmux-fleet";
        version = "0.1.0";
        src = ../../home/tmux/tmux-fleet-plugin;
        postInstall = ''
          substituteInPlace "$target/tmux_fleet.tmux" \
            --replace-fail '@tmuxFleetSwitch@' "$target/tmux_fleet_switch"
          substituteInPlace "$target/tmux_fleet_switch" \
            --replace-fail '@tmuxFleet@' '${tmuxFleet}/bin/tmux-fleet'
          chmod +x "$target/tmux_fleet.tmux" "$target/tmux_fleet_switch"
        '';
      };
      sshCommand =
        if pkgs.stdenv.hostPlatform.isDarwin then "/usr/bin/ssh" else "${pkgs.openssh}/bin/ssh";
      fleetFzf = pkgs.writeShellScript "fleet-fzf" ''
        exec ${pkgs.fzf}/bin/fzf --color=${
          lib.escapeShellArg (
            lib.concatStringsSep "," (
              lib.mapAttrsToList (name: color: "${name}:${color}") config.programs.fzf.colors
            )
          )
        } "$@"
      '';
      tmuxFleetConfig = pkgs.writeText "tmux-fleet-config.json" (
        builtins.toJSON {
          ssh_targets = config.home-config-manager.tmuxFleetSshTargets;
          tmux_command = "${tmuxPackage}/bin/tmux";
          fzf_command = "${fleetFzf}";
          ssh_command = sshCommand;
          false_command = "${pkgs.coreutils}/bin/false";
        }
        + "\n"
      );
    in
    {
      stylix.targets.fzf.enable = lib.mkDefault true;
      programs.tmux = {
        enable = true;
        package = tmuxPackage;
        clock24 = true;
        keyMode = "vi";
        mouse = true;
        historyLimit = 50000;

        # Use C-Space as prefix (ergonomic, no conflicts with shell/terminal/neovim)
        prefix = "C-Space";

        # Essential modern plugins
        plugins = with pkgs.tmuxPlugins; [
          # Core functionality
          sensible
          pain-control
          vim-tmux-navigator

          # Session management and persistence
          resurrect
          continuum
          session-wizard

          # Enhanced user experience with FZF
          tmux-fzf
          extrakto
          fzf-tmux-url

          # Visual feedback and status
          battery

          # Clipboard integration
          yank

          # Vimium/easymotion-like hints for quick text selection
          tmux-thumbs

          tmuxFleetPlugin
        ];

        # Use an immutable, cross-platform shell path (there is no /bin/zsh on NixOS)
        shell = "${pkgs.zsh}/bin/zsh";

        extraConfig = ''
          set -g @cb_tmux_config ${builtins.toJSON "${config.xdg.configHome}/tmux/tmux.conf"}
          set -g @cb_tmux_which_key ${builtins.toJSON "${config.xdg.configHome}/tmux/which-key-init.tmux"}
          set -g @cb_tmux_rename_popup ${builtins.toJSON "${renamePopup}"}
          set -g @cb_tmux_fleet 1
          ${config.lib.stylix.render (builtins.readFile ../../home/tmux/tmux.conf)}
        ''
        + lib.optionalString pkgs.stdenv.hostPlatform.isLinux (
          "\n"
          + config.lib.stylix.render ''
            # Hide tmux pane borders (without resizing panes) when the terminal
            # loses focus so an unfocused terminal does not compete with Niri's
            # active window border. Fixed hook indices keep reloads idempotent.
            set -g pane-border-style '#{?#{m:*focused*,#{client_flags}},fg=@paneBorder@,fg=@base00@}'
            set -g pane-active-border-style '#{?#{m:*focused*,#{client_flags}},fg=@paneActiveBorder@,fg=@base00@}'
            set -g pane-border-format '#[align=centre]#{?#{&&:#{pane_active},#{m:*focused*,#{client_flags}}},#[bg=@base00@#,fg=@primaryAccent@#,bold]  #{=/24/…:pane_title}  #{?#{e|>=|:#{pane_width},52},#[fg=@dimNeutral@#,nobold]· #{=/20/…;b:pane_current_path}  ,},#[bg=@base00@#,fg=@dimNeutral@]  #{=/24/…:pane_title}  }'
            set-hook -g 'client-focus-in[943]' 'refresh-client -t "#{hook_client}"'
            set-hook -g 'client-focus-out[943]' 'refresh-client -t "#{hook_client}"'
          ''
        );
      };

      # Pre-generated which-key menu (generated from which-key-config.yaml via build.py)
      xdg.configFile."tmux/which-key-init.tmux".text = config.lib.stylix.render (
        builtins.readFile ../../home/tmux/which-key-init.tmux
      );

      xdg.configFile."tmux-fleet/config.json".source = tmuxFleetConfig;

      # Stable path used by foreground SSH commands across Darwin and NixOS profiles.
      home.file.".local/libexec/tmux-fleet".source = "${tmuxFleet}/bin/tmux-fleet";

      systemd.user.services.tmux-fleet = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
        Unit = {
          Description = "tmux-fleet SSH connection and session inventory";
          X-Restart-Triggers = [ tmuxFleetConfig ];
        };
        Service = {
          Environment = [ "TMUX_FLEET_CONFIG=${tmuxFleetConfig}" ];
          ExecStart = "${tmuxFleet}/bin/tmux-fleet daemon";
          Restart = "on-failure";
          RestartSec = 1;
          KillMode = "process";
          TimeoutStopSec = 5;
        };
        Install.WantedBy = [ "default.target" ];
      };

      launchd.agents.tmux-fleet = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
        enable = true;
        config = {
          ProgramArguments = [
            "${tmuxFleet}/bin/tmux-fleet"
            "daemon"
          ];
          EnvironmentVariables.TMUX_FLEET_CONFIG = "${tmuxFleetConfig}";
          KeepAlive = true;
          RunAtLoad = true;
          ProcessType = "Background";
          ThrottleInterval = 2;
          AbandonProcessGroup = true;
          StandardOutPath = "/dev/null";
          StandardErrorPath = "/dev/null";
        };
      };

      # Install required dependencies
      home.packages = with pkgs; [
        tmuxFleet
        fzf
        ripgrep
        fd
        bat
        jq
        python313
        # Keep Alacritty's TERM entry available on SSH destinations
        alacritty.terminfo
        coreutils
        git
      ];
    };
}
