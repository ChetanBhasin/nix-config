# Exportable Home Manager Modules

This repository exports standalone Home Manager modules for editors, terminal tools, and multiplexers, usable in your own Nix flake.

## Repository organization

The repository uses Dendritic flake-parts modules: auto-imported files in
`modules/` contribute named Darwin, NixOS, or Home Manager modules. Features keep
related system and user contributions together; hosts in `modules/hosts/`
select them. `flake.nix` only declares inputs and imports the module tree.
Paths prefixed with `_` are excluded from discovery and can hold private
ordinary modules: `modules/hosts/boris/default.nix` directly imports its
`_hardware.nix`.

Host-specific Home Manager settings are inline with each host's system settings.
The personal terminal files merge into one `terminal-personal` module selected
by the home profile. `modules/exports.nix` owns the public Home Manager aliases
and the Darwin host-output option declaration.

The public `homeManagerModules` entry points and `cb.*` options are unchanged.
They are ordinary standalone Home Manager modules; consumers do not need
flake-parts or import-tree. The personal implementations in each feature remain
separate where their behavior differs. App assets stay in `home/`, raw package
expressions in `packages/`, and palette data in `theme/`, outside auto-import.

## Themes with Stylix

`modules/stylix.nix` owns the theme registry and `cb.theme` selector. Berrit stays
the default; no host opts into Navy automatically.

| Preset | Palette and chrome | Font | Wallpaper |
| --- | --- | --- | --- |
| `berrit` | Original warm palette, amber filled tabs and pane frames | JetBrains Mono Nerd Font | Original Orbital Lesson |
| `navy` | Dark navy, muted red focus, matching normal/bright fog text, quiet status surfaces | Lilex Nerd Font | Same Orbital Lesson composition recolored in navy/red |

To choose Navy, add this one line inside the existing host module body, such as
`flake.modules.darwin.hugh` in `modules/hosts/hugh.nix`:

```nix
cb.theme = "navy";
```

The host's Home Manager configuration inherits that selection. Remove the line
or use `cb.theme = "berrit";` to return to Berrit. A standalone Home Manager
consumer can select the same preset alongside any enabled public feature:

```nix
{
  cb.theme = "navy";
  cb.terminal.enable = true;
}
```

Native Stylix targets configure Alacritty, Bat, FZF, Starship, Neovim and
Hyprlock. Neovim keeps its local highlight layer after the native colorscheme;
tmux, Niri, Waybar, Ironbar, Fuzzel, SwayNC and SwayOSD retain their layouts using the same
evaluated palette.
Berrit keeps amber active window borders; Navy uses muted red focus borders. Both
present their crisp wallpaper on the Hyprlock lock screen. Linux also uses Stylix for GTK, fontconfig and the console.
Explicit Stylix palette, font and image settings remain available as overrides.

Every public module imports Stylix itself and keeps `cb.*.enable = false` by
default. Enabling a feature enables its theme. Importing disabled features does
not enable programs or install fonts. Consumers need neither flake-parts nor an
additional Stylix import. Omit a separate direct import of
`inputs.stylix.homeModules.stylix`: the anonymous upstream initializer cannot
be imported twice. When system Stylix already integrates Home Manager,
the module uses that integration.

Customize through standard Stylix options in the same Home Manager module:

```nix
{ pkgs, ... }: {
  cb.terminal.enable = true;
  stylix = {
    base16Scheme = "${pkgs.base16-schemes}/share/themes/gruvbox-dark-hard.yaml";
    polarity = "dark";
    fonts.monospace = {
      package = pkgs.nerd-fonts.jetbrains-mono;
      name = "JetBrainsMono Nerd Font";
    };
    fonts.sizes.terminal = 14;
    opacity.terminal = 1.0;
  };
}
```

