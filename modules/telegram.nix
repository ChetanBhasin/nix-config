{
  flake.modules.darwin.telegram =
    { config, lib, ... }:
    {
      homebrew.casks = lib.mkIf config.darwin-config-manager.enableExtras [ "telegram-desktop" ];
    };

  flake.modules.nixos.telegram = {
    services.flatpak.enable = true;
  };

  flake.modules.homeManager.telegram =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      config = lib.mkIf (config.home-config-manager.enableExtras && pkgs.stdenv.hostPlatform.isLinux) {
        # Install once outside the Nix build; subsequent updates use `flatpak update --user`.
        home.activation.installTelegram = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
          if ! ${pkgs.flatpak}/bin/flatpak info --user org.telegram.desktop >/dev/null 2>&1; then
            run ${pkgs.flatpak}/bin/flatpak remote-add --user --if-not-exists \
              flathub https://dl.flathub.org/repo/flathub.flatpakrepo
            run ${pkgs.flatpak}/bin/flatpak install --user --noninteractive --assumeyes \
              flathub org.telegram.desktop
          fi
        '';
      };
    };
}
