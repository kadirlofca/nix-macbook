{ config, pkgs, ... }: {
  home.stateVersion = "26.05";

  # Everyday command-line tools. Toolchains live in per-project flakes
  # (loaded by direnv), not here.
  home.packages = [
    pkgs.glow # Markdown reader for the terminal: glow README.md
  ];

  # glow: tuned for reading (researched 2026-12-19). About 66-68 characters of
  # text per line (width 72 minus the style's 2-column margins), off-white
  # text, muted accents, long files in a pager. Style: glow/reading.json.
  # Remote images stay off: loading them shares your IP with their host.
  home.file."Library/Preferences/glow/reading.json".source = ./glow/reading.json;
  home.file."Library/Preferences/glow/glow.yml" = {
    force = true; # replaces the default file glow writes on first run
    text = ''
      style: "${config.home.homeDirectory}/Library/Preferences/glow/reading.json"
      width: 72
      pager: true
      mouse: true
      all: false
      showLineNumbers: false
      preserveNewLines: false
      images: true
      imageMaxRows: 20
      loadRemoteImages: false
    '';
  };

  # direnv's hooks need home-manager to manage the shell
  programs.zsh = {
    enable = true;
    # Runs the same updater as the daily job (repo checks, pull, switch), right
    # now and under the same lock.
    shellAliases.update = "sudo nix-macbook-update --now";
    # Tab completion (on by default; stated so it stays on).
    enableCompletion = true;
    # Grey ghost text as you type, accepted with →: from history first, then
    # from completion (scans folders, commands), so `cd Projects/ni` offers
    # `x-macbook/`.
    autosuggestion = {
      enable = true;
      strategy = [
        "history"
        "completion"
      ];
    };
    # Commands red until they are valid, green once they are.
    syntaxHighlighting.enable = true;
    initContent = ''
      # Completion ignores case: `projects/` completes to `Projects/`.
      zstyle ':completion:*' matcher-list 'm:{a-z}={A-Za-z}'

      # Shown in every new terminal while the last update has failed.
      if [[ -r /var/db/nix-macbook-update.failed ]]; then
        print -P "%F{red}nix-macbook: last update failed:%f $(< /var/db/nix-macbook-update.failed)"
        print "  Logs: /var/log/nix-macbook/   Retry: update"
      fi
    '';
  };

  programs.git = {
    enable = true;
    settings = {
      user = {
        name = "Kadir Lofca";
        email = "kadirlofca@outlook.com";
      };
      init.defaultBranch = "main";
      pull.rebase = true;
      rebase.autoStash = true;
      push.autoSetupRemote = true;
      fetch.prune = true;
      diff.algorithm = "histogram";
      merge.conflictStyle = "zdiff3";
      # Clone and fetch GitHub over HTTPS (no key needed, which the unattended
      # updater relies on), push over SSH. SSH keys are set up by hand.
      url."git@github.com:".pushInsteadOf = "https://github.com/";
    };
    # Commit signing with your SSH key, ready but off: once the key exists, set
    # signByDefault = true.
    signing = {
      format = "ssh";
      key = "${config.home.homeDirectory}/.ssh/id_ed25519.pub";
      signByDefault = false;
    };
    ignores = [
      ".DS_Store"
      ".direnv/"
    ];
  };

  # GitHub CLI. Log in once by hand: gh auth login. Clones over SSH, matching
  # the git setup above; it also answers git's HTTPS credential prompts for
  # github.com.
  programs.gh = {
    enable = true;
    gitCredentialHelper.enable = true; # adds the same credential lines through home-manager
    settings.git_protocol = "ssh";
  };

  # programs.desktoppr is on home-manager master; its options live under `settings`
  # (checked in the module source). Uses Apple's built-in black image because the
  # module has no true solid-color mode.
  # Ghostty (installed by the Homebrew cask in darwin.nix; package = null keeps
  # home-manager from installing a second copy). Written to
  # ~/.config/ghostty/config. Reload in Ghostty with ⇧⌘, (or open a new window).
  programs.ghostty = {
    enable = true;
    package = null;
    settings = {
      # Its background is already true black (#000000): OLED pixels stay off,
      # and it matches the black wallpaper.
      theme = "Fahrenheit";
      # 140% of Ghostty's default 13 pt. ⌘+/⌘- still zoom from here, ⌘0 resets to it.
      font-size = 18.2;
      # Braille Institute's mono font, designed for legibility: easily
      # confused characters (0/O, 1/l/I, rn/m) look clearly different.
      # Installed by fonts.packages in darwin.nix.
      font-family = "Atkinson Hyperlegible Mono";
      # No progress bar: apps (e.g. Claude Code) show a sliding blue bar while
      # busy through the OSC 9;4 escape sequence; ignore it.
      progress-style = false;
      # Reading comfort (researched 2026-12-19): about 1.5 line height, and a
      # very dark grey instead of pure black, which glows less around text and
      # avoids OLED smear when scrolling. Replaces the theme's #000000.
      adjust-cell-height = "25%";
      background = "#121212";
    };
  };

  # OmniWM's settings (the app itself is in darwin.nix), from omniwm/ in this
  # repo. The repo wins: every switch puts this file back (force replaces the
  # copy OmniWM writes when you change its Settings window), so make lasting
  # changes in omniwm/settings.luau. OmniWM reloads the file when it changes.
  # Unbound there on purpose: workspace switch/move (⌃⌥[⇧] 1–9) and overview.
  # Mouse-wheel column scrolling has no "off" (turning off scrollEnabled would
  # also stop the three-finger swipe), so its modifier is ⌃⌥⇧⌘, never pressed.
  xdg.configFile."omniwm/settings.luau" = {
    source = ./omniwm/settings.luau;
    force = true;
  };
  # OmniWM script: a focused window grows to full width minus the edge peeks.
  xdg.configFile."omniwm/init.luau" = {
    source = ./omniwm/init.luau;
    force = true;
  };

  programs.desktoppr = {
    enable = true;
    settings = {
      picture = "/System/Library/Desktop Pictures/Solid Colors/Black.png";
      scale = "fill";
    };
  };

  # Zen is installed by this module (zen-browser-flake), not by a Homebrew cask.
  # Values were read from the profile on the old Mac on 2026-11-27. Pinned tabs
  # are deliberately not declared: they hold personal URLs and session tokens.
  # Option names are checked by the build. Close Zen before a switch, or the
  # module skips containers and spaces.
  programs.zen-browser = {
    enable = true;
    darwin.packageMode = "signed"; # keeps Apple code signature intact

    # No telemetry, health reports or studies (Firefox enterprise policies).
    policies.DisableTelemetry = true;
    policies.DisableFirefoxStudies = true;
    # Passwords come from Apple Passwords (iCloud Passwords add-on below);
    # Zen's own password manager is off, so it never saves a copy.
    policies.PasswordManagerEnabled = false;

    policies.ExtensionSettings =
      builtins.mapAttrs
        (_: slug: {
          install_url = "https://addons.mozilla.org/firefox/downloads/latest/${slug}/latest.xpi";
          installation_mode = "force_installed";
        })
        {
          # Slugs checked against the addons.mozilla.org API by extension ID.
          "jid1-q4sG8pYhq8KGHs@jetpack" = "adblock-for-youtube"; # AdBlocker for YouTube
          "password-manager-firefox-extension@apple.com" = "icloud-passwords"; # iCloud Passwords (Apple)
          "uBlock0@raymondhill.net" = "ublock-origin"; # uBlock Origin (Mozilla Recommended)
          # Auto Tab Discard (Mozilla Recommended): unloads idle tabs on a timer.
          # Zen has no timer of its own since 1.12.9b, and Firefox's low-memory
          # unloader is off on macOS (browser.lowMemoryResponseMask = 0, kept so).
          "{c2c003ee-bd69-42a2-b0e9-6f34222cb046}" = "auto-tab-discard";
        };

    # Extension settings through managed storage (the extension's schema.json
    # lists what it accepts). Changes made in its options page still win.
    policies."3rdparty".Extensions = {
      "{c2c003ee-bd69-42a2-b0e9-6f34222cb046}" = {
        period = 3600; # unload tabs idle for 1 hour
        prepends = ""; # no 💤 in front of an unloaded tab's title
      };
      # uBlock Origin's filter lists, re-applied every time it starts (the repo
      # wins over its dashboard). Keys from its assets/assets.json (1.77.4).
      "uBlock0@raymondhill.net".toOverwrite.filterLists = [
        # uBO's defaults ("user-filters" keeps My filters on)
        "user-filters"
        "ublock-filters"
        "ublock-badware"
        "ublock-privacy"
        "ublock-unbreak"
        "ublock-quick-fixes"
        "easylist"
        "easyprivacy"
        "urlhaus-1"
        "plowe-0"
        # more ads, URL tracking parameters, phishing
        "adguard-generic"
        "adguard-spyware-url"
        "curben-phishing"
        # annoyances: cookie notices, pop-ups, social/chat/AI widgets, newsletter
        # and notification prompts, app banners. Not Anti-Facebook (breaks
        # Facebook logins and embeds).
        "adguard-cookies"
        "ublock-cookies-adguard"
        "fanboy-cookiemonster"
        "ublock-cookies-easylist"
        "adguard-social"
        "fanboy-social"
        "adguard-popup-overlays"
        "adguard-mobile-app-banners"
        "adguard-other-annoyances"
        "adguard-widgets"
        "easylist-annoyances"
        "easylist-chat"
        "fanboy-ai-suggestions"
        "easylist-newsletters"
        "easylist-notifications"
        "ublock-annoyances"
      ];
    };

    profiles.default = {
      id = 0;

      settings = {
        "browser.shell.checkDefaultBrowser" = false;
        "browser.warnOnQuitShortcut" = false;
        "extensions.formautofill.addresses.enabled" = false;
        "extensions.formautofill.creditCards.enabled" = false;
        "findbar.highlightAll" = true;
        # Clear form history (what you typed into fields before) when Zen closes,
        # and nothing else. sanitizeOnShutdown turns clearing on; Firefox's
        # defaults would then also clear history, cookies (signing you out) and
        # cache, so those are kept explicitly. Names checked in Firefox's
        # browser/app/profile/firefox.js on 2026-12-17.
        "privacy.history.custom" = true;
        "privacy.sanitize.sanitizeOnShutdown" = true;
        "privacy.clearOnShutdown_v2.formdata" = true;
        "privacy.clearOnShutdown_v2.browsingHistoryAndDownloads" = false;
        "privacy.clearOnShutdown_v2.historyFormDataAndDownloads" = false; # older name
        "privacy.clearOnShutdown_v2.cookiesAndStorage" = false;
        "privacy.clearOnShutdown_v2.cache" = false;
        "privacy.clearOnShutdown_v2.siteSettings" = false;
        "sidebar.visibility" = "hide-launcher";
        "zen.glance.enabled" = false;
        "zen.swipe.is-fast-swipe" = false;
        "zen.tabs.show-newtab-vertical" = false;
        "zen.view.compact.enable-at-startup" = true;
        "zen.view.window.scheme" = 0;
      };

      search = {
        force = true;
        default = "ddg";
      };

      mods = [
        "6f11c932-b992-433e-8c80-56a613cc511e" # Left close button
      ];

      # Zen rewrites containers.json as a real file; force keeps switches from
      # tripping over it.
      containersForce = true;
      # Only Personal and Work; containersForce removes any others.
      containers = {
        Personal = {
          id = 1;
          icon = "fingerprint";
          color = "blue";
        };
        Work = {
          id = 2;
          icon = "briefcase";
          color = "orange";
        };
      };

      # Only Personal and Work, in that order; spacesForce removes any others.
      # Personal is first, so Zen opens in it when it has no last-used space.
      spacesForce = true;
      spaces = {
        Personal = {
          position = 1000;
          icon = "chrome://browser/skin/zen-icons/selectable/star-1.svg";
          container = 1;
          theme = {
            type = "gradient";
            colors = [
              {
                red = 54;
                green = 54;
                blue = 54;
                algorithm = "floating";
                type = "explicit-lightness";
                lightness = 21;
              }
            ];
            opacity = 0.35;
            texture = 0.25;
          };
        };
        # The id is the space Zen made first (once named "Space"), so it keeps
        # its tabs.
        Work = {
          id = "00e3986d-badc-416e-bad6-f62a9dc625be";
          position = 2000;
          icon = "chrome://browser/skin/zen-icons/selectable/briefcase.svg";
          container = 2;
          theme = {
            type = "gradient";
            colors = [
              {
                # Light gray-blue.
                red = 128;
                green = 144;
                blue = 168;
                algorithm = "floating";
                type = "explicit-lightness";
                lightness = 58;
              }
            ];
            opacity = 0.35;
            texture = 0.25;
          };
        };
      };
    };
  };

  # Settings macOS keeps per Mac (the ByHost files). nix-darwin's controlcenter
  # options write these under the wrong file name, so they live here.
  # Menu bar items take effect at the next login (no ControlCenter restart, so
  # the nightly update doesn't flicker the menu bar).
  targets.darwin.currentHostDefaults = {
    "com.apple.controlcenter" = {
      # 2 = show when active, 8 = don't show; this Mac's values.
      BatteryShowPercentage = false;
      Sound = 2;
      WiFi = 8;
      Bluetooth = 8;
      AirDrop = 8;
      FocusModes = 8;
      NowPlaying = 8;
      Spotlight = 8;
      VoiceControl = 8;
      # Menu Bar → Show suggestions in Control Gallery: off.
      ShowSuggestions = false;
    };
    # Wallpaper → Clock Appearance → Show large clock: On screen saver and lock
    # screen (unset, it was "On lock screen only").
    "com.apple.screensaver".showClock = true;
    # Spotlight's menu bar icon is Spotlight's own setting since macOS 26.
    "com.apple.Spotlight".MenuItemHidden = true;
  };

  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };
}
