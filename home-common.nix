# Settings shared by every user on this Mac (kadirlofca and the work user
# d2sol): terminal, window manager, wallpaper, direnv and git defaults.
# Each user's own file (home.nix, home-d2sol.nix) imports this one.
{ config, pkgs, ... }: {
  home.stateVersion = "26.05";

  programs.zsh = {
    enable = true;
    # Shown in every new terminal while the last update has failed.
    initContent = ''
      if [[ -r /var/db/nix-macbook-update.failed ]]; then
        print -P "%F{red}nix-macbook: last update failed:%f $(< /var/db/nix-macbook-update.failed)"
        print "  Log: /var/log/auto-update.log   Retry (admin user): update"
      fi
    '';
  };

  # Identity (name, email, signing) is set in each user's own file.
  programs.git = {
    enable = true;
    settings = {
      init.defaultBranch = "main";
      pull.rebase = true;
      rebase.autoStash = true;
      push.autoSetupRemote = true;
      fetch.prune = true;
      diff.algorithm = "histogram";
      merge.conflictStyle = "zdiff3";
    };
    ignores = [ ".DS_Store" ".direnv/" ];
  };

  # Ghostty (installed by the Homebrew cask in darwin.nix; package = null keeps
  # home-manager from installing a second copy). Written to
  # ~/.config/ghostty/config. Reload in Ghostty with ⇧⌘, (or open a new window).
  programs.ghostty = {
    enable = true;
    package = null;
    settings = {
      # Tokyo Night Night's colours on true black: OLED pixels stay off, and it
      # matches the black wallpaper.
      theme = "TokyoNight Night";
      background = "#000000";
    };
  };

  # OmniWM's settings (the app itself is in darwin.nix), from omniwm/ in this
  # repo. The repo wins: every switch puts this file back (force replaces the
  # copy OmniWM writes when you change its Settings window), so make lasting
  # changes in omniwm/settings.luau. OmniWM reloads the file when it changes.
  xdg.configFile."omniwm/settings.luau" = {
    source = ./omniwm/settings.luau;
    force = true;
  };
  # OmniWM script: a focused window grows to full width minus the edge peeks.
  xdg.configFile."omniwm/init.luau" = {
    source = ./omniwm/init.luau;
    force = true;
  };

  # programs.desktoppr is on home-manager master; its options live under `settings`
  # (checked in the module source). Uses Apple's built-in black image because the
  # module has no true solid-color mode.
  programs.desktoppr = {
    enable = true;
    settings = {
      picture = "/System/Library/Desktop Pictures/Solid Colors/Black.png";
      scale = "fill";
    };
  };

  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };
}
