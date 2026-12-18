{
  flake.modules.nixos.niri =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      # Niri owns the graphical session. Enabling it at the NixOS level provides
      # the compositor, its systemd user units (with restartIfChanged = false so
      # rebuilds never kill a live session), xdg-desktop-portal-gnome/gtk, the
      # Nautilus file chooser, polkit and dconf.
      programs.niri.enable = true;

      # hyprlock authenticates through PAM; without this it silently falls back to
      # `su`. The NixOS `programs.hyprlock` module is intentionally NOT used
      # because it also enables a system-level hypridle user unit that collides
      # with the Home Manager one.
      security.pam.services.hyprlock = { };

      # Minimal TTY greeter pinned directly to `niri-session`, which runs through
      # the user's login shell, imports session environment variables into systemd
      # and D-Bus, and manages `niri.service` and `graphical-session.target`.
      services.greetd = {
        enable = true;
        useTextGreeter = true;
        settings.default_session.command = lib.concatStringsSep " " [
          (lib.getExe pkgs.tuigreet)
          "--time"
          "--remember"
          "--cmd ${lib.getExe' pkgs.niri "niri-session"}"
        ];
      };

      # `services.graphical-desktop` renders the localed keyboard config from
      # these options so TUI surfaces (tuigreet, etc.) match Niri.
      # Keep physical Ctrl as Ctrl (matching the macOS Karabiner "Linux shortcuts"
      # profile and tmux/nvim Ctrl+hjkl) and swap Alt/Win so the Logitech ERGO
      # K860 in PC mode matches its Mac labels (ctrl | opt=Alt | cmd=Super).
      # If the keyboard is switched to Mac mode with Fn+O, remove `options`.
      services.xserver.xkb = {
        layout = "us";
        options = "altwin:swap_alt_win";
      };

      # Linux-only UI typography, icons, and dark cursor matching the warm
      # frosted desktop aesthetic without affecting Darwin hosts.
      stylix = {
        cursor.name = "Bibata-Modern-Classic";
        fonts.sansSerif = {
          package = pkgs.inter;
          name = "Inter";
        };
        icons = {
          enable = true;
          package = pkgs.papirus-icon-theme;
          dark = "Papirus-Dark";
          light = "Papirus-Light";
        };
      };

      # SwayOSD privileged backend (for Caps Lock / Num Lock / backlight hooks;
      # grants access to `wheel` users via its shipped polkit rule), GVfs +
      # Sushi (Nautilus Trash/mounts + Quick Look previews), and I2C/DDC/CI for
      # external monitor brightness via ddcutil.
      services.gvfs.enable = true;
      services.gnome.sushi.enable = true;
      hardware.i2c.enable = true;
      systemd.packages = [ pkgs.swayosd ];
      services.dbus.packages = [ pkgs.swayosd ];
      services.udev.packages = [
        pkgs.swayosd
        pkgs.ddcutil
      ];
      environment.systemPackages = [
        pkgs.swayosd
        pkgs.ddcutil
      ];
      systemd.services.swayosd-libinput-backend.wantedBy = [ "graphical.target" ];

      environment.sessionVariables = {
        NIXOS_OZONE_WL = "1";
        ELECTRON_OZONE_PLATFORM_HINT = "auto";
        QT_QPA_PLATFORM = "wayland;xcb";
        XCURSOR_SIZE = toString config.stylix.cursor.size;
      };
    };

  flake.modules.homeManager.niri =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    with lib;
    let
      cfg = config.home-config-manager;
      theme = config.lib.stylix.palette;
      colors = config.lib.stylix.colors;
      tokens = config.lib.stylix.tokens;
      lock = config.lib.stylix.lock;

      hex = colour: removePrefix "#" colour;
      rgb = colour: "rgb(${hex colour})";
      rgba = alpha: colour: "rgba(${hex colour}${alpha})";
      rgbCsv = slot: "${colors."${slot}-rgb-r"}, ${colors."${slot}-rgb-g"}, ${colors."${slot}-rgb-b"}";

      uiFont = config.stylix.fonts.sansSerif.name;

      niriExe = getExe pkgs.niri;
      fuzzelExe = getExe pkgs.fuzzel;
      pwvucontrolExe = getExe pkgs.pwvucontrol;
      overskrideExe = getExe pkgs.overskride;
      swayncClient = getExe' pkgs.swaynotificationcenter "swaync-client";
      swayosdClient = getExe' pkgs.swayosd "swayosd-client";
      wtypeExe = getExe pkgs.wtype;
      pkillExe = getExe' pkgs.procps "pkill";

      brightnessHelper = pkgs.writeShellApplication {
        name = "niri-brightness";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.ddcutil
          pkgs.gawk
          pkgs.swayosd
          pkgs.util-linux
        ];
        text = builtins.readFile ../home/niri/brightness.bash;
      };
      brightnessExe = "${brightnessHelper}/bin/niri-brightness";

      screenshotAnnotate = pkgs.writeShellApplication {
        name = "niri-screenshot-annotate";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.grim
          pkgs.satty
          pkgs.slurp
          pkgs.wl-clipboard
        ];
        runtimeEnv = {
          SLURP_BG = "${hex theme.base00}88";
          SLURP_BORDER = "${hex theme.primaryAccent}ff";
          SLURP_SEL = "${hex theme.primaryAccent}22";
        };
        text = builtins.readFile ../home/niri/screenshot-annotate.bash;
      };
      screenshotAnnotateExe = "${screenshotAnnotate}/bin/niri-screenshot-annotate";

      downloadsFan = pkgs.writeShellApplication {
        name = "niri-downloads-fan";
        runtimeInputs = [
          pkgs.xdg-utils
          pkgs.nautilus
        ];
        text = ''
          exec ${getExe pkgs.python3} ${../home/niri/downloads-fan.py} "$@"
        '';
      };
      downloadsFanExe = "${downloadsFan}/bin/niri-downloads-fan";

      arrangeWindow = pkgs.writeShellApplication {
        name = "niri-arrange-window";
        runtimeInputs = [ pkgs.niri ];
        text = builtins.readFile ../home/niri/arrange-window.bash;
      };
      arrangeExe = "${arrangeWindow}/bin/niri-arrange-window";

      focusOrOpen = pkgs.writeShellApplication {
        name = "niri-focus-or-open";
        runtimeInputs = [
          pkgs.niri
          pkgs.jq
        ];
        text = builtins.readFile ../home/niri/focus-or-open.bash;
      };
      focusOrOpenExe = "${focusOrOpen}/bin/niri-focus-or-open";

      swayncStyle =
        builtins.replaceStrings
          [
            "@uiFont@"
            "@base00Rgb@"
            "@base01Rgb@"
            "@base02Rgb@"
            "@base04Rgb@"
          ]
          [
            uiFont
            (rgbCsv "base00")
            (rgbCsv "base01")
            (rgbCsv "base02")
            (rgbCsv "base04")
          ]
          (config.lib.stylix.render (builtins.readFile ../home/swaync/style.css));

      swayosdStyle = pkgs.writeText "swayosd-style.css" (
        builtins.replaceStrings
          [
            "@uiFont@"
            "@base00Rgb@"
            "@base04Rgb@"
          ]
          [
            uiFont
            (rgbCsv "base00")
            (rgbCsv "base04")
          ]
          (config.lib.stylix.render (builtins.readFile ../home/swayosd/style.css))
      );

      # Declarative macOS-style bottom dock powered by Ironbar (GTK4, tight
      # centered floating pill with Niri layer blur and unified pinned/running
      # app icons).
      ironbarStyle = pkgs.writeText "ironbar-style.css" (
        builtins.replaceStrings
          [
            "@uiFont@"
            "@base00Rgb@"
            "@base01Rgb@"
            "@base07Rgb@"
          ]
          [
            uiFont
            (rgbCsv "base00")
            (rgbCsv "base01")
            (rgbCsv "base07")
          ]
          (config.lib.stylix.render (builtins.readFile ../home/ironbar/style.css))
      );

      dlSlots = range 0 7;
      dlDefaults = {
        dl_empty = "1";
        dl_more_label = "Open in Files";
      }
      // listToAttrs (
        concatMap (i: [
          {
            name = "dl_show_${toString i}";
            value = "0";
          }
          {
            name = "dl_name_${toString i}";
            value = "";
          }
          {
            name = "dl_icon_${toString i}";
            value = "icon:text-x-generic";
          }
        ]) dlSlots
      );

      ironbarConfig = pkgs.writeTextFile {
        name = "ironbar-config.json";
        text = builtins.toJSON {
          name = "dock";
          position = "bottom";
          layer = "top";
          anchor_to_edges = false;
          exclusive_zone = true;
          height = 54;
          margin.bottom = 8;
          popup_autohide = true;
          popup_gap = 6;
          icon_theme = "Papirus-Dark";
          ironvar_defaults = dlDefaults;
          center = [
            {
              type = "custom";
              name = "dock-launcher";
              tooltip = "Applications";
              bar = [
                {
                  type = "button";
                  class = "dock-btn";
                  on_click = "!${pkillExe} -x fuzzel || exec ${fuzzelExe}";
                  widgets = [
                    {
                      type = "image";
                      src = "app-launcher";
                      size = 34;
                    }
                  ];
                }
              ];
            }
            {
              type = "launcher";
              show_icons = true;
              show_names = false;
              icon_size = 34;
              minimize_focused = false;
              launch_command = "${pkgs.gtk3}/bin/gtk-launch {app_name}";
              favorites = [
                "org.gnome.Nautilus"
                "Alacritty"
                "thunderbird"
                "ticktick"
                "slack"
                "zen"
              ];
            }
            {
              type = "custom";
              name = "dock-sep-wrap";
              bar = [
                {
                  type = "label";
                  class = "dock-sep";
                  label = "";
                }
              ];
            }
            {
              type = "custom";
              name = "dock-downloads";
              tooltip = "Downloads";
              bar = [
                {
                  type = "button";
                  class = "dock-btn";
                  on_click = "!${downloadsFanExe} toggle";
                  on_click_right = "${downloadsFanExe} open-dir";
                  on_click_middle = "${downloadsFanExe} open-dir";
                  widgets = [
                    {
                      type = "image";
                      src = "folder-download";
                      size = 34;
                    }
                  ];
                }
              ];
              popup = [
                {
                  type = "box";
                  class = "dl-fan";
                  orientation = "vertical";
                  halign = "fill";
                  on_click_left = "${downloadsFanExe} close";
                  widgets = [
                    {
                      type = "box";
                      class = "dl-row dl-open-row";
                      halign = "end";
                      widgets = [
                        {
                          type = "button";
                          class = "dl-item dl-open-btn";
                          on_click = "!${downloadsFanExe} open-dir";
                          widgets = [
                            {
                              type = "box";
                              class = "dl-item-inner";
                              orientation = "horizontal";
                              valign = "center";
                              widgets = [
                                {
                                  type = "label";
                                  class = "dl-label dl-open-label";
                                  label = "#dl_more_label";
                                }
                                {
                                  type = "box";
                                  class = "dl-icon-wrap dl-open-icon";
                                  halign = "center";
                                  valign = "center";
                                  widgets = [
                                    {
                                      type = "image";
                                      src = "icon:folder-open";
                                      size = 32;
                                    }
                                  ];
                                }
                              ];
                            }
                          ];
                        }
                      ];
                    }
                    {
                      type = "box";
                      class = "dl-row dl-empty-row";
                      halign = "end";
                      show_if = "#dl_empty";
                      transition_type = "none";
                      transition_duration = 0;
                      widgets = [
                        {
                          type = "label";
                          class = "dl-label dl-empty-label";
                          label = "Downloads is empty";
                        }
                      ];
                    }
                  ]
                  ++ map (i: {
                    type = "box";
                    class = "dl-row dl-slot-${toString i}";
                    halign = "end";
                    show_if = "#dl_show_${toString i}";
                    transition_type = "none";
                    transition_duration = 0;
                    widgets = [
                      {
                        type = "button";
                        class = "dl-item";
                        on_click = "!${downloadsFanExe} open ${toString i}";
                        widgets = [
                          {
                            type = "box";
                            class = "dl-item-inner";
                            orientation = "horizontal";
                            valign = "center";
                            widgets = [
                              {
                                type = "label";
                                class = "dl-label";
                                label = "#dl_name_${toString i}";
                                truncate = {
                                  mode = "middle";
                                  max_length = 22;
                                };
                              }
                              {
                                type = "box";
                                class = "dl-icon-wrap";
                                halign = "center";
                                valign = "center";
                                widgets = [
                                  {
                                    type = "image";
                                    src = "#dl_icon_${toString i}";
                                    size = 40;
                                  }
                                ];
                              }
                            ];
                          }
                        ];
                      }
                    ];
                  }) (reverseList dlSlots);
                }
              ];
            }
          ];
        };
        checkPhase = ''
          ${getExe pkgs.ironbar} --config "$target" --theme ${ironbarStyle} --validate-config
        '';
      };

      niriConfig = ''
        input {
            keyboard {
                xkb {
                    layout "us"
                    options "altwin:swap_alt_win"
                }

                // Match macOS InitialKeyRepeat=15 (225ms) and KeyRepeat=2 (30ms).
                repeat-delay 225
                repeat-rate 33
                numlock
            }

            touchpad {
                tap
                dwt
                natural-scroll
            }

            mouse {
                natural-scroll
            }

            // Focus windows on hover only when already fully visible so moving
            // the cursor never pulls the ultrawide viewport sideways.
            focus-follows-mouse max-scroll-amount="0%"
        }

        // Disable hot corners to match macOS (wvous-*-corner = 1).
        gestures {
            hot-corners {
                off
            }
        }

        cursor {
            xcursor-theme "${config.stylix.cursor.name}"
            xcursor-size ${toString config.stylix.cursor.size}
            hide-when-typing
        }

        prefer-no-csd
        screenshot-path "~/Pictures/Screenshots/Screenshot-%Y-%m-%d-%H-%M-%S.png"

        hotkey-overlay {
            skip-at-startup
            hide-not-bound
        }

        blur {
            passes 3
            offset 3.0
            noise 0.015
            saturation 1.25
        }

        animations {
            workspace-switch {
                spring damping-ratio=0.92 stiffness=900 epsilon=0.0001
            }

            horizontal-view-movement {
                spring damping-ratio=0.92 stiffness=750 epsilon=0.0001
            }

            window-movement {
                spring damping-ratio=0.95 stiffness=800 epsilon=0.0001
            }

            window-resize {
                spring damping-ratio=0.95 stiffness=850 epsilon=0.0001
            }

            window-open {
                duration-ms 160
                curve "ease-out-expo"
            }

            window-close {
                duration-ms 130
                curve "ease-out-quad"
            }

            overview-open-close {
                spring damping-ratio=0.92 stiffness=820 epsilon=0.0001
            }

            recent-windows-close {
                spring damping-ratio=0.95 stiffness=850 epsilon=0.001
            }
        }

        layout {
            gaps 10
            center-focused-column "never"
            always-center-single-column
            // Keep workspace background transparent so swaybg renders inside
            // both the workspace and the overview backdrop.
            background-color "transparent"

            preset-column-widths {
                proportion 0.33333
                proportion 0.5
                proportion 0.66667
            }

            preset-window-heights {
                proportion 0.33333
                proportion 0.5
                proportion 0.66667
                proportion 1.0
            }

            default-column-width { proportion 0.5; }

            focus-ring {
                off
            }

            border {
                on
                width 2
                active-color "${theme.activeBorder}"
                inactive-color "${theme.inactiveBorder}"
                urgent-color "${theme.error}"
            }

            shadow {
                on
                softness 24
                spread 2
                offset x=0 y=6
                color "#00000055"
            }

            tab-indicator {
                on
                hide-when-single-tab
                place-within-column
                position "left"
                width 4
                gap 6
                gaps-between-tabs 4
                corner-radius 2
                active-color "${theme.activeBorder}"
                inactive-color "${theme.inactiveBorder}"
                urgent-color "${theme.error}"
            }

            insert-hint {
                color "${theme.activeBorder}55"
            }
        }

        overview {
            zoom 0.5
            backdrop-color "${theme.base00}"

            workspace-shadow {
                softness 40
                spread 10
                offset x=0 y=10
                color "#00000066"
            }
        }

        recent-windows {
            debounce-ms 500
            open-delay-ms 100

            highlight {
                active-color "${theme.activeBorder}55"
                urgent-color "${theme.error}66"
                padding 24
                corner-radius ${tokens.shellRadius}
            }

            previews {
                max-height 440
                max-scale 0.5
            }

            // Mirror macOS Karabiner Alt+Tab as well as native Cmd+Tab and Cmd+`.
            binds {
                Alt+Tab         { next-window; }
                Alt+Shift+Tab   { previous-window; }
                Alt+grave       { next-window     filter="app-id"; }
                Alt+Shift+grave { previous-window filter="app-id"; }

                Mod+Tab         { next-window; }
                Mod+Shift+Tab   { previous-window; }
                Mod+grave       { next-window     filter="app-id"; }
                Mod+Shift+grave { previous-window filter="app-id"; }
            }
        }

        // Rounded corners and clean border clipping across all windows.
        window-rule {
            geometry-corner-radius ${tokens.shellRadius}
            clip-to-geometry true
            draw-border-with-background false
        }

        // Subtle dimming on inactive windows (uses `is-active` rather than
        // `is-focused` so opening Fuzzel or popups does not flicker the window).
        window-rule {
            match is-active=false
            opacity 0.94
        }

        // Floating utility and picture-in-picture windows.
        window-rule {
            match title=r#"^Picture-in-Picture$"#
            match app-id=r#"^com\.saivert\.pwvucontrol$"#
            match app-id=r#"^io\.github\.kaii_lb\.Overskride$"#
            match app-id=r#"^dev\.deedles\.Trayscale$"#
            match app-id=r#"^com\.gabm\.satty$"#
            match app-id=r#"^nm-connection-editor$"#
            match app-id=r#"^\.?blueman-manager"#
            match app-id=r#"proton\.?vpn"#
            open-floating true
        }

        // Keep credential managers out of screenshots and screen shares.
        window-rule {
            match app-id=r#"(?i)1password"#
            match app-id=r#"(?i)proton\.?pass"#
            block-out-from "screen-capture"
        }

        // Pin Steam notification toasts to the bottom-right corner.
        window-rule {
            match app-id="steam" title=r#"^notificationtoasts_\d+_desktop$"#
            default-floating-position x=12 y=12 relative-to="bottom-right"
        }

        // Place swaybg in the backdrop visible behind the overview.
        layer-rule {
            match namespace="^wallpaper$"
            place-within-backdrop true
        }

        // Keep Waybar itself transparent like macOS; blur only its popups.
        layer-rule {
            match namespace="^waybar$" layer="top"
            popups {
                geometry-corner-radius 8
                opacity 0.96
                background-effect {
                    blur true
                    xray false
                }
            }
        }

        // Frosted blur confined to the centered Ironbar dock pill. Leave popup
        // blur off so the Downloads fan popover floats with true transparency
        // instead of showing a blurred rectangular backdrop.
        layer-rule {
            match namespace="^ironbar$"
            geometry-corner-radius 18
            background-effect {
                blur true
                xray false
            }
            shadow {
                on
                softness 32
                spread 2
                offset x=0 y=8
                color "#00000060"
            }
        }

        layer-rule {
            match namespace="^launcher$"
            geometry-corner-radius 12
            background-effect {
                blur true
                xray false
            }
            shadow {
                on
                softness 36
                spread 4
                offset x=0 y=12
                color "#00000070"
            }
        }

        // Frosted blur behind the flush-docked SwayNC drawer; leave blur off
        // floating toasts so their outer margin padding never gets a halo.
        layer-rule {
            match namespace="^swaync-control-center$"
            block-out-from "screencast"
            background-effect {
                blur true
                xray false
            }
        }

        layer-rule {
            match namespace="^swaync-notification-window$"
            block-out-from "screencast"
        }

        layer-rule {
            match namespace="^swayosd$"
            geometry-corner-radius 24
            background-effect {
                blur true
                xray false
            }
        }

        binds {
            // Help and session controls.
            Mod+Slash hotkey-overlay-title="Show keyboard shortcuts" { show-hotkey-overlay; }
            Mod+Shift+Slash hotkey-overlay-title=null { show-hotkey-overlay; }
            // Lock screen: macOS Ctrl+Cmd+Q, Ctrl+Alt+L, and XF86ScreenSaver
            // (emitted by logiops when the ERGO K860's Lock key is pressed,
            // leaving Alt+L and Mod+L untouched).
            Mod+Ctrl+Q repeat=false hotkey-overlay-title="Lock screen" { spawn "loginctl" "lock-session"; }
            Ctrl+Alt+L repeat=false hotkey-overlay-title=null { spawn "loginctl" "lock-session"; }
            XF86ScreenSaver repeat=false hotkey-overlay-title=null { spawn "loginctl" "lock-session"; }
            Mod+Shift+E hotkey-overlay-title="Quit niri" { quit; }
            Mod+Ctrl+M hotkey-overlay-title=null { quit; }
            Mod+Shift+P hotkey-overlay-title="Power off monitors" { power-off-monitors; }
            Mod+Escape allow-inhibiting=false hotkey-overlay-title="Toggle shortcut inhibitor" { toggle-keyboard-shortcuts-inhibit; }

            // Spotlight-style launcher, Mission Control overview, and control center.
            Mod+Space repeat=false hotkey-overlay-title="App launcher (Spotlight)" { spawn-sh "${pkillExe} -x fuzzel || exec ${fuzzelExe}"; }
            Mod+O repeat=false hotkey-overlay-title="Toggle overview" { toggle-overview; }
            Ctrl+Up repeat=false hotkey-overlay-title=null { toggle-overview; }
            Mod+Ctrl+N repeat=false hotkey-overlay-title="Toggle control center" { spawn "${swayncClient}" "-t" "-sw"; }
            Mod+Ctrl+D repeat=false hotkey-overlay-title="Toggle do not disturb" { spawn "${swayncClient}" "-d" "-sw"; }

            // Terminal and macOS Karabiner Cmd+Option focus-or-open app launchers.
            Mod+Return hotkey-overlay-title="Open terminal" { spawn "alacritty"; }
            Mod+Alt+B repeat=false hotkey-overlay-title="Focus or open Zen" { spawn "${focusOrOpenExe}" "^zen" "zen"; }
            Mod+Alt+T repeat=false hotkey-overlay-title="Focus or open Alacritty" { spawn "${focusOrOpenExe}" "^Alacritty$" "alacritty"; }
            Mod+Alt+F repeat=false hotkey-overlay-title="Focus or open Figma" { spawn "${focusOrOpenExe}" "figma" "figma-linux"; }
            Mod+Alt+E repeat=false hotkey-overlay-title="Focus or open Signal" { spawn "${focusOrOpenExe}" "signal" "signal-desktop"; }
            Mod+Alt+S repeat=false hotkey-overlay-title="Focus or open Spotify" { spawn "${focusOrOpenExe}" "spotify" "spotify"; }
            Mod+Alt+M repeat=false hotkey-overlay-title="Focus or open Thunderbird" { spawn "${focusOrOpenExe}" "^thunderbird" "thunderbird"; }
            Mod+Alt+G repeat=false hotkey-overlay-title="Focus or open Discord" { spawn "${focusOrOpenExe}" "discord" "Discord"; }
            Mod+Alt+L repeat=false hotkey-overlay-title="Focus or open Slack" { spawn "${focusOrOpenExe}" "slack" "slack"; }
            Mod+Alt+Z repeat=false hotkey-overlay-title="Focus or open Zoom" { spawn "${focusOrOpenExe}" "zoom" "zoom"; }
            Mod+Alt+N repeat=false hotkey-overlay-title="Focus or open Obsidian" { spawn "${focusOrOpenExe}" "obsidian" "obsidian"; }
            Mod+Alt+V repeat=false hotkey-overlay-title="Focus or open Proton VPN" { spawn "${focusOrOpenExe}" "proton.?vpn" "protonvpn-app"; }

            // Window and column focus/movement.
            Mod+Q repeat=false hotkey-overlay-title="Close window" { close-window; }
            Mod+Comma repeat=false hotkey-overlay-title="App preferences (Cmd+,)" { spawn "${wtypeExe}" "-m" "logo" "-M" "ctrl" "-k" "comma" "-m" "ctrl"; }
            Mod+H hotkey-overlay-title="Focus column left" { focus-column-left; }
            Mod+L hotkey-overlay-title="Focus column right" { focus-column-right; }
            Mod+J hotkey-overlay-title="Focus window down" { focus-window-down; }
            Mod+K hotkey-overlay-title="Focus window up" { focus-window-up; }
            Mod+Left hotkey-overlay-title=null { focus-column-left; }
            Mod+Right hotkey-overlay-title=null { focus-column-right; }
            Mod+Down hotkey-overlay-title=null { focus-window-down; }
            Mod+Up hotkey-overlay-title=null { focus-window-up; }
            Mod+Home hotkey-overlay-title=null { focus-column-first; }
            Mod+End hotkey-overlay-title=null { focus-column-last; }

            Mod+Shift+H hotkey-overlay-title="Move column left" { move-column-left; }
            Mod+Shift+L hotkey-overlay-title="Move column right" { move-column-right; }
            Mod+Shift+J hotkey-overlay-title="Move window down" { move-window-down; }
            Mod+Shift+K hotkey-overlay-title="Move window up" { move-window-up; }
            Mod+Shift+Left hotkey-overlay-title=null { move-column-left; }
            Mod+Shift+Right hotkey-overlay-title=null { move-column-right; }
            Mod+Shift+Down hotkey-overlay-title=null { move-window-down; }
            Mod+Shift+Up hotkey-overlay-title=null { move-window-up; }

            // Column stacking, sizing, and floating.
            Mod+BracketLeft hotkey-overlay-title="Consume/expel window left" { consume-or-expel-window-left; }
            Mod+BracketRight hotkey-overlay-title="Consume/expel window right" { consume-or-expel-window-right; }
            Mod+W hotkey-overlay-title="Toggle tabbed column" { toggle-column-tabbed-display; }
            Mod+R hotkey-overlay-title="Cycle column width (1/3, 1/2, 2/3)" { switch-preset-column-width; }
            Mod+Shift+R hotkey-overlay-title=null { switch-preset-column-width-back; }
            Mod+F hotkey-overlay-title="Maximize column" { maximize-column; }
            Mod+Shift+F hotkey-overlay-title=null { maximize-window-to-edges; }
            Mod+Ctrl+F hotkey-overlay-title="Fullscreen window" { fullscreen-window; }
            Mod+C hotkey-overlay-title="Center column" { center-column; }
            Mod+Ctrl+C hotkey-overlay-title=null { center-visible-columns; }
            Mod+Minus hotkey-overlay-title="Shrink column width" { set-column-width "-10%"; }
            Mod+Equal hotkey-overlay-title="Grow column width" { set-column-width "+10%"; }
            Mod+Shift+Minus hotkey-overlay-title=null { set-window-height "-10%"; }
            Mod+Shift+Equal hotkey-overlay-title=null { set-window-height "+10%"; }
            Mod+Ctrl+H hotkey-overlay-title=null { set-column-width "-5%"; }
            Mod+Ctrl+L hotkey-overlay-title=null { set-column-width "+5%"; }
            Mod+Ctrl+J hotkey-overlay-title=null { set-window-height "+5%"; }
            Mod+Ctrl+K hotkey-overlay-title=null { set-window-height "-5%"; }
            Mod+V hotkey-overlay-title="Toggle floating" { toggle-window-floating; }
            Mod+Shift+V hotkey-overlay-title=null { switch-focus-between-floating-and-tiling; }

            // macOS Karabiner Ctrl+Option window arrangement layer.
            Ctrl+Alt+Return hotkey-overlay-title="Fill desktop (maximize column)" { maximize-column; }
            Ctrl+Alt+C hotkey-overlay-title="Center window" { center-column; }
            Ctrl+Alt+Left hotkey-overlay-title="Snap half left" { spawn "${arrangeExe}" "left"; }
            Ctrl+Alt+Right hotkey-overlay-title="Snap half right" { spawn "${arrangeExe}" "right"; }
            Ctrl+Alt+Up hotkey-overlay-title="Snap half up" { spawn "${arrangeExe}" "up"; }
            Ctrl+Alt+Down hotkey-overlay-title="Snap half down" { spawn "${arrangeExe}" "down"; }
            Ctrl+Alt+H hotkey-overlay-title=null { spawn "${arrangeExe}" "left"; }
            Ctrl+Alt+J hotkey-overlay-title=null { spawn "${arrangeExe}" "down"; }
            Ctrl+Alt+K hotkey-overlay-title=null { spawn "${arrangeExe}" "up"; }

            // Workspaces: macOS Mission Control (Ctrl+Left/Right), LIFT mouse
            // side buttons (button4=next, button5=prev), and PageUp/PageDown.
            // Mod+1..9 is intentionally left unbound so Cmd+1..9 switches tmux
            // windows in Alacritty (matching macOS).
            Ctrl+Left hotkey-overlay-title="Previous workspace" { focus-workspace-up; }
            Ctrl+Right hotkey-overlay-title="Next workspace" { focus-workspace-down; }
            Ctrl+Shift+Left hotkey-overlay-title=null { move-column-to-workspace-up; }
            Ctrl+Shift+Right hotkey-overlay-title=null { move-column-to-workspace-down; }
            Mod+Page_Up hotkey-overlay-title=null { focus-workspace-up; }
            Mod+Page_Down hotkey-overlay-title=null { focus-workspace-down; }
            Mod+Shift+Page_Up hotkey-overlay-title=null { move-column-to-workspace-up; }
            Mod+Shift+Page_Down hotkey-overlay-title=null { move-column-to-workspace-down; }

            MouseBack repeat=false hotkey-overlay-title=null { focus-workspace-down; }
            MouseForward repeat=false hotkey-overlay-title=null { focus-workspace-up; }
            Mod+WheelScrollDown cooldown-ms=150 hotkey-overlay-title=null { focus-workspace-down; }
            Mod+WheelScrollUp cooldown-ms=150 hotkey-overlay-title=null { focus-workspace-up; }
            Mod+WheelScrollRight hotkey-overlay-title=null { focus-column-right; }
            Mod+WheelScrollLeft hotkey-overlay-title=null { focus-column-left; }
            Mod+Shift+WheelScrollDown hotkey-overlay-title=null { focus-column-right; }
            Mod+Shift+WheelScrollUp hotkey-overlay-title=null { focus-column-left; }

            // Screenshots (macOS Cmd+Shift+3/4/5, Satty annotation, and Print).
            // Saved to ~/Pictures/Screenshots and copied to the clipboard.
            Mod+Shift+3 hotkey-overlay-title="Screenshot screen" { screenshot-screen; }
            Mod+Shift+4 hotkey-overlay-title="Screenshot region" { screenshot; }
            Mod+Shift+5 hotkey-overlay-title="Screenshot window" { screenshot-window; }
            Mod+Shift+A repeat=false hotkey-overlay-title="Screenshot region & annotate (Satty)" { spawn "${screenshotAnnotateExe}" "region"; }
            Mod+Ctrl+Shift+4 repeat=false hotkey-overlay-title=null { spawn "${screenshotAnnotateExe}" "region"; }
            Mod+Ctrl+Shift+A repeat=false hotkey-overlay-title="Annotate clipboard image (Satty)" { spawn "${screenshotAnnotateExe}" "clipboard"; }
            Print hotkey-overlay-title=null { screenshot-screen; }
            Shift+Print hotkey-overlay-title=null { screenshot; }
            Alt+Print hotkey-overlay-title=null { screenshot-window; }

            // Media and hardware keys via SwayOSD (remain active on the lock screen).
            XF86AudioRaiseVolume allow-when-locked=true hotkey-overlay-title=null { spawn "${swayosdClient}" "--output-volume" "+5"; }
            XF86AudioLowerVolume allow-when-locked=true hotkey-overlay-title=null { spawn "${swayosdClient}" "--output-volume" "-5"; }
            XF86AudioMute allow-when-locked=true repeat=false hotkey-overlay-title=null { spawn "${swayosdClient}" "--output-volume" "mute-toggle"; }
            XF86AudioMicMute allow-when-locked=true repeat=false hotkey-overlay-title=null { spawn "${swayosdClient}" "--input-volume" "mute-toggle"; }
            XF86MonBrightnessUp allow-when-locked=true hotkey-overlay-title=null { spawn "${brightnessExe}" "up"; }
            XF86MonBrightnessDown allow-when-locked=true hotkey-overlay-title=null { spawn "${brightnessExe}" "down"; }
            XF86AudioPlay allow-when-locked=true repeat=false hotkey-overlay-title=null { spawn "${swayosdClient}" "--playerctl" "play-pause"; }
            XF86AudioStop allow-when-locked=true repeat=false hotkey-overlay-title=null { spawn "${swayosdClient}" "--playerctl" "stop"; }
            XF86AudioNext allow-when-locked=true repeat=false hotkey-overlay-title=null { spawn "${swayosdClient}" "--playerctl" "next"; }
            XF86AudioPrev allow-when-locked=true repeat=false hotkey-overlay-title=null { spawn "${swayosdClient}" "--playerctl" "prev"; }
        }
      '';
    in
    {
      # Linux-only Wayland desktop config. `modules/home-profile.nix` is shared
      # with Darwin hosts, so everything stays inert unless a host opts in.
      config = mkIf cfg.enableNiri {
        assertions = [
          {
            assertion = pkgs.stdenv.hostPlatform.isLinux;
            message = "home-config-manager.enableNiri is Linux-only; Niri has no Darwin support.";
          }
        ];

        # Pass `--indicator` to nm-applet so it registers reliably with Waybar's
        # StatusNotifierItem tray.
        xsession.preferStatusNotifierItems = true;

        stylix.targets.hyprlock = {
          enable = true;
          image.enable = lock.useWallpaper;
        };

        wayland.windowManager.niri = {
          enable = true;
          # Keep the matching system package set so Home Manager runs
          # `niri validate --config` at build time.
          package = pkgs.niri;
          # NixOS `programs.niri` already installs the systemd units (including
          # `restartIfChanged = false`) and configures xdg-desktop-portal.
          systemd.enable = false;
          portalPackage = null;
          xwaylandSatellitePackage = pkgs.xwayland-satellite;
          extraConfig = niriConfig;
        };

        systemd.user.services.swaybg = mkIf (config.stylix.image != null) {
          Unit = {
            Description = "Wallpaper daemon for Wayland";
            PartOf = [ "graphical-session.target" ];
            After = [ "graphical-session.target" ];
            Requisite = [ "graphical-session.target" ];
            ConditionEnvironment = "WAYLAND_DISPLAY";
          };
          Service = {
            ExecStart = "${getExe pkgs.swaybg} -m fill -i ${config.stylix.image}";
            Restart = "on-failure";
          };
          Install.WantedBy = [ "graphical-session.target" ];
        };

        programs.fuzzel = {
          enable = true;
          settings = {
            main = {
              font = "${uiFont}:size=13";
              prompt = "\"󰍉  \"";
              placeholder = "Search applications…";
              match-mode = "fzf";
              icons-enabled = true;
              icon-theme = "Papirus-Dark";
              terminal = "${getExe pkgs.alacritty} -e";
              anchor = "top";
              y-margin = 190;
              width = 46;
              lines = 9;
              minimal-lines = true;
              horizontal-pad = 22;
              vertical-pad = 16;
              inner-pad = 10;
              line-height = 30;
              layer = "overlay";
              exit-on-keyboard-focus-loss = true;
            };
            border = {
              width = 1;
              radius = 12;
            };
            colors = {
              background = "${hex theme.base00}c4";
              text = "${hex theme.base05}ff";
              prompt = "${hex theme.primaryAccent}ff";
              placeholder = "${hex theme.dimNeutral}cc";
              input = "${hex theme.base07}ff";
              match = "${hex theme.primaryAccent}ff";
              selection = "${hex theme.base02}b8";
              selection-text = "${hex theme.base07}ff";
              selection-match = "${hex theme.primaryAccent}ff";
              counter = "${hex theme.dimNeutral}ff";
              border = "${hex theme.base04}44";
            };
          };
        };

        services.swayosd = {
          enable = true;
          stylePath = swayosdStyle;
          topMargin = 0.85;
        };

        xdg.configFile."swayosd/config.toml".text = ''
          [server]
          max_volume = 100
          show_percentage = true
          duration = 1200
        '';

        systemd.user.services.ironbar = {
          Unit = {
            Description = "Ironbar application dock";
            PartOf = [ "graphical-session.target" ];
            After = [ "graphical-session.target" ];
            Requisite = [ "graphical-session.target" ];
            ConditionEnvironment = "WAYLAND_DISPLAY";
            X-Restart-Triggers = [
              ironbarConfig
              ironbarStyle
            ];
          };
          Service = {
            ExecStart = "${getExe pkgs.ironbar} --config ${ironbarConfig} --theme ${ironbarStyle}";
            Restart = "on-failure";
            RestartSec = 2;
          };
          Install.WantedBy = [ "graphical-session.target" ];
        };

        services.swaync = {
          enable = true;
          style = swayncStyle;
          settings = {
            ignore-gtk-theme = true;
            positionX = "right";
            positionY = "top";
            layer = "overlay";
            control-center-layer = "top";
            layer-shell = true;
            layer-shell-cover-screen = true;
            cssPriority = "user";
            control-center-margin-top = 0;
            control-center-margin-bottom = 0;
            control-center-margin-right = 0;
            control-center-margin-left = 0;
            control-center-width = 400;
            notification-window-width = 400;
            notification-icon-size = 48;
            notification-body-image-height = 120;
            notification-body-image-width = 220;
            notification-2fa-action = true;
            notification-grouping = true;
            relative-timestamps = true;
            timeout = 6;
            timeout-low = 4;
            timeout-critical = 0;
            fit-to-screen = true;
            keyboard-shortcuts = true;
            transition-time = 150;
            hide-on-clear = false;
            hide-on-action = true;
            text-empty = "You're all caught up";
            widgets = [
              "title"
              "buttons-grid"
              "volume"
              "dnd"
              "mpris"
              "inhibitors"
              "notifications"
            ];
            widget-config = {
              title = {
                text = "Control Center";
                clear-all-button = true;
                button-text = "Clear";
              };
              dnd.text = "Do Not Disturb";
              inhibitors = {
                text = "Inhibitors";
                clear-all-button = true;
                button-text = "Clear";
              };
              volume = {
                label = "󰕾";
                show-per-app = true;
              };
              mpris = {
                show-album-art = "when-available";
                loop-carousel = false;
              };
              notifications.vexpand = true;
              buttons-grid = {
                buttons-per-row = 5;
                actions = [
                  {
                    label = "󰤨";
                    type = "toggle";
                    command = "sh -c 'if [ \"$SWAYNC_TOGGLE_STATE\" = true ]; then nmcli radio wifi on; else nmcli radio wifi off; fi'";
                    update-command = "sh -c 'if [ \"$(nmcli radio wifi)\" = enabled ]; then echo true; else echo false; fi'";
                  }
                  {
                    label = "󰂯";
                    command = "${overskrideExe}";
                  }
                  {
                    label = "󰛳";
                    command = "${getExe' pkgs.networkmanagerapplet "nm-connection-editor"}";
                  }
                  {
                    label = "󰕾";
                    command = "${pwvucontrolExe}";
                  }
                  {
                    label = "󰌾";
                    command = "loginctl lock-session";
                  }
                ];
              };
            };
          };
        };

        programs.hyprlock = {
          enable = true;
          settings = {
            general = {
              hide_cursor = true;
              ignore_empty_input = true;
              grace = 2;
            };

            animations = {
              enabled = true;
              bezier = "easeOut, 0.16, 1, 0.3, 1";
              animation = [
                "fadeIn, 1, 2.5, easeOut"
                "fadeOut, 1, 2.0, easeOut"
                "inputFieldDots, 1, 1.5, easeOut"
                "inputFieldColors, 1, 2.5, easeOut"
              ];
            };

            background = lock.background // {
              monitor = "";
              color = mkForce (rgba lock.backgroundAlpha theme.base00);
            };

            # Hyprlock uses +Y upward / -Y downward. Place the date and clock in
            # the open upper band of the Orbital Lesson wallpaper and the user +
            # frosted pill input in the open lower band, macOS-Sequoia style.
            input-field = {
              monitor = "";
              size = "270, 44";
              position = "0, 66";
              halign = "center";
              valign = "bottom";
              rounding = lock.rounding;
              outline_thickness = lock.outline;
              fade_on_empty = false;
              dots_size = 0.24;
              dots_spacing = 0.32;
              dots_center = true;
              dots_rounding = -1;
              font_family = "Inter";
              font_color = mkForce (rgb theme.base07);
              inner_color = mkForce (rgba lock.inputAlpha theme.base01);
              outer_color = mkForce (rgba "44" theme.base04);
              check_color = mkForce (rgb theme.primaryAccent);
              fail_color = mkForce (rgb theme.error);
              capslock_color = rgb theme.warning;
              placeholder_text = ''<span foreground="##${hex theme.dimNeutral}">Enter Password</span>'';
              check_text = ''<span foreground="##${hex theme.primaryAccent}">Unlocking…</span>'';
              fail_text = ''<span foreground="##${hex theme.error}">Incorrect password</span>'';
              shadow_passes = 2;
              shadow_size = 12;
              shadow_color = "rgba(00000055)";
            };

            label = [
              {
                monitor = "";
                text = ''cmd[update:60000] printf '<span weight="500" letter_spacing="512">%s</span>' "$(date +'%A, %B %-d')"'';
                color = rgba "dd" theme.base04;
                font_family = "Inter";
                font_size = 18;
                position = "0, -108";
                halign = "center";
                valign = "top";
                shadow_passes = 1;
                shadow_size = 4;
                shadow_color = "rgba(00000044)";
              }
              {
                monitor = "";
                text = ''<span weight="600" font_features="tnum" letter_spacing="-1024">$TIME</span>'';
                color = rgb theme.base07;
                font_family = "Inter Display";
                font_size = 96;
                position = "0, -138";
                halign = "center";
                valign = "top";
                shadow_passes = 2;
                shadow_size = 8;
                shadow_color = "rgba(00000044)";
              }
              {
                monitor = "";
                text = ''cmd[update:0] printf '<span weight="600">%s</span>' "$(whoami)"'';
                color = rgba "ee" theme.base06;
                font_family = "Inter";
                font_size = 13;
                position = "0, 122";
                halign = "center";
                valign = "bottom";
              }
              {
                monitor = "";
                text = ''<span weight="400" letter_spacing="256">Enter to unlock</span>'';
                color = rgba "99" theme.dimNeutral;
                font_family = "Inter";
                font_size = 10;
                position = "0, 38";
                halign = "center";
                valign = "bottom";
              }
            ];
          };
        };

        services.hypridle = {
          enable = true;
          settings = {
            general = {
              # flock is atomic where a pidof check is not: a trigger coinciding
              # with a manual lock leaves exactly one hyprlock running.
              lock_cmd = "flock -n ~/.cache/hyprlock.lock hyprlock";
              before_sleep_cmd = "loginctl lock-session";
              after_sleep_cmd = "${niriExe} msg action power-on-monitors";
            };

            listener = [
              {
                timeout = 300;
                on-timeout = "loginctl lock-session";
              }
              {
                timeout = 600;
                on-timeout = "${niriExe} msg action power-off-monitors";
                on-resume = "${niriExe} msg action power-on-monitors";
              }
            ];
          };
        };

        # GUI polkit agent for 1Password and NetworkManager prompts.
        services.hyprpolkitagent.enable = true;

        services.network-manager-applet.enable = true;
        services.blueman-applet.enable = true;
        services.trayscale.enable = true;
        systemd.user.services.trayscale.Unit.After = [ "waybar.service" ];

        programs.satty = {
          enable = true;
          settings = {
            general = {
              fullscreen = false;
              resize.mode = "smart";
              floating-hack = true;
              early-exit = [
                "save"
                "save-as"
              ];
              corner-roundness = 12;
              initial-tool = "arrow";
              copy-command = "wl-copy";
              output-filename = "${config.home.homeDirectory}/Pictures/Screenshots/Screenshot-%Y-%m-%d-%H-%M-%S.png";
              actions-on-enter = [
                "save-to-clipboard"
                "save-to-file"
                "exit"
              ];
              actions-on-escape = [ "exit" ];
              no-window-decoration = true;
              notification-thumbnail = "screenshot";
            };
            font = {
              family = uiFont;
              style = "Medium";
            };
            color-palette.palette = [
              "${theme.error}ff"
              "${theme.base09}ff"
              "${theme.primaryAccent}ff"
              "${theme.ok}ff"
              "${theme.info}ff"
              "${theme.base0E}ff"
              "${theme.base07}ff"
              "${theme.base00}ff"
            ];
          };
        };

        home.packages = with pkgs; [
          wl-clipboard
          wtype
          brightnessctl
          playerctl
          pamixer
          libnotify
          pwvucontrol
          overskride
          trayscale
          ffmpegthumbnailer
          swaybg
          ironbar
          nautilus
          papirus-icon-theme
          adwaita-icon-theme
          # Keep nm-applet's symbolic tray icons in the stable Home Manager profile.
          networkmanagerapplet
        ];
      };
    };
}
