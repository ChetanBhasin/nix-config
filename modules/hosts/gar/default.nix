{ config, inputs, ... }:
let
  modules = config.flake.modules;
in
{
  flake.modules.nixos.gar = {
    imports = [
      ./_hardware.nix
      modules.nixos.desktop
    ];

    networking.hostName = "gar";
    system.stateVersion = "26.05";
  };

  flake.nixosConfigurations.gar = inputs.nixpkgs.lib.nixosSystem {
    system = "x86_64-linux";
    modules = [
      modules.nixos.gar
      modules.nixos.nix
      modules.nixos.user
      modules.nixos.nixpkgs
      modules.nixos.theme
    ];
  };
}
