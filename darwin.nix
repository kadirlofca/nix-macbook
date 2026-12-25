{
  lib,
  pkgs,
  user,
  host,
  ...
}:
let
  # user and host come from flake.nix (specialArgs).
  home = "/Users/${user}";

  # Settings with no preferences file: keyboard backlight, Night Shift, charge
  # limit. See tools/mac-settings.m; run at every switch (postActivation).
  macSettings = pkgs.runCommandCC "mac-settings" { } ''
    mkdir -p $out/bin
    $CC -Wall -fobjc-arc -framework Foundation -framework CoreGraphics -framework CoreServices -framework AVFoundation \
      -o $out/bin/mac-settings ${./tools/mac-settings.m}
  '';

in
{
  nixpkgs.hostPlatform = "aarch64-darwin";
  system.primaryUser = user;
  system.stateVersion = 6;

  # Determinate Nix owns the install, the daemon and /etc/nix settings. Its
  # module (flake.nix) turns nix-darwin's Nix management off (nix.enable) and
  # writes /etc/nix/nix.custom.conf, Determinate's file for your own settings.
  determinateNix.enable = true;
  # Garbage collection: Determinate's own collector frees unused store paths
  # when the disk runs low (its default, stated here). Old rollback points are
  # deleted at every switch (postActivation); their space is freed then.
  determinateNix.determinateNixd.garbageCollector.strategy = "automatic";

  networking.hostName = host;
  networking.localHostName = host;

  users.users.${user} = {
    name = user;
    inherit home;
  };

  security.pam.services.sudo_local.touchIdAuth = true;

  # Fonts for every app (installed to /Library/Fonts/Nix Fonts).
  # Atkinson Hyperlegible Mono: the font of Ghostty (home.nix) and Orca's UI (postActivation).
  fonts.packages = [ pkgs.atkinson-hyperlegible-mono ];

  # No telemetry from command-line tools, in every shell. Homebrew: usage
  # analytics. Claude Code: usage telemetry and error reports.
  environment.variables = {
    HOMEBREW_NO_ANALYTICS = "1";
    DISABLE_TELEMETRY = "1";
    DISABLE_ERROR_REPORTING = "1";
  };

  # Tab completion is set up once, by home-manager's ~/.zshrc, which runs
  # after your packages' completion folders are added. The system-wide
  # /etc/zshrc would otherwise run it first as well, adding about 0.3 s to
  # every new terminal. The prompt (promptInit) stays as it is.
  programs.zsh.enableCompletion = false;
  programs.zsh.enableBashCompletion = false;

  homebrew = {
    enable = true;
    onActivation = {
      autoUpdate = false;
      # A switch never replaces an installed app: macOS lets only programs with
      # App Management permission do that. Apps that update themselves keep
      # doing so (allowed: an app may update itself); the casks marked
      # "no self-update" below are upgraded by hand with
      # `brew upgrade --cask <name>`.
      upgrade = false;
      # Removes undeclared formulae and casks but keeps their data and settings.
      # "zap" would also delete app data (e.g. Docker's images) with no prompt.
      cleanup = "uninstall";
      extraEnv.HOMEBREW_NO_ANALYTICS = "1"; # activation runs outside your shell
    };
    brews = [ ];
    casks = [
      "docker-desktop"
      "affinity"
      "blender" # no self-update
      "whatsapp"
      "microsoft-teams"
      "fluidvoice" # offline speech-to-text dictation
      "yubico-authenticator" # no self-update
      "claude-code"
      # Runs local models (MLX and GGUF) and serves them on
      # http://127.0.0.1:1234 (OpenAI- and Anthropic-style APIs). Updates
      # itself.
      "lm-studio"
      "ghostty" # the default terminal, see postActivation
      # Zen browser. Configured by the zen-browser module in home.nix
      # (policies, extensions, containers, spaces); updates itself.
      "zen"
      # OmniWM: tiling window manager (github.com/OmniNull/OmniWM). Started at
      # login by launchd.user.agents.omniwm below; updates itself. Its settings
      # are in omniwm/ in this repo (home.nix). Also links omniwmctl into the PATH.
      "omniwm"
      # VPN. Its DNS is pointed at the website blocker at every update
      # (blocker/). An installer package, like microsoft-teams: a first install
      # asks for your password. Both update themselves.
      "mullvad-vpn"
      # Orca (orca.dev): runs coding agents side by side, each in its own git
      # worktree. From Orca's own tap (flake.nix); updates itself.
      "stablyai/orca/orca"
      # Chasm (chasm.raine.dev): a coding agent workspace with a built-in
      # terminal multiplexer. From its own tap (flake.nix); updates itself. Also
      # links the chasm command into the PATH.
      "raine/chasm/chasm"
    ];
  };

  system.defaults = {
    # Displays have separate Spaces: on (macOS's default). OmniWM requires it.
    spaces.spans-displays = false;
    dock = {
      autohide = true;
      autohide-delay = 0.0; # appears as soon as the pointer reaches the edge
      autohide-time-modifier = 0.15; # slides in fast (macOS default 0.5 s)
      expose-animation-duration = 0.15; # fast Mission Control (default ~0.5 s)
      orientation = "right";
      tilesize = 73;
      largesize = 16;
      magnification = false;
      mineffect = "genie";
      minimize-to-application = true;
      launchanim = false;
      show-recents = false;
      show-process-indicators = false;
      showhidden = true;
      static-only = true; # only open apps; nothing is ever pinned
      persistent-apps = [ ]; # clear Apple's default pinned apps
      persistent-others = [ ]; # and the Downloads stack
      mru-spaces = true;
      expose-group-apps = true;
      # Hot corners: all off (1 = no action).
      wvous-tl-corner = 1;
      wvous-tr-corner = 1;
      wvous-bl-corner = 1;
      wvous-br-corner = 1;
    };
    # Screenshots (⇧⌘3, ⇧⌘4, ⇧⌘5) go to the clipboard, with no preview thumbnail
    # in the corner. Screen recordings still save as files.
    screencapture = {
      target = "clipboard";
      show-thumbnail = false;
    };
    # Menu bar. Shown: clock, battery (no percentage), Control Center, and Sound
    # only while in use. Hidden: Spotlight, Siri, Wi-Fi, Bluetooth, AirDrop,
    # Focus, Now Playing, Voice Control and the input menu. The per-item choices live in the ByHost file, which nix-darwin's
    # controlcenter.* options write under the wrong name (no hardware UUID), so
    # they are set with home-manager's currentHostDefaults in home.nix instead.
    menuExtraClock = {
      IsAnalog = false;
      ShowDayOfWeek = true;
      ShowDate = 0; # 0 = when space allows
      ShowSeconds = false;
      ShowAMPM = true;
      FlashDateSeparators = false;
    };
    CustomUserPreferences = {
      # Keyboard shortcuts (System Settings > Keyboard > Keyboard Shortcuts), the
      # whole list: numbered "symbolic hotkeys" (numbers and keys from
      # KeyboardSettings.appex's DefaultShortcutsTable.xml, macOS 27.3). Window
      # shortcuts macOS would otherwise compete with OmniWM for are off; the
      # rest are this Mac's values (read 2026-12-21). One changed in System
      # Settings returns to this at the next update.
      "com.apple.symbolichotkeys".AppleSymbolicHotKeys =
        let
          off = char: key: mods: {
            enabled = false;
            value = {
              parameters = [
                char
                key
                mods
              ];
              type = "standard";
            };
          };
          disabled = {
            enabled = false;
          };
        in
        {
          "15" = disabled; # Dock, Launchpad and display shortcuts (off on this Mac)
          "16" = disabled;
          "17" = disabled;
          "18" = disabled;
          "19" = disabled;
          "20" = disabled;
          "21" = disabled;
          "22" = disabled;
          "23" = disabled;
          "24" = disabled;
          "25" = disabled;
          "26" = disabled;
          "27" = off 96 50 1048576; # ⌘` move focus to next window
          "36" = off 65535 103 8388608; # F11 show desktop
          "37" = off 65535 103 8519680; # (its slow-motion ⇧ variant)
          "60" = off 32 49 262144; # ⌃Space previous input source
          "61" = off 32 49 786432; # ⌃⌥Space next input source
          "79".enabled = true; # Mission Control: move left a space
          "80".enabled = true; # (with ⇧)
          "81".enabled = true; # move right a space
          "82".enabled = true; # (with ⇧)
          "164" = off 65535 65535 0; # (no key; off on this Mac)
          "233" = off 109 46 1048576; # ⌘M minimize
          "237" = off 102 3 8650752; # Globe-⌃F fill
          "238" = off 99 8 8650752; # Globe-⌃C center
          "240" = off 65535 123 8650752; # Globe-⌃← left half
          "241" = off 65535 124 8650752; # Globe-⌃→ right half
          "242" = off 65535 126 8650752; # Globe-⌃↑ top half
          "243" = off 65535 125 8650752; # Globe-⌃↓ bottom half
          "248" = off 65535 123 8781824; # Globe-⌃⇧← arrange left & right
          "249" = off 65535 124 8781824; # Globe-⌃⇧→ arrange right & left
          "250" = off 65535 126 8781824; # Globe-⌃⇧↑ arrange top & bottom
          "251" = off 65535 125 8781824; # Globe-⌃⇧↓ arrange bottom & top
        };
      "com.apple.controlcenter" = {
        # Menu bar always hides automatically.
        # 0 always, 1 on the desktop only, 2 in full screen only, 3 never
        # (checked in System Settings on macOS 27.3).
        AutoHideMenuBarOption = 0;
        # Notifications > Notifications from iPhone > Allow Live Activities.
        # (The other two switches there are in a store macOS doesn't let
        # scripts read or write; they're on by default.)
        RemoteLiveActivitiesEnabled = true;
        # Menu Bar → Recent documents, applications, and servers: None
        # (read from this Mac after setting it by hand, 2026-12-19).
        NumberOfRecents = 0;
      };
      # Privacy & Security > Analytics & Improvements and Apple Advertising, per
      # user (keys from the CIS macOS benchmark). 2 = don't share. The Mac-wide
      # analytics switches are set in postActivation below.
      "com.apple.assistant.support" = {
        "Siri Data Sharing Opt-In Status" = 2; # Improve Siri & Dictation
        "Search Queries Data Sharing Status" = 2; # Help Apple improve search
      };
      "com.apple.AdLib" = {
        allowApplePersonalizedAdvertising = false; # Personalized Ads
        allowIdentifierForAdvertising = false;
      };
      # Desktop & Dock → Dim widgets on desktop: Always. 0 always, 1 never,
      # 2 automatically (each checked in System Settings on macOS 27.3).
      "com.apple.widgets".widgetAppearance = 0;
      # FluidVoice starts itself at login (its own login item; its path in
      # /Applications never changes), without its window and without a Dock icon.
      # A plain `open` would show both, so nothing else launches it.
      "com.FluidApp.app" = {
        LaunchAtStartup = true;
        ShowMainWindowAtLoginLaunch = false;
        ShowInDock = false;
        # Battery: the dictation pill stays on screen, transparent, between
        # recordings. With the glass style (clearGlass) FluidVoice redrew it
        # at about 5% CPU all day (2026-12-22); a solid style is cheaper to
        # draw. The other styles: smokedGlass (also glass), light, dark.
        # Read when FluidVoice starts.
        OverlayMaterial = "dark";
        # Debug logs were on (written to ~/Library/Logs/Fluid); not needed.
        EnableDebugLogs = false;
      };
      "com.apple.Siri".StatusMenuVisible = false;
      "com.apple.TextInputMenu".visible = false;
      # Faster, not removed: Quick Look and the full-screen toolbar slide
      # (defaults about 0.3 s). Apps pick these up when they next start.
      NSGlobalDomain = {
        QLPanelAnimationDuration = 0.15;
        NSToolbarFullScreenAnimationDuration = 0.15;
      };
      # The Screenshot app (⇧⌘5) keeps its own copy of the destination.
      "com.apple.screencapture"."target-screenshot" = "clipboard";
    };
    finder = {
      AppleShowAllExtensions = true;
      AppleShowAllFiles = false; # hidden files stay hidden
      ShowPathbar = true;
      ShowStatusBar = false;
      FXPreferredViewStyle = "Nlsv"; # list view
      _FXSortFoldersFirst = true;
      FXEnableExtensionChangeWarning = true;
      FXRemoveOldTrashItems = true; # empty Trash after 30 days
      QuitMenuItem = true; # Finder > Quit Finder (⌘Q)
      # No drive icons on the desktop.
      ShowHardDrivesOnDesktop = false;
      ShowExternalHardDrivesOnDesktop = false;
      ShowRemovableMediaOnDesktop = false;
      ShowMountedServersOnDesktop = false;
    };
    NSGlobalDomain = {
      KeyRepeat = 2;
      InitialKeyRepeat = 15;
      ApplePressAndHoldEnabled = false;
      # Faster, not removed: sheets and window zoom in Mac apps (default 0.2 s).
      NSWindowResizeTime = 0.1;
      # Hold ⌃⌘ and drag anywhere in a window to move it (next login).
      NSWindowShouldDragOnGesture = true;
      _HIHideMenuBar = true; # see AutoHideMenuBarOption above

      AppleInterfaceStyle = "Dark";
      AppleInterfaceStyleSwitchesAutomatically = false;
      AppleICUForce24HourTime = false; # 12-hour clock

      # Developer style: no automatic text changes.
      NSAutomaticCapitalizationEnabled = false;
      NSAutomaticPeriodSubstitutionEnabled = false;
      NSAutomaticSpellingCorrectionEnabled = false;
      NSAutomaticQuoteSubstitutionEnabled = false;
      NSAutomaticDashSubstitutionEnabled = false;
      NSAutomaticInlinePredictionEnabled = false;

      "com.apple.swipescrolldirection" = true; # natural scrolling
      "com.apple.trackpad.scaling" = 1.0; # tracking speed: 6th of 10 slider steps
    };

    trackpad = {
      Clicking = false; # tap to click off
      TrackpadRightClick = true; # two-finger click
      TrackpadThreeFingerDrag = false;
      # Three fingers belong to OmniWM (scrolling its column strip). macOS's
      # swipes stay on four fingers: between full-screen apps and Spaces
      # (sideways), Mission Control and App Exposé (up/down). 0 off, 2 on.
      TrackpadThreeFingerHorizSwipeGesture = 0;
      TrackpadThreeFingerVertSwipeGesture = 0;
      TrackpadFourFingerHorizSwipeGesture = 2;
      TrackpadFourFingerVertSwipeGesture = 2;
      # Click feedback "Light" (0 light, 1 medium, 2 firm).
      FirstClickThreshold = 0;
      SecondClickThreshold = 0;
    };

    WindowManager = {
      GloballyEnabled = false; # Stage Manager off
      EnableStandardClickToShowDesktop = false;
      EnableTiledWindowMargins = false;
      EnableTilingByEdgeDrag = true;
      AppWindowGroupingBehavior = true;
    };

    SoftwareUpdate.AutomaticallyInstallMacOSUpdates = true;
    # The rest of General > Software Update > Automatic updates, all on: check,
    # download, security responses and system files, App Store apps.
    # Full paths: nix-darwin runs these `defaults write`s as root, and a bare
    # domain would land in root's own preferences (/var/root/Library/Preferences).
    CustomSystemPreferences = {
      "/Library/Preferences/com.apple.SoftwareUpdate" = {
        AutomaticCheckEnabled = true;
        AutomaticDownload = true;
        CriticalUpdateInstall = true;
        ConfigDataInstall = true;
      };
      "/Library/Preferences/com.apple.commerce".AutoUpdate = true;
      # Battery > Options: optimize video streaming on battery (Mac-wide).
      "/Library/Preferences/.GlobalPreferences"."com.apple.coremedia.optimizeVideoStreamingOnBattery" =
        true;
    };
    loginwindow.GuestEnabled = false; # no Guest User at the login window
  };

  networking.applicationFirewall.enable = true;

  # Sleep timers, as on this Mac (pmset -g custom, read 2026-12-17): the computer
  # sleeps after 1 minute on battery and on power (power.sleep.computer, the
  # same for both). The display sleeps after 2 minutes on battery and 10 on
  # power; nix-darwin's power.sleep.display sets one value for both, so that
  # one calls pmset directly at every switch.
  power.sleep.computer = 1;

  # mkAfter: runs after home-manager's activation (also in postActivation), so
  # Zen.app exists when the default browser is set below.
  # Every step here only warns when it fails. The activation script stops at
  # the first failing command (set -e), after Homebrew, launchd and home-manager
  # have already been applied but before /run/current-system moves to the new
  # system, so a failure here would only leave a half-finished switch.
  system.activationScripts.postActivation.text = lib.mkAfter ''
    warn() { echo "warning: $1" >&2; }

    /usr/bin/pmset -b displaysleep 2 || warn "battery display sleep (pmset)"
    /usr/bin/pmset -c displaysleep 10 || warn "power adapter display sleep (pmset)"

    as_primary_user() { launchctl asuser "$(id -u -- ${user})" sudo --user=${user} -- "$@"; }

    # Keyboard shortcuts (com.apple.symbolichotkeys, in CustomUserPreferences)
    # apply without logging out.
    as_primary_user /System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u || true

    # Finder: snap to grid on the desktop and in icon view. These sit in nested
    # dictionaries that `defaults write` can only replace whole, so edit a copy
    # with PlistBuddy and import it back. Folders with their own saved view keep
    # it. Finder restarts only when something changed.
    finder_grid() {
      local f changed=0 v
      # macOS's mktemp: the one on PATH here is GNU, which needs X's in the name.
      f=$(as_primary_user /usr/bin/mktemp /tmp/finder-grid.XXXXXX) || return 1
      as_primary_user defaults export com.apple.finder "$f"
      # Add fails when the key already exists; that's expected.
      pb() { as_primary_user /usr/libexec/PlistBuddy -c "$1" "$f" >/dev/null 2>&1 || true; }
      for v in DesktopViewSettings StandardViewSettings FK_StandardViewSettings; do
        if [ "$(as_primary_user /usr/libexec/PlistBuddy -c "Print :$v:IconViewSettings:arrangeBy" "$f" 2>/dev/null)" != grid ]; then
          pb "Add :$v dict"; pb "Add :$v:IconViewSettings dict"
          pb "Delete :$v:IconViewSettings:arrangeBy"
          pb "Add :$v:IconViewSettings:arrangeBy string grid"
          changed=1
        fi
      done
      if [ "$changed" = 1 ]; then
        as_primary_user defaults import com.apple.finder "$f"
        killall Finder 2>/dev/null || true
      fi
      rm -f "$f"
    }
    # A failure here only warns: it must never stop the rest of the switch.
    finder_grid || warn "Finder snap to grid"

    # Analytics & Improvements: don't share Mac analytics with Apple or with
    # app developers. Mac-wide, so root writes it. Shell, not
    # CustomSystemPreferences: nix-darwin doesn't quote the domain, and this
    # path has a space ("Application Support"). Homebrew's analytics are off
    # through HOMEBREW_NO_ANALYTICS (environment and activation).
    defaults write "/Library/Application Support/CrashReporter/DiagnosticMessagesHistory.plist" AutoSubmit -bool false \
      || warn "Mac analytics off"
    defaults write "/Library/Application Support/CrashReporter/DiagnosticMessagesHistory.plist" ThirdPartyDataSubmit -bool false \
      || warn "analytics for app developers off"

    # Orca: default UI zoom 110% and UI font Atkinson Hyperlegible Mono (the
    # font is installed by fonts.packages above). Orca's managed policy has no
    # keys for these, so they are written into its own settings file
    # (orca-data.json) with jq: ui.uiZoomLevel is Chromium's zoom level, where
    # 1.2^level is the scale (log 1.1 / log 1.2 = 0.5228 for 110%), and
    # settings.appFontFamily is the UI font. Orca rewrites that file when it
    # quits, which would undo the edit, so a running Orca is left alone; the
    # next switch with Orca closed applies it. Shell, as no option expresses it.
    orca_defaults() {
      local f="/Users/${user}/Library/Application Support/orca/orca-data.json"
      [ -f "$f" ] || return 0
      if pgrep -qx Orca; then
        warn "Orca is open: UI zoom and font not applied (quit Orca, then run update)"
        return 0
      fi
      as_primary_user /bin/sh -c '
        ${pkgs.jq}/bin/jq ".ui.uiZoomLevel = 0.5228 | .settings.appFontFamily = \"Atkinson Hyperlegible Mono\"" "$1" > "$1.tmp" \
          && /bin/mv "$1.tmp" "$1"
      ' _ "$f"
    }
    orca_defaults || warn "Orca UI zoom and font"

    # Orca: product telemetry off, through its managed policy (the file an
    # admin's MDM would deploy; orca.dev/docs/managed-configuration). It wins
    # over the in-app setting. Orca locks itself if this file is malformed, so
    # `defaults` writes it (always a valid plist), root-owned and 0644. macOS
    # can clear Managed Preferences that no profile backs; every switch puts it
    # back. Pseudonymous telemetry only: no prompts, code or paths.
    # (An if/then, not `a && b && c || warn`: shellcheck SC2015 fails the CI
    # build on that shape. A failure still only warns, never aborts a switch.)
    if defaults write "/Library/Managed Preferences/com.stablyai.orca" disableTelemetry -bool true \
      && chown root:wheel "/Library/Managed Preferences/com.stablyai.orca.plist" \
      && chmod 644 "/Library/Managed Preferences/com.stablyai.orca.plist"; then
      :
    else
      warn "Orca telemetry off"
    fi

    # Lock screen picture: black, like the desktop. desktoppr (home.nix) doesn't
    # update the copy the lock screen reads, so it fell back to Apple's default.
    # Tested on macOS 26 (2026-12-18).
    # The per-user folder belongs to you (and the lock screen's group), so the
    # picture is copied as you: root writing into a folder you own would follow
    # a link placed there. The file takes the folder's group. Root only
    # creates the folder, inside a parent root owns.
    lock_picture() {
      local uuid parent="/Library/Caches/Desktop Pictures" dir
      local src="/System/Library/Desktop Pictures/Solid Colors/Black.png"
      uuid=$(dscl . -read /Users/${user} GeneratedUID | awk '{ print $2 }') || return 1
      [ -n "$uuid" ] || return 1
      dir="$parent/$uuid"
      sudo -u ${user} cmp -s "$src" "$dir/lockscreen.png" && return 0
      mkdir -p "$parent" || return 1
      [ ! -L "$parent" ] && [ -O "$parent" ] && [ ! -L "$dir" ] || return 1
      mkdir -p "$dir" && chown ${user}:_securityagent "$dir" && chmod 750 "$dir" || return 1
      sudo -u ${user} /bin/cp -f "$src" "$dir/lockscreen.png" \
        && sudo -u ${user} /bin/chmod 644 "$dir/lockscreen.png"
    }
    lock_picture || warn "lock screen picture"

    # Lock Screen: require password 1 minute after the screen saver starts or the
    # display turns off. macOS 13+ ignores the old com.apple.screensaver keys;
    # only sysadminctl changes it, and it needs the user's password. So: set it
    # only when it differs, and only from `update` in a terminal (it asks for the
    # password; a switch without a terminal just notes it). UNTESTED (the setter).
    if ! as_primary_user sysadminctl -screenLock status 2>&1 | grep -q "delay is 60 seconds"; then
      if [ -t 0 ]; then
        echo "Lock Screen: setting password delay to 1 minute; enter your login password:"
        as_primary_user sysadminctl -screenLock 60 -password - \
          || echo "warning: setting the Lock Screen password delay failed"
      else
        echo "note: Lock Screen password delay isn't 1 minute; run update in a terminal to set it"
      fi
    fi

    # Battery: don't dim the display on battery (no nix-darwin option). Video
    # streaming is in CustomSystemPreferences; the notification tells running
    # apps it changed.
    /usr/bin/pmset -b lessbright 0 || warn "no dimming on battery (pmset)"
    /usr/bin/notifyutil -p com.apple.coremedia.optimizeVideoStreamingOnBattery || true

    # Ghostty opens what Terminal opens by default: .command and .tool scripts
    # and executables. Not folders or .sh files (Ghostty can claim those too, but
    # then a double-click opens a terminal instead of Finder or an editor).
    # Homebrew has installed Ghostty by now; register it so Launch Services
    # knows it before the first launch.
    if [ -d /Applications/Ghostty.app ]; then
      as_primary_user /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f /Applications/Ghostty.app \
        || warn "registering Ghostty"
      for type in .command .tool public.unix-executable; do
        as_primary_user ${pkgs.duti}/bin/duti -s com.mitchellh.ghostty "$type" all || true
      done
    fi

    # Rollback points older than 30 days are deleted at every switch (never the
    # current one; `darwin-rebuild --list-generations` shows them). Their store
    # paths are freed by Determinate's collector, or now: sudo nix-collect-garbage
    /nix/var/nix/profiles/default/bin/nix-env -p /nix/var/nix/profiles/system \
      --delete-generations 30d || warn "deleting generations older than 30 days"
    # Logs in /var/log/nix-macbook (the website blocker's) are kept 90 days.
    find /var/log/nix-macbook -name '*.log' -mtime +90 -delete 2>/dev/null || true

    # Settings with no preferences file (tools/mac-settings.m), as you, at
    # every switch. Display: no automatic brightness. Keyboard: adjusts in low
    # light, brightness 1/16 (the lowest step of the brightness keys above
    # off), off after 5 s without input. Night Shift: sunset to sunrise (needs
    # Location Services for System Services > Setting time zone), colour
    # temperature 50%. Charge limit 85% (macOS 26.4+). Finder sidebar:
    # ~/Projects in Favorites. Display: "Default" resolution. Continuity
    # Camera: off.
    as_primary_user ${macSettings}/bin/mac-settings --display-auto 0 --keyboard-auto 1 \
      --keyboard-brightness 0.0625 --keyboard-idle-dim 5 --night-shift sunset \
      --night-shift-strength 0.5 --charge-limit 85 --finder-favorite ${home}/Projects \
      --display-resolution default --continuity-camera 0 \
      || warn "mac-settings (display, keyboard, Night Shift, charge limit, Finder favorite)"

    # Zen as the default browser, at every switch where it isn't. macOS asks
    # you to confirm a browser change (always, by design), so the dialog
    # appears only when something else had become the default.
    zen=/Applications/Zen.app # the Homebrew cask
    if [ -d "$zen" ] && ! as_primary_user ${pkgs.duti}/bin/duti -d http 2>/dev/null | grep -qx app.zen-browser.zen; then
      as_primary_user /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$zen" \
        || warn "registering Zen"
      # URL schemes take no role argument (with one, duti reads them as file types
      # and fails with error -50); file types need one.
      for scheme in http https; do
        as_primary_user ${pkgs.duti}/bin/duti -s app.zen-browser.zen "$scheme" || warn "Zen as the $scheme browser"
      done
      for type in public.html public.xhtml .html .htm; do
        as_primary_user ${pkgs.duti}/bin/duti -s app.zen-browser.zen "$type" all || true
      done
    fi
  '';

  # OmniWM at login. Its own "Start at login" switch (SMAppService) keeps its
  # state in macOS's login-items database, which no config can set; a launchd
  # agent is the declarative equivalent. Leave OmniWM's own switch off, or it
  # is started twice (the second launch just brings the running one forward).
  launchd.user.agents.omniwm.serviceConfig = {
    ProgramArguments = [
      "/usr/bin/open"
      "-a"
      "/Applications/OmniWM.app"
    ];
    RunAtLoad = true;
  };

  home-manager = {
    useGlobalPkgs = true;
    useUserPackages = true;
    backupFileExtension = "backup";
    overwriteBackup = true; # a stale .backup must not abort every switch
    users.${user} = import ./home.nix;
  };
}
