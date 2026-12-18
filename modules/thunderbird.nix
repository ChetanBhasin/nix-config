{
  flake.modules.homeManager.thunderbird =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.home-config-manager;
      colors = config.lib.stylix.colors;
      uiFont = config.stylix.fonts.sansSerif.name;
      rgbCsv = slot: "${colors."${slot}-rgb-r"}, ${colors."${slot}-rgb-g"}, ${colors."${slot}-rgb-b"}";
      # Match Stylix's primaryAccent slot (base0A on Berrit, base0F on Navy).
      accentSlot = if config.cb.theme == "navy" then "base0F" else "base0A";

      thunderbirdCss = pkgs.writeText "thunderbird-userChrome.css" (
        builtins.replaceStrings
          [
            "@uiFont@"
            "@base00Rgb@"
            "@base04Rgb@"
            "@base07Rgb@"
            "@primaryAccentRgb@"
          ]
          [
            uiFont
            (rgbCsv "base00")
            (rgbCsv "base04")
            (rgbCsv "base07")
            (rgbCsv accentSlot)
          ]
          (config.lib.stylix.render (builtins.readFile ../home/thunderbird/userChrome.css))
      );

      thunderbirdPkg = pkgs.thunderbird-esr.override {
        extraAutoConfig = ''
          pref("general.config.sandbox_enabled", false);
        '';
        extraPrefs = ''
          // Apple-Mail-like defaults (writable by the user; Thunderbird still owns profiles.ini/prefs.js).
          defaultPref("extensions.activeThemeID", "thunderbird-compact-dark@mozilla.org");
          defaultPref("layout.css.prefers-color-scheme.content-override", 0);
          defaultPref("mail.pane_config.dynamic", 2);
          defaultPref("mail.threadpane.listview", 0);
          defaultPref("mail.uidensity", 1);
          defaultPref("mail.tabs.drawInTitlebar", true);
          defaultPref("mail.tabs.autoHide", true);
          defaultPref("mailnews.start_page.enabled", false);
          defaultPref("mailnews.default_sort_order", 2);
          defaultPref("mail.showCondensedAddresses", true);
          defaultPref("mail.shell.checkDefaultClient", false);
          defaultPref("mail.openpgp.allow_external_gnupg", true);
          defaultPref("toolkit.legacyUserProfileCustomizations.stylesheets", true);
          defaultPref("widget.use-xdg-desktop-portal.file-picker", 1);
          // Delegate external links and handlers through xdg-desktop-portal so
          // launched browsers (Zen) do not inherit Thunderbird's MOZ_LEGACY_PROFILES=1.
          defaultPref("widget.use-xdg-desktop-portal.mime-handler", 1);
          defaultPref("widget.use-xdg-desktop-portal.open-uri", 1);

          // Register the Stylix-rendered chrome stylesheet globally on startup so it
          // takes effect on the first launch without managing ~/.thunderbird/profiles.ini.
          try {
            const sss = Cc["@mozilla.org/content/style-sheet-service;1"]
              .getService(Ci.nsIStyleSheetService);
            const uri = Services.io.newURI("file://${thunderbirdCss}");
            if (!sss.sheetRegistered(uri, sss.USER_SHEET)) {
              sss.loadAndRegisterSheet(uri, sss.USER_SHEET);
            }
          } catch (e) {
            Cu.reportError(e);
          }

          // Mirror macOS Thunderbird / Apple Mail delete keys on Linux:
          // Backspace (Mac Delete) and Cmd+Backspace delete; Shift+Backspace
          // permanently deletes. Forward Delete keeps its built-in binding.
          try {
            const targetUrls = new Set([
              "chrome://messenger/content/messenger.xhtml",
              "chrome://messenger/content/messageWindow.xhtml",
            ]);
            Services.obs.addObserver((win) => {
              win.addEventListener(
                "load",
                () => {
                  const href = win.location?.href || "";
                  if (!targetUrls.has(href)) {
                    return;
                  }
                  win.document.addEventListener(
                    "keypress",
                    (event) => {
                      if (
                        event.key !== "Backspace" ||
                        event.defaultPrevented ||
                        event.ctrlKey ||
                        event.altKey
                      ) {
                        return;
                      }
                      const tabmail = win.document.getElementById("tabmail");
                      if (tabmail) {
                        const mode = tabmail.currentTabInfo?.mode?.name;
                        if (mode !== "mail3PaneTab" && mode !== "mailMessageTab") {
                          return;
                        }
                      }
                      let el = win.document.activeElement;
                      while (el) {
                        if (el.localName === "browser" && el.isRemoteBrowser) {
                          return;
                        }
                        if (el.shadowRoot?.activeElement) {
                          el = el.shadowRoot.activeElement;
                        } else if (el.contentDocument?.activeElement) {
                          el = el.contentDocument.activeElement;
                        } else {
                          break;
                        }
                      }
                      if (el) {
                        const tag = el.localName?.toLowerCase();
                        if (
                          tag === "input" ||
                          tag === "textarea" ||
                          tag === "select" ||
                          el.isContentEditable ||
                          el.ownerDocument?.designMode === "on"
                        ) {
                          return;
                        }
                      }
                      if (event.repeat) {
                        event.preventDefault();
                        return;
                      }
                      const cmd = event.shiftKey ? "cmd_shiftDelete" : "cmd_delete";
                      const controller =
                        win.document.commandDispatcher?.getControllerForCommand(cmd);
                      if (controller && controller.isCommandEnabled(cmd)) {
                        controller.doCommand(cmd);
                        event.preventDefault();
                        event.stopPropagation();
                      }
                    },
                    { mozSystemGroup: true }
                  );
                },
                { once: true }
              );
            }, "chrome-document-global-created");
          } catch (e) {
            Cu.reportError(e);
          }
        '';
      };

      thunderbirdDir = "${config.home.homeDirectory}/.thunderbird";
    in
    {
      config = lib.mkIf (cfg.enableNiri && pkgs.stdenv.hostPlatform.isLinux) {
        home.packages = [ thunderbirdPkg ];

        # Thunderbird owns profiles.ini/installs.ini; keep pre-activation snapshots
        # matching modules/zen.nix so a profile mapping can always be recovered.
        home.activation.snapshotThunderbirdIni = lib.hm.dag.entryBefore [ "linkGeneration" ] ''
          tb=${lib.escapeShellArg thunderbirdDir}
          if [[ -d "$tb" ]]; then
            run mkdir -p "$tb/ini-snapshots"
            stamp=$(date +%Y%m%d-%H%M%S)
            for f in profiles.ini installs.ini; do
              if [[ -f "$tb/$f" ]]; then
                run cp -p "$tb/$f" "$tb/ini-snapshots/$f.$stamp"
                ( ls -t "$tb/ini-snapshots/$f."* 2>/dev/null || true ) | tail -n +21 | while read -r old; do
                  run rm -f "$old"
                done
              fi
            done
          fi
        '';
      };
    };
}