On repository hosts, set these options at the system level to let Home Manager
inherit them. Explicit Stylix settings can also override an individual user's
colors or fonts. `stylix.override.base0A` changes Berrit's shared focus accent;
`stylix.override.base0F` changes Navy's. Both presets derive custom UI colors from
the effective Stylix palette, so direct palette overrides still propagate.
macOS stays dark by default; explicitly setting system `stylix.polarity = "light"`
selects light appearance on activation (a logout/login may be needed).
Browser profiles and other app-owned state remain outside theme management.
The personal lazyjj wrapper passes its Stylix highlight on the command line;
Home Manager does not own the writable jj user configuration.

Repository hosts select `home/wallpapers/berrit.png` or `navy.png` through
`stylix.image`. Both are 5120 × 2160 renders with editable, fully resolved SVGs.
Berrit preserves the original artwork byte-for-byte; Navy changes only its
colors. Personal profiles expose the selected image at
`~/Pictures/Wallpapers/current.png`. The macOS wallpaper agent checks at login
and every 30 seconds, changing only a visible Space whose image differs.
Niri displays the same image with `swaybg` (placed behind the overview backdrop). Public terminal/editor/tmux exports do
not set an image or install an agent. Override with `stylix.image = ./my-wallpaper.png;`.
Palette changes do not recolor the static image. See
[wallpaper notes](../home/wallpapers/README.md).

## Personal application themes

The personal profile also enables native Stylix colors for LazyGit, K9s, Zed
and Obsidian. These integrations stay outside the public feature exports.

- LazyGit merges the writable user config with a generated theme via
  `LG_CONFIG_FILE`; its selected row uses the shared dark surface.
- K9s selects the generated `stylix` skin through `K9S_SKIN`. Cluster settings
  and the writable main config remain app-owned.
- Zed installs the stable **Base16 Chetan** theme. Select it once in an existing
  installation; changing `cb.theme` then updates its colors under the same name.
- Obsidian installs **chetan-stylix.css** into existing vaults found through the
  app's vault registry. Enable that CSS snippet once in each existing vault.
  The installer updates only its marked snippet and preserves other files.

Missing LazyGit/Zed settings and Obsidian appearance files are seeded only if
absent. Existing settings, editor fonts and sizes, and vault contents remain
app-owned. Zed and Obsidian font targets are disabled. Firefox and Zen are outside
this integration. Apply the configuration and start a new shell for the CLI
environment variables to take effect.

## Quick Start

Add this repository as a flake input and import the modules you need:

```nix
{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixpkgs-unstable";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    cb-config.url = "github:chetanbhasin/nix-config";
  };

  outputs = { nixpkgs, home-manager, cb-config, ... }: {
    homeConfigurations.myuser = home-manager.lib.homeManagerConfiguration {
      pkgs = nixpkgs.legacyPackages.aarch64-darwin;
      modules = [
        cb-config.homeManagerModules.neovim
        cb-config.homeManagerModules.terminal
        cb-config.homeManagerModules.tmux
        {
          cb.neovim.enable = true;
          cb.terminal.enable = true;
          cb.tmux.enable = true;
        }
      ];
    };
  };
}
```

## Available Modules

### `homeManagerModules.neovim`

Full-featured NeoVim IDE with LSP, treesitter, completion, and 50+ curated plugins.

#### Options

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `cb.neovim.enable` | boolean | `false` | Enable the NeoVim configuration |
| `cb.neovim.rustLsp` | `"rust-glancer"` or `"rust-analyzer"` | `"rust-glancer"` | Select the Rust server; rustaceanvim is installed only for rust-analyzer |
| `cb.neovim.defaultEditor` | boolean | `true` | Set NeoVim as the default `$EDITOR` |
| `cb.neovim.withNodeJs` | boolean | `true` | Enable Node.js integration |
| `cb.neovim.withPython3` | boolean | `true` | Enable Python 3 integration |
| `cb.neovim.enableTmuxIntegration` | boolean | `true` | Include vim-tmux-navigator for seamless pane navigation |
| `cb.neovim.extraPackages` | list of packages | `[]` | Additional packages to add to NeoVim's PATH |
| `cb.neovim.extraPlugins` | list of packages | `[]` | Additional NeoVim plugins |
| `cb.neovim.treesitterGrammars` | `"all"` or list of strings | `"all"` | Treesitter grammars to install |

