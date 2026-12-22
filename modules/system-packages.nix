let
  systemPackages =
    {
      config,
      pkgs,
      lib,
      ...
    }:
    {
      # Shared system packages available across all platforms (Darwin and Linux)
      environment.systemPackages =
        with pkgs;
        [
          # Development environments and secret management
          devenv
          (lib.hiPrio secretspec) # Prefer the standalone CLI over devenv's bundled copy.

          # Development Build Tools
          autoconf
          automake
          libtool
          pkg-config
          cmake
          gnumake
        ]
        ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [
          gcc
        ]
        ++ [
          openssl
          libpq

          # Container and Infrastructure Tools
          docker
          docker-buildx
          docker-compose
          kubectl
          kubectx
          kubernetes-helm
          helmfile
          argocd
          terraform
          opentofu
          just
          doppler
          tea

          # Development Languages and Runtimes
          bun
          uv
          python313
          rustup
          go
          nodejs

          # Database and API Tools
          amazon-ecr-credential-helper
          protobuf
          protox
          grpc
          httpie

          # Security and Network Tools
          curl
          wget
          nmap

          # File and Archive Tools
          zip
          unzip
          gnutar

          antigravity-cli
          antigravity-hub
          antigravity-ide
          (pkgs.callPackage ../packages/ccode.nix { })
        ]
        ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [
          # macOS uses the Homebrew cask claude-code@latest.
          claude-code
        ]
        ++ [

          # Git and Version Control
          git
          git-lfs

          # System Monitoring and Process Management
          htop
          tree

          # Text Processing and Utilities
          jq
          yq

          # Image Processing
          tesseract
          poppler

          # Development IDE Support
          nil # Nix LSP
        ];
    };
in
{
  flake.modules.darwin.system-packages = systemPackages;
  flake.modules.nixos.system-packages = systemPackages;
}
