{ pkgs }:

# Pin upstream's full-frame pane border work until it lands in a tmux release.
# PR: https://github.com/tmux/tmux/pull/5433
# Source/security updates from nixpkgs do not flow through this pin; review it regularly.
pkgs.tmux.overrideAttrs (old: {
  version = "next-3.9";

  src = pkgs.fetchFromGitHub {
    owner = "tmux";
    repo = "tmux";
    rev = "3da625177a25a20946bbc2d3e7518eedb2d7decf";
    hash = "sha256-f/sCDM+she5eto0WvF5RrhIXrBuUcHHzrNhnu0mg59Y=";
  };

  meta = old.meta // {
    changelog = "https://github.com/tmux/tmux/pull/5433";
  };
})