#### Example

```nix
{
  cb.neovim = {
    enable = true;
    defaultEditor = true;
    enableTmuxIntegration = true;

    # Add custom packages available to NeoVim
    extraPackages = with pkgs; [ nodejs_20 ];

    # Add custom plugins
    extraPlugins = with pkgs.vimPlugins; [ vim-surround ];

    # Install only specific treesitter grammars
    treesitterGrammars = [ "rust" "go" "python" "nix" "lua" ];
  };
}
```

#### Included Features

- **LSP**: nvim-lspconfig, mason.nvim for automatic LSP installation
- **Completion**: nvim-cmp with multiple sources (LSP, snippets, buffer, path, git, tmux)
- **Syntax**: Treesitter with 100+ language grammars
- **Navigation**: Telescope, nvim-tree, FZF integration
- **Git**: gitsigns, lazygit, lazyjj integration
- **Languages**: Enhanced support for Rust, Go, Python, Nix, TypeScript
- **Debug**: DAP (Debug Adapter Protocol) for Python
- **Theme**: Stylix colors (Berrit by default) with local highlight behavior

---

### `homeManagerModules.terminal`

Complete terminal environment with Zsh, FZF, Starship prompt, and more.

#### Options

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `cb.terminal.enable` | boolean | `false` | Enable the terminal configuration |
| `cb.terminal.enableZsh` | boolean | `true` | Enable Zsh with plugins |
| `cb.terminal.enableFzf` | boolean | `true` | Enable FZF with custom keybindings |
| `cb.terminal.enableStarship` | boolean | `true` | Enable Starship prompt |
| `cb.terminal.enableDirenv` | boolean | `true` | Enable direnv with nix-direnv |
| `cb.terminal.enableZoxide` | boolean | `true` | Enable zoxide (smart cd) |
| `cb.terminal.enableAlacritty` | boolean | `true` | Enable Alacritty terminal config |
| `cb.terminal.enableDevEnvironment` | boolean | `false` | Enable development env vars (OpenSSL, rdkafka paths) |
| `cb.terminal.viMode` | boolean | `true` | Enable vi mode for Zsh |
| `cb.terminal.historySize` | integer | `50000` | Number of history entries |
| `cb.terminal.extraZshConfig` | string | `""` | Additional Zsh configuration |
| `cb.terminal.extraAliases` | attrs | `{}` | Additional shell aliases |

#### Example

```nix
{
  cb.terminal = {
    enable = true;
    enableZsh = true;
    enableFzf = true;
    enableStarship = true;
    viMode = true;

    # Disable components you don't need
    enableAlacritty = false;  # If using a different terminal

    # Add custom aliases
    extraAliases = {
      ll = "eza -la";
      vim = "nvim";
    };

    # Add custom Zsh configuration
    extraZshConfig = ''
      export MY_VAR="value"
    '';
  };
}
```

#### Included Features

- **Zsh Plugins**: syntax-highlighting, fzf-tab, history-substring-search
- **FZF**: Custom keybindings with vim-style navigation (Alt+j/k)
- **Starship**: Minimal prompt with git, kubernetes, language version indicators
- **Direnv**: Automatic environment switching with nix-direnv
- **Zoxide**: Smart directory jumping
- **Alacritty**: Pre-configured terminal emulator settings
- **Shell Functions**: Kubernetes helpers, git FZF integrations, extract utility

---

### `homeManagerModules.tmux`

Modern tmux configuration with session management, FZF integration, and the Berrit theme.

