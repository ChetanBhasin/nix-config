{ config, ... }:
let
  themeModule = config.flake.modules.homeManager.theme;
in
{
  flake.modules.homeManager.neovim =
    # Standalone NeoVim module for Home Manager
    # Can be imported by other flakes via: inputs.nix-config.homeManagerModules.neovim
    {
      config,
      pkgs,
      lib,
      ...
    }:

    let
      cfg = config.cb.neovim;
      bazelLsp = pkgs.callPackage ../../packages/bazel-lsp.nix { };
      rustGlancer = pkgs.callPackage ../../packages/rust-glancer.nix { };
      smartSplitsTmux = pkgs.callPackage ../../packages/smart-splits-backend-tmux.nix { };

      # Path to the neovim lua config directory (relative to this module)
      nvimConfigPath = ../../home/neovim/config;
    in
    {
      imports = [ themeModule ];

      options.cb.neovim = {
        enable = lib.mkEnableOption "Chetan's NeoVim configuration";

        rustLsp = lib.mkOption {
          type = lib.types.enum [
            "rust-analyzer"
            "rust-glancer"
          ];
          default = "rust-glancer";
          description = "Which Rust language server Neovim should use for `.rs` files.";
        };

        defaultEditor = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Set NeoVim as the default editor";
        };

        withNodeJs = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Enable Node.js integration for NeoVim";
        };

        withPython3 = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Enable Python 3 integration for NeoVim";
        };

        withRuby = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "Enable Ruby integration for NeoVim";
        };

        enableTmuxIntegration = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Enable smart-splits for seamless Neovim and multiplexer navigation";
        };

        extraPackages = lib.mkOption {
          type = lib.types.listOf lib.types.package;
          default = [ ];
          description = "Additional packages to add to NeoVim's PATH";
        };

        extraPlugins = lib.mkOption {
          type = lib.types.listOf lib.types.package;
          default = [ ];
          description = "Additional NeoVim plugins";
        };

        treesitterGrammars = lib.mkOption {
          type = lib.types.either (lib.types.enum [ "all" ]) (lib.types.listOf lib.types.str);
          default = "all";
          description = "Treesitter grammars to install. Use 'all' for comprehensive language support or a list of specific grammars.";
        };
      };

      config = lib.mkIf cfg.enable {
        stylix.enable = lib.mkDefault true;
        stylix.targets.neovim = {
          enable = lib.mkDefault true;
          plugin = "base16-nvim";
        };
        programs.neovim = {
          sideloadInitLua = true;
          enable = true;
          defaultEditor = cfg.defaultEditor;
          viAlias = true;
          vimAlias = true;
          vimdiffAlias = true;
          withNodeJs = cfg.withNodeJs;
          withPython3 = cfg.withPython3;
          withRuby = cfg.withRuby;

          extraPackages =
            with pkgs;
            [
              # Lua ecosystem
              lua
              lua-language-server
              stylua

              # Nix ecosystem
              deadnix
              statix
              nixd
              nixfmt

              # Language servers
              terraform-lsp
              awk-language-server
              gawk # AWK formatter used by Conform
              bazelLsp
              bazelisk # Bazel backend used by bazel-lsp
              buildifier
              just-lsp
              taplo
              yamllint
              gopls

              # Languages
              go
              just # Formatter/runtime used by just-lsp

              # Utilities
              ctags
              ruff
              ripgrep
              gzip

              # Python debugging
              python313Packages.debugpy

              # Version control TUIs
              lazygit
              lazyjj
              dockerfile-language-server
              typescript-language-server
              yaml-language-server
            ]
            ++ lib.optional (cfg.rustLsp == "rust-glancer") rustGlancer
            ++ cfg.extraPackages;

          plugins =
            with pkgs.vimPlugins;
            [
              # Core utilities
              plenary-nvim
              vim-cool
              comment-nvim
              vim-smoothie
              nvim-autopairs
              legendary-nvim
              which-key-nvim
              dressing-nvim
              fidget-nvim

              # File navigation
              telescope-nvim
              telescope-ui-select-nvim
              telescope-fzf-native-nvim
              nvim-tree-lua
              nvim-web-devicons

              # UI enhancements
              lualine-nvim
              bufferline-nvim
              alpha-nvim
              indent-blankline-nvim
              rainbow-delimiters-nvim
              nvim-colorizer-lua
              lspkind-nvim

              # Productivity
              FTerm-nvim
              undotree
              todo-comments-nvim
              trouble-nvim

              # Version control
              gitsigns-nvim
              lazygit-nvim
              lazyjj-nvim

              # FZF integration
              fzf-vim

              # Mini plugins
              mini-nvim

              # Formatting
              conform-nvim

              # LSP
              nvim-lspconfig
              lsp_signature-nvim
              nvim-lint
              mason-nvim
              mason-lspconfig-nvim

              # Snippets
              luasnip
              friendly-snippets

              # Completion
              nvim-cmp
              cmp-nvim-lsp
              cmp_luasnip
              cmp-path

              # Debug Adapter Protocol
              nvim-dap
              nvim-dap-python
              nvim-dap-ui
            ]
            # rustaceanvim auto-starts rust-analyzer even without explicit setup.
            ++ lib.optional (cfg.rustLsp == "rust-analyzer") rustaceanvim
            # Multiplexer integration (option name retained for compatibility)
            ++ lib.optionals cfg.enableTmuxIntegration [
              smart-splits-nvim
              smartSplitsTmux
            ]
            # Treesitter with comprehensive language support
            ++ [
              (nvim-treesitter.withPlugins (
                p:
                if cfg.treesitterGrammars == "all" then
                  with p;
                  [
                    astro
                    awk
                    bash
                    c
                    c_sharp
                    cmake
                    clojure
                    comment
                    commonlisp
                    cpp
                    css
                    csv
                    cuda
                    dart
                    dhall
                    diff
                    dockerfile
                    editorconfig
                    elixir
                    elm
                    erlang
                    fortran
                    git_config
                    git_rebase
                    gitattributes
                    gitcommit
                    gitignore
                    gleam
                    go
                    goctl
                    godot_resource
                    gomod
                    gosum
                    gotmpl
                    gowork
                    gpg
                    graphql
                    haskell
                    hcl
                    helm
                    hjson
                    hocon
                    html
                    http
                    hurl
                    ini
                    ispc
                    java
                    javascript
                    jq
                    jsdoc
                    json
                    json5
                    jsonnet
                    julia
                    just
                    kconfig
                    kotlin
                    latex
                    linkerscript
                    llvm
                    lua
                    luadoc
                    luap
                    luau
                    make
                    markdown
                    markdown_inline
                    matlab
                    mermaid
                    meson
                    mlir
                    nginx
                    nim
                    ninja
                    nix
                    ocaml
                    ocaml_interface
                    ocamllex
                    pem
                    php
                    phpdoc
                    pod
                    powershell
                    printf
                    prisma
                    promql
                    proto
                    puppet
                    purescript
                    pymanifest
                    python
                    query
                    rasi
                    readline
                    regex
                    requirements
                    rescript
                    robot
                    ruby
                    rust
                    scala
                    scheme
                    scss
                    slint
                    snakemake
                    solidity
                    ssh_config
                    starlark
                    strace
                    svelte
                    swift
                    tcl
                    templ
                    terraform
                    textproto
                    thrift
                    tlaplus
                    todotxt
                    toml
                    tsv
                    tsx
                    twig
                    typescript
                    typespec
                    typoscript
                    typst
                    v
                    vim
                    vimdoc
                    vue
                    wing
                    wit
                    xml
                    yaml
                    zig
                  ]
                else
                  map (name: p.${name}) cfg.treesitterGrammars
              ))
            ]
            ++ cfg.extraPlugins;
        };

        # Link the NeoVim lua configuration
        xdg.configFile."nvim".source = nvimConfigPath;
        xdg.configFile."nvim".recursive = true;

        xdg.configFile."nvim/lua/custom/palette.lua".text =
          "return "
          + lib.generators.toLua { } (
            config.lib.stylix.palette
            // {
              name = config.lib.stylix.colors.scheme;
              polarity = config.stylix.polarity;
              dim_neutral = config.lib.stylix.palette.dimNeutral;
              soft_neutral = config.lib.stylix.palette.softNeutral;
              primary_accent = config.lib.stylix.palette.primaryAccent;
              primary_surface = config.lib.stylix.palette.primarySurface;
              border = config.lib.stylix.palette.inactiveBorder;
            }
          );

        xdg.configFile."nvim/lua/custom/rust_lsp_choice.lua".text = ''
          return "${cfg.rustLsp}"
        '';
      };
    };
}
