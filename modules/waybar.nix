{
  flake.modules.homeManager.waybar =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    with lib;
    let
      cfg = config.home-config-manager;
      colors = config.lib.stylix.colors;
      uiFont = config.stylix.fonts.sansSerif.name;
      rgbCsv = slot: "${colors."${slot}-rgb-r"}, ${colors."${slot}-rgb-g"}, ${colors."${slot}-rgb-b"}";

      fuzzelExe = getExe pkgs.fuzzel;
      niriExe = getExe pkgs.niri;
      pamixerExe = getExe pkgs.pamixer;
      pwvucontrolExe = getExe pkgs.pwvucontrol;
      pkillExe = getExe' pkgs.procps "pkill";
      swayncClient = getExe' pkgs.swaynotificationcenter "swaync-client";

      # Waybar hosts org.kde.StatusNotifierWatcher in-process and recreates it on
      # SIGUSR2 reload. Apps whose SNI library does not watch NameOwnerChanged
      # (notably Trayscale / deedles.dev/tray) lose their tray icon on reload or
      # boot race unless re-registered once the watcher is back on D-Bus.
      waybarSyncTray = pkgs.writeShellApplication {
        name = "waybar-sync-tray";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.gawk
          pkgs.systemd
        ];
        text = ''
          if [[ "''${1:-}" == "reload" && -n "''${2:-}" ]]; then
            kill -SIGUSR2 "$2"
            sleep 1
          fi
          for _ in $(seq 1 30); do
            if busctl --user --quiet call org.kde.StatusNotifierWatcher /StatusNotifierWatcher \
              org.freedesktop.DBus.Peer Ping 2>/dev/null; then
              break
            fi
            sleep 0.1
          done
          registered=$(busctl --user get-property org.kde.StatusNotifierWatcher /StatusNotifierWatcher \
            org.kde.StatusNotifierWatcher RegisteredStatusNotifierItems 2>/dev/null || true)
          while IFS= read -r name; do
            [[ -n "$name" ]] || continue
            if [[ "$registered" != *"$name"* ]]; then
              busctl --user call org.kde.StatusNotifierWatcher /StatusNotifierWatcher \
                org.kde.StatusNotifierWatcher RegisterStatusNotifierItem s "$name" 2>/dev/null || true
            fi
          done < <(busctl --user list --no-legend 2>/dev/null | awk '$1 ~ /^org\.freedesktop\.StatusNotifierItem-/ { print $1 }')
        '';
      };

      style =
        builtins.replaceStrings
          [
            "@uiFont@"
            "@base00Rgb@"
            "@base03Rgb@"
            "@base04Rgb@"
            "@base07Rgb@"
            "@base08Rgb@"
          ]
          [
            uiFont
            (rgbCsv "base00")
            (rgbCsv "base03")
            (rgbCsv "base04")
            (rgbCsv "base07")
            (rgbCsv "base08")
          ]
          (config.lib.stylix.render (builtins.readFile ../home/waybar/style.css));
    in
    {
      config = mkIf cfg.enableNiri {
        programs.waybar = {
          enable = true;
          systemd.enable = true;
          inherit style;

          settings.mainBar = {
            layer = "top";
            position = "top";
            height = 34;
            margin-top = 0;
            margin-left = 0;
            margin-right = 0;
            margin-bottom = 0;
            spacing = 0;
            reload_style_on_change = true;

            modules-left = [
              "custom/launcher"
              "niri/workspaces"
            ];
            modules-center = [ "niri/window" ];
            modules-right = [
              "tray"
              "pulseaudio"
              "battery"
              "idle_inhibitor"
              "custom/notification"
              "clock"
            ];

            "custom/launcher" = {
              format = "󰍜";
              tooltip-format = "Applications (Cmd+Space)\nRight-click: Overview (Cmd+O)";
              on-click = "${pkillExe} -x fuzzel || exec ${fuzzelExe}";
              on-click-right = "${niriExe} msg action toggle-overview";
            };

            "niri/workspaces" = {
              format = "";
              all-outputs = false;
            };

            "niri/window" = {
              format = "{title}";
              icon = true;
              icon-size = 14;
              max-length = 64;
              separate-outputs = true;
              rewrite = {
                "(.*) — Zen Browser" = "$1";
                "(.*) - Zen Browser" = "$1";
                "(.*) — Mozilla Firefox" = "$1";
                "(.*) — Mozilla Thunderbird" = "$1";
                "(.*) - Mozilla Thunderbird" = "$1";
                "(.*) - Google Chrome" = "$1";
                "(.*) - Discord" = "$1";
                "(.*) - Slack" = "$1";
                "(.*) - Signal" = "$1";
                "(.*) - Obsidian.*" = "$1";
                "(.*) — Zed" = "$1";
              };
            };

            tray = {
              icon-size = 15;
              spacing = 10;
            };

            pulseaudio = {
              scroll-step = 5;
              format = "{icon} {volume}%";
              format-muted = "󰝟 --";
              format-icons.default = [
                "󰕿"
                "󰖀"
                "󰕾"
              ];
              tooltip-format = "{desc} · {volume}%\nClick: mute · Right-click: mixer";
              on-click = "${pamixerExe} -t";
              on-click-right = "${pwvucontrolExe}";
            };

            idle_inhibitor = {
              format = "{icon}";
              format-icons = {
                activated = "󰅶";
                deactivated = "󰛊";
              };
              tooltip-format-activated = "Caffeine active (idle &amp; lock paused)";
              tooltip-format-deactivated = "Caffeine off (click to stay awake)";
            };

            battery = {
              states = {
                warning = 25;
                critical = 12;
              };
              format = "{icon} {capacity}%";
              format-charging = "󰂄 {capacity}%";
              format-plugged = "󰂄 {capacity}%";
              format-icons = [
                "󰁺"
                "󰁼"
                "󰁾"
                "󰂀"
                "󰁹"
              ];
            };

            "custom/notification" = {
              tooltip = true;
              format = "{icon}{text}";
              format-icons = {
                notification = "󰂚 ";
                none = "󰂚";
                dnd-notification = "󰂛 ";
                dnd-none = "󰂛";
                inhibited-notification = "󰂚 ";
                inhibited-none = "󰂚";
                dnd-inhibited-notification = "󰂛 ";
                dnd-inhibited-none = "󰂛";
              };
              return-type = "json";
              exec = "${swayncClient} -swb";
              on-click = "${swayncClient} -t -sw";
              on-click-right = "${swayncClient} -d -sw";
              escape = true;
            };

            clock = {
              format = "{:%a, %b %e  %H:%M}";
              format-alt = "{:%Y-%m-%d  %I:%M %p}";
              tooltip-format = "<tt>{calendar}</tt>";
              calendar = {
                mode = "month";
                weeks-pos = "right";
                on-scroll = 1;
                format = {
                  months = "<b>{}</b>";
                  weekdays = "<b>{}</b>";
                  today = "<span underline='single'><b>{}</b></span>";
                };
              };
            };
          };
        };

        systemd.user.services.waybar.Service = {
          ExecStartPost = "${waybarSyncTray}/bin/waybar-sync-tray";
          ExecReload = mkForce "${waybarSyncTray}/bin/waybar-sync-tray reload $MAINPID";
        };
      };
    };
}