#### Options

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `cb.tmux.enable` | boolean | `false` | Enable the tmux configuration |
| `cb.tmux.package` | package | pinned full-frame tmux build | Override the tmux package; the default tracks upstream PR #5433 and adds rounded pane corners |
| `cb.tmux.prefix` | string | `"C-Space"` | Tmux prefix key |
| `cb.tmux.enableVimIntegration` | boolean | `true` | Enable vim-tmux-navigator |
| `cb.tmux.enableSessionPersistence` | boolean | `true` | Enable resurrect/continuum |
| `cb.tmux.enableFzfIntegration` | boolean | `true` | Enable FZF-powered features |
| `cb.tmux.enableThumbs` | boolean | `true` | Enable tmux-thumbs (vimium-like hints) |
| `cb.tmux.fleet.enable` | boolean | `false` | Enable the local/SSH session manager under `Prefix S` |
| `cb.tmux.fleet.sshTargets` | list of strings | `[]` | Optional directional SSH targets (aliases, DNS names, IPv4/IPv6, or `[user@]host`) |
| `cb.tmux.shell` | string | Nix-managed `zsh` | Default shell executable |
| `cb.tmux.historyLimit` | integer | `50000` | Scrollback buffer size |
| `cb.tmux.extraConfig` | string | `""` | Additional tmux configuration |
| `cb.tmux.extraPlugins` | list of packages | `[]` | Additional tmux plugins |

