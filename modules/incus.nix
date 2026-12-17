{
  flake.modules.nixos.incus =
    { config, lib, ... }:
    let
      tailscaleIf = config.services.tailscale.interfaceName;
    in
    {
      # NixOS's Incus module rejects the legacy iptables firewall backend.
      # stateVersion >= 23.11 defaults flushRuleset to false, so reloads leave
      # Incus's own `inet incus` table intact.
      networking = {
        nftables.enable = true;

        # Allow instances on the managed bridge to reach Incus's dnsmasq for DNS,
        # DHCPv4, and DHCPv6 without trusting the entire interface.
        firewall.interfaces = {
          incusbr0 = {
            allowedTCPPorts = [ 53 ];
            allowedUDPPorts = [
              53
              67
              547
            ];
          };
        }
        // lib.optionalAttrs config.services.tailscale.enable {
          # Allow remote Incus API access (port 8443) only over Tailscale.
          ${tailscaleIf}.allowedTCPPorts = [ 8443 ];
        };

        # Keep NetworkManager from managing the bridge owned by Incus.
        networkmanager.unmanaged = [ "interface-name:incusbr0" ];
      };

      virtualisation.incus = {
        enable = true;

        preseed = {
          config = lib.optionalAttrs config.services.tailscale.enable {
            # Bind all interfaces and rely on the firewall above to restrict
            # 8443 to Tailscale, avoiding boot-order races against tailscaled.
            "core.https_address" = ":8443";
          };

          networks = [
            {
              name = "incusbr0";
              type = "bridge";
              config = {
                "ipv4.address" = "10.0.100.1/24";
                "ipv4.nat" = "true";
              };
            }
          ];

          storage_pools = [
            {
              name = "default";
              driver = "btrfs";
              # Pointing `source` at the pool's own path on a btrfs root makes
              # Incus create a native subvolume instead of a sparse loop file and
              # keeps `source` unchanged across `incus-preseed` re-runs.
              config.source = "/var/lib/incus/storage-pools/default";
            }
          ];

          profiles = [
            {
              name = "default";
              devices = {
                eth0 = {
                  name = "eth0";
                  network = "incusbr0";
                  type = "nic";
                };
                root = {
                  path = "/";
                  pool = "default";
                  type = "disk";
                };
              };
            }
          ];
        };
      };
    };
}
