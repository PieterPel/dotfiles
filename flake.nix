{
  description = "Dendritic flake configuration for NixOS, nix-darwin, and home-manager";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    hyprland = {
      url = "github:hyprwm/Hyprland";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nixvim = {
      url = "github:nix-community/nixvim";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    stylix = {
      url = "github:danth/stylix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    rose-pine-hyprcursor = {
      url = "github:ndom91/rose-pine-hyprcursor";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.hyprlang.follows = "hyprland/hyprlang";
    };

    spicetify-nix = {
      url = "github:Gerg-L/spicetify-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-flatpak = {
      url = "github:gmodena/nix-flatpak/?ref=latest";
    };

    pre-commit-hooks = {
      url = "github:cachix/git-hooks.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nixos-raspberrypi = {
      # nixberry is built on this input's own nixpkgs (nixos-26.05), so the
      # kernel, firmware and RPi media stack (ffmpeg, libcamera, Kodi) come
      # prebuilt from their cachix. Only `develop` is cached: CI pushes from it,
      # and the `nixos-unstable` branch has never been built there.
      #
      url = "github:nvmd/nixos-raspberrypi/develop";
      # WARNING: do not follow our nixpkgs here! Pinned instead to the rev in
      # their flake.lock at the locked commit: Nix otherwise re-resolves their
      # `nixos-26.05` to its latest head, which misses the cache just as badly.
      # Bump both together.
      inputs.nixpkgs.url = "github:NixOS/nixpkgs/2ced669bc364aaadc953d5891c0d3edb6f521a00";
    };

    flake-parts = {
      url = "github:hercules-ci/flake-parts";
    };

    import-tree = {
      url = "github:vic/import-tree";
    };

    determinate = {
      url = "https://flakehub.com/f/DeterminateSystems/determinate/3";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    llm-agents = {
      url = "github:numtide/llm-agents.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    mono = {
      url = "git+https://codeberg.org/PieterPel/mono.git?ref=trunk";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        mono-base.url = "git+https://codeberg.org/PieterPel/base-mono.git";
      };
    };

    harnt-nvim = {
      url = "github:PieterPel/harnt.nvim";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { self
    , nixpkgs
    , flake-parts
    , import-tree
    , ...
    }@inputs:
    flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [
        inputs.flake-parts.flakeModules.modules
        (import-tree ./modules)
        (import-tree ./hosts)
        (import-tree ./flake)
      ];
    };

}