The default package pins upstream tmux commit `3da6251`, which includes PR [#5433](https://github.com/tmux/tmux/pull/5433) and rounded pane borders, until the features reach a release. Set `cb.tmux.package = pkgs.tmux` to stay on stock tmux; the configuration will load normally but use heavy joined pane dividers instead of full rounded frames.

#### Example

```nix
{
  cb.tmux = {
    enable = true;
    prefix = "C-a";  # Use traditional prefix instead of C-Space
    enableVimIntegration = true;
    enableSessionPersistence = true;
    fleet = {
      enable = true;
      sshTargets = [ "chetan@192.168.1.170" "workstation" ];
    };

    # Add custom configuration
    extraConfig = ''
      set -g status-position top
    '';

    # Add custom plugins
    extraPlugins = with pkgs.tmuxPlugins; [ nord ];
  };
}
```

#### Included Features

- **Prefix**: `C-Space` (ergonomic, no conflicts)
- **Navigation**: vim-tmux-navigator for seamless splits
- **Sessions**: resurrect, continuum for automatic save/restore
- **Fleet picker**: Searchable local and SSH-backed tmux sessions from a
  daemon-maintained, per-host cache without nested tmux
- **FZF**: Session switcher, URL picker, content extractor
- **Theme**: Custom status line using the shared Stylix palette
- **Pane focus**: Rounded four-sided active frame with a slight gutter, using
  the pinned upstream separate-border implementation
- **Which-Key**: Discoverable command palette via `Prefix Space`
- **Thumbs**: Vimium-style hints for text selection

#### Fleet prerequisites and lifecycle

Enable `cb.tmux.fleet` on every host whose sessions should be listed. On the
origin, configured `sshTargets` are directional destinations and initially
appear as one disconnected/reconnect row each. Ad-hoc targets accept safe
`[user@]host`, DNS, IPv4/IPv6, or OpenSSH-alias values and are remembered in a
bounded local history. No destination needs to reach another peer or connect
back to the origin.

`Prefix S` opens the centered, searchable combined picker directly when fleet
mode is enabled; otherwise it uses tmux's normal session tree. Lowercase
`Prefix s` always opens the Sessions submenu, whose actions remain
`Prefix s n/r/k/d`. Selecting reconnect runs foreground OpenSSH authentication.
After success, the per-user daemon retains a dedicated control master and
refreshes that host's tmux sessions independently in the background. Healthy
hosts therefore remain immediately available when another host fails.

The same tmux-fleet generation and `~/.local/libexec/tmux-fleet` helper are
required on each remote. Missing or incompatible helpers produce an explicit
unsupported row. Ready hosts contribute every remote session plus a new-session
action. Attach revalidates the cached host and session identity atomically;
normal remote detach or managed `Prefix S` returns to the origin picker without
nesting tmux. Home Manager manages the daemon as a systemd user service on Linux
and a launchd agent on macOS.

For protocol details, state paths, standalone configuration, and
troubleshooting, see the
[`tmux-fleet` README](../packages/tmux-fleet/README.md).

#### Key Bindings

`Prefix` below means `C-Space` by default; `cb.tmux.prefix` changes only that
first chord.

| Binding | Action |
|---------|--------|
| `Prefix Space` | Main command palette |
| `Prefix F` | FZF action palette |
| `Prefix P` | Project switcher |
| `Prefix S` | FZF session switcher |
| `Prefix ?` | Show help menu |
| `Prefix s` | Sessions submenu (`n/r/k/d`) |
| `Prefix w` | Windows menu |
| `Prefix p` | Panes menu |
| `Prefix g` | Git menu |
| `Prefix f` | Find menu |
| `Alt+1-5` | Quick session switch |

---

### `homeManagerModules.default`

Convenience module that imports all exported Home Manager modules.

```nix
{
  imports = [ cb-config.homeManagerModules.default ];

  cb.neovim.enable = true;
  cb.terminal.enable = true;
  cb.tmux.enable = true;
}
```

## Platform Support

All modules support both macOS (Darwin) and Linux:

- **macOS**: Uses pbcopy for clipboard, includes SDK paths for native compilation
- **Linux**: Uses wl-copy/xclip for clipboard, appropriate paths for Linux

Platform-specific behavior is handled automatically via `pkgs.stdenv.hostPlatform` checks.

## Customization Tips

### Extending NeoVim Plugins

```nix
{
  cb.neovim = {
    enable = true;
    extraPlugins = with pkgs.vimPlugins; [
      vim-surround
      vim-repeat
      targets-vim
    ];
  };
}
```

### Custom Starship Prompt

The terminal module uses starship. To customize further, you can override after importing:

```nix
{
  cb.terminal.enable = true;

  # Override starship settings
  programs.starship.settings.character = {
    success_symbol = "[>](bold green)";
    error_symbol = "[>](bold red)";
  };
}
```

### Using with nix-darwin

```nix
{
  inputs = {
    darwin.url = "github:lnl7/nix-darwin";
    home-manager.url = "github:nix-community/home-manager";
    cb-config.url = "github:chetanbhasin/nix-config";
  };

  outputs = { darwin, home-manager, cb-config, ... }: {
    darwinConfigurations.myhost = darwin.lib.darwinSystem {
      system = "aarch64-darwin";
      modules = [
        home-manager.darwinModules.home-manager
        {
          home-manager.users.myuser = {
            imports = [
              cb-config.homeManagerModules.neovim
              cb-config.homeManagerModules.terminal
              cb-config.homeManagerModules.tmux
            ];
            cb.neovim.enable = true;
            cb.terminal.enable = true;
            cb.tmux.enable = true;
          };
        }
      ];
    };
  };
}
```

## Troubleshooting

### Module Not Found

Ensure you've added the flake input correctly and are using the right attribute path:

```nix
# Correct
cb-config.homeManagerModules.neovim

# Wrong
cb-config.homeModules.neovim  # Wrong attribute name
```

### Conflicting Options

If you have existing NeoVim/Zsh/Tmux configurations, you may get conflicts. Either:

1. Remove your existing configuration
2. Use `lib.mkForce` to override specific options
3. Don't enable the conflicting module component (e.g., `cb.terminal.enableZsh = false`)

### Missing Dependencies

The modules declare their dependencies, but if you encounter missing packages, ensure your nixpkgs is recent enough. These modules are tested against `nixpkgs-unstable`.
