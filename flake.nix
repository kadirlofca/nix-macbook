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
    nix-homebrew.url = "github:zhaofengli/nix-homebrew";
    homebrew-core = { url = "github:homebrew/homebrew-core"; flake = false; };
    homebrew-cask = { url = "github:homebrew/homebrew-cask"; flake = false; };
  };

  outputs = inputs@{ self, nixpkgs, nix-darwin, home-manager, nix-homebrew
                   , homebrew-core, homebrew-cask, zen-browser, ... }:
  let
    # The values used everywhere else. bootstrap.sh repeats them, because it
    # runs before Nix exists; keep them in step.
    user = "kadirlofca";
    host = "kadir-macbook";
    # Fetched over HTTPS so the unattended updater needs no SSH key; pushes go
    # over SSH (url.pushInsteadOf in home.nix).
    repoUrl = "https://github.com/kadirlofca/nix-macbook.git";
  in {
    # What CI builds (`nix build`): the whole system, without activating it.
    packages.aarch64-darwin.default = self.darwinConfigurations.${host}.system;
    # nix-darwin's darwin-rebuild, built from this flake's pinned inputs (its
    # nixpkgs follows ours). bootstrap.sh runs it for the first switch; running
    # `nix-darwin#darwin-rebuild` directly would fetch nix-darwin's own nixpkgs.
    packages.aarch64-darwin.darwin-rebuild = nix-darwin.packages.aarch64-darwin.darwin-rebuild;

    darwinConfigurations.${host} = nix-darwin.lib.darwinSystem {
      # Passed to every module as arguments (darwin.nix takes them).
      specialArgs = { inherit user host repoUrl; };
      modules = [
        ./darwin.nix
        # The updater and the website blocker: kept apart from darwin.nix
        # because changes to them wait out the blocker's cool-down.
        ./updater.nix
        ./blocker
        # Records the commit each system was built from (darwin-version shows it).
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
