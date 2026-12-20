{ config, inputs, ... }:
let
  modules = config.flake.modules;
in
{
  flake.modules.nixos.boris = {
    imports = [
      ./_hardware.nix
      modules.nixos.desktop
      modules.nixos.remote-unlock
    ];

    networking.hostName = "boris";
    system.stateVersion = "26.05";
  };

  flake.nixosConfigurations.boris = inputs.nixpkgs.lib.nixosSystem {
    system = "x86_64-linux";
    modules = [
      modules.nixos.boris
      modules.nixos.nix
      modules.nixos.user
      modules.nixos.nixpkgs
      modules.nixos.theme
    ];
  };
}
