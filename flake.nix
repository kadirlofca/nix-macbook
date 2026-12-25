{
  description = "kadir-macbook: nix-darwin + home-manager + nix-homebrew";

  inputs = {
    # Rolling branches. flake.lock pins the exact commits; the GitHub Update
    # workflow moves them to the newest versions daily, after they build.
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    zen-browser = {
      url = "github:0xc000022070/zen-browser-flake";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };
    # Determinate Nix's nix-darwin module: hands Nix's settings in /etc/nix to
    # Determinate (its documented setup for nix-darwin). Its own inputs are not
    # overridden, as its README says.
    determinate.url = "https://flakehub.com/f/DeterminateSystems/determinate/3";
    nix-homebrew.url = "github:zhaofengli/nix-homebrew";
    homebrew-core = {
      url = "github:homebrew/homebrew-core";
      flake = false;
    };
    homebrew-cask = {
      url = "github:homebrew/homebrew-cask";
      flake = false;
    };
    # Orca's own tap (its cask lives in its source repo, github.com/stablyai/orca).
    homebrew-orca = {
      url = "github:stablyai/orca";
      flake = false;
    };
    # Chasm's own tap (github.com/raine/homebrew-chasm).
    homebrew-chasm = {
      url = "github:raine/homebrew-chasm";
      flake = false;
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      nix-darwin,
      home-manager,
      nix-homebrew,
      homebrew-core,
      homebrew-cask,
      homebrew-orca,
      homebrew-chasm,
      zen-browser,
      determinate,
      ...
    }:
    let
      # The values used everywhere else. bootstrap.sh repeats them, because it
      # runs before Nix exists; keep them in step.
      user = "kadirlofca";
      host = "kadir-macbook";
    in
    {
      # What CI builds (`nix build`): the whole system, without activating it.
      packages.aarch64-darwin.default = self.darwinConfigurations.${host}.system;
      # nix-darwin's darwin-rebuild, built from this flake's pinned inputs (its
      # nixpkgs follows ours). bootstrap.sh runs it for the first switch; running
      # `nix-darwin#darwin-rebuild` directly would fetch nix-darwin's own nixpkgs.
      packages.aarch64-darwin.darwin-rebuild = nix-darwin.packages.aarch64-darwin.darwin-rebuild;

      # `nix fmt` formats every .nix file (nixfmt, the official Nix style).
      formatter.aarch64-darwin = nixpkgs.legacyPackages.aarch64-darwin.nixfmt-tree;
      # The style and lint check CI runs first (`nix flake check` runs it too):
      # nixfmt (formatted?), deadnix (unused code), statix (Nix anti-patterns;
      # rules turned off in statix.toml).
      checks.aarch64-darwin.lint =
        let
          pkgs = nixpkgs.legacyPackages.aarch64-darwin;
        in
        pkgs.runCommand "lint"
          {
            nativeBuildInputs = [
              pkgs.nixfmt
              pkgs.deadnix
              pkgs.statix
            ];
          }
          ''
            cd ${self}
            nixfmt --check $(find . -name '*.nix')
            deadnix --fail .
            statix check .
            touch $out
          '';

      darwinConfigurations.${host} = nix-darwin.lib.darwinSystem {
        # Passed to every module as arguments (darwin.nix takes them).
        specialArgs = { inherit user host; };
        modules = [
          ./darwin.nix
          determinate.darwinModules.default
          ./blocker # website blocking for the whole Mac
          # Records the commit each system was built from (darwin-version --configuration-revision shows it).
          { system.configurationRevision = self.rev or self.dirtyRev or null; }
          home-manager.darwinModules.home-manager
          { home-manager.sharedModules = [ zen-browser.homeModules.beta ]; }
          nix-homebrew.darwinModules.nix-homebrew
          ({ config, ... }: {
            nix-homebrew = {
              enable = true;
              inherit user;
              taps = {
                "homebrew/homebrew-core" = homebrew-core;
                "homebrew/homebrew-cask" = homebrew-cask;
                "stablyai/homebrew-orca" = homebrew-orca;
                "raine/homebrew-chasm" = homebrew-chasm;
              };
              mutableTaps = false;
            };
            # keep nix-darwin's tap list aligned with nix-homebrew
            homebrew.taps = builtins.attrNames config.nix-homebrew.taps;
          })
        ];
      };
    };
}
