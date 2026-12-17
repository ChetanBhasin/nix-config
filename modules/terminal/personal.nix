{
  flake.modules.homeManager.terminal-personal =
    { config, pkgs, ... }:
    let

      # Keep escape-sequence keybindings independent of TOML string quoting.
      esc = builtins.fromJSON ''"\u001b"'';

      # Encode Cmd+1..9 with CSI-u on both platforms (Alacritty maps "Command" to
      # Super on Linux). Tmux normalizes Super+number to Alt+number, which would
      # collide with session shortcuts, so both platforms emit Ctrl+Shift+number.
      multiplexerTabBindings = builtins.genList (
        n:
        let
          num = n + 1;
          codepoint = 49 + n;
        in
        {
          key = "Key${toString num}";
          mods = "Command";
          chars = "${esc}[${toString codepoint};6u";
        }
      ) 9;

      # Both platforms keep physical Ctrl as Control (macOS via Karabiner's
      # terminal exception, Linux without swapping Ctrl/Super). macOS keeps its
      # Command-layer Alacritty actions alongside Karabiner's Ctrl+Shift+C/V;
      # Linux uses standard Ctrl+Shift+C/V/N and Ctrl+=/-/0 so every raw Ctrl
      # sequence reaches the shell/tmux/nvim unmodified.
      platformBindings =
        if pkgs.stdenv.hostPlatform.isDarwin then
          [
            {
              key = "K";
              mods = "Command";
              action = "ClearHistory";
            }
            {
              key = "N";
              mods = "Command";
              action = "SpawnNewInstance";
            }
            {
              key = "W";
              mods = "Command";
              action = "Quit";
            }
            {
              key = "C";
              mods = "Command";
              action = "Copy";
            }
            {
              key = "V";
              mods = "Command";
              action = "Paste";
            }
            {
              key = "Plus";
              mods = "Command";
              action = "IncreaseFontSize";
            }
            {
              key = "Minus";
              mods = "Command";
              action = "DecreaseFontSize";
            }
            {
              key = "Key0";
              mods = "Command";
              action = "ResetFontSize";
            }
          ]
        else
          [
            {
              key = "N";
              mods = "Control|Shift";
              action = "SpawnNewInstance";
            }
            {
              key = "C";
              mods = "Control|Shift";
              action = "Copy";
            }
            {
              key = "V";
              mods = "Control|Shift";
              action = "Paste";
            }
            {
              key = "+";
              mods = "Control";
              action = "IncreaseFontSize";
            }
            {
              key = "=";
              mods = "Control";
              action = "IncreaseFontSize";
            }
            {
              key = "-";
              mods = "Control";
              action = "DecreaseFontSize";
            }
            {
              key = "0";
              mods = "Control";
              action = "ResetFontSize";
            }
          ];
    in
    {
      programs.direnv.enable = true;
      programs.direnv.enableZshIntegration = true;
      programs.direnv.nix-direnv.enable = true;

      programs.zoxide = {
        enable = true;
        enableZshIntegration = true;
      };

      programs.starship = {
        enable = true;
        enableZshIntegration = true;
        settings = {
          # General settings
          add_newline = true;
          scan_timeout = 10;

          # Custom format - directory and git first, then languages
          format = builtins.concatStringsSep "" [
            "$time"
            "$directory"
            "$custom"
            "$nix_shell"
            "$rust"
            "$python"
            "$nodejs"
            "$golang"
            "$docker_context"
            "$jobs"
            "$cmd_duration"
            "$line_break"
            "$character"
          ];

          # Right side - less important context (kubernetes, aws)
          right_format = builtins.concatStringsSep "" [ "$kubernetes" ];

          # Character/prompt
          character = {
            success_symbol = "[➜](bold fg:base0b)";
            error_symbol = "[➜](bold fg:base08)";
            vicmd_symbol = "[](bold fg:base0b)";
          };

          # Directory
          directory = {
            truncation_length = 3;
            truncate_to_repo = true;
            style = "bold fg:${config.lib.stylix.palette.primaryAccent}";
          };

          custom = {
            jj = {
              when = "jj-starship detect";
              shell = [ "jj-starship" ];
              format = "$output ";
            };
          };

          # Nix shell indicator
          nix_shell = {
            symbol = "❄️ ";
            style = "bold fg:base0d";
            format = "[$symbol$state( \\($name\\))]($style) ";
          };

          # Command duration
          cmd_duration = {
            min_time = 2000;
            show_milliseconds = false;
            style = "bold fg:base0a";
            format = "[⏱ $duration]($style) ";
          };

          # Jobs indicator
          jobs = {
            symbol = "✦";
            style = "bold fg:base0d";
            threshold = 1;
            format = "[$symbol$number]($style) ";
          };

          # Language-specific modules (compact)
          rust = {
            symbol = "rs ";
            style = "bold fg:base08";
            format = "[$symbol$version]($style) ";
          };

          python = {
            symbol = "py ";
            style = "bold fg:base0a";
            format = "[$symbol$version]($style) ";
          };

          nodejs = {
            symbol = "node ";
            style = "bold fg:base0b";
            format = "[$symbol$version]($style) ";
          };

          golang = {
            symbol = "go ";
            style = "bold fg:base0c";
            format = "[$symbol$version]($style) ";
          };

          # Kubernetes context - compact, right-aligned
          kubernetes = {
            disabled = false;
            symbol = "☸ ";
            style = "dimmed fg:base0d";
            format = "[$symbol$context]($style) ";
          };

          # AWS - compact, right-aligned
          aws = {
            symbol = "aws:";
            style = "dimmed fg:base0a";
            format = "[$symbol$profile]($style) ";
          };

          # Docker
          docker_context = {
            symbol = "docker:";
            style = "bold fg:base0d";
            format = "[$symbol$context]($style) ";
          };

          # Time (disabled by default)
          time = {
            disabled = false;
            format = "[$time]($style) ";
            style = "bold dimmed fg:base03";
          };
        };
      };

      programs.bat = {
        enable = true;
      };

      # Alacritty terminal emulator, installed and configured via nix/home-manager.
      programs.alacritty = {
        enable = true;
        settings = {

          window = {
            dimensions = {
              columns = 150;
              lines = 100;
            };
            padding = {
              x = 8;
              y = 8;
            };
            dynamic_padding = true;
            decorations = "Buttonless";
            option_as_alt = "OnlyLeft";
          };

          cursor = {
            style = {
              shape = "Block";
              blinking = "Off";
            };
            unfocused_hollow = true;
          };

          selection = {
            save_to_clipboard = true;
          };

          scrolling = {
            history = 10000;
            multiplier = 3;
          };

          keyboard.bindings = [
            # Ctrl+Space: send CSI-u so tmux reads C-Space (not C-@/NUL).
            {
              key = "Space";
              mods = "Control";
              chars = "${esc}[32;5u";
            }
            # Shift+Enter: preserve a distinct newline key through tmux and SSH via CSI-u.
            {
              key = "Enter";
              mods = "Shift";
              chars = "${esc}[13;2u";
            }
          ]
          ++ platformBindings
          # Direct tab/window navigation: Cmd+1-9 on both platforms.
          ++ multiplexerTabBindings;
        };
      };
    };
}
