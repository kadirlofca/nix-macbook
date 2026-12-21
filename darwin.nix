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

  # The background jobs' logs: one file per job and day in /var/log/nix-macbook/,
  # e.g. cleanup-2026-12-20.log; runs on the same day append to it. Files older
  # than 90 days are deleted.
  logsTo = job: ''
    mkdir -p /var/log/nix-macbook
    find /var/log/nix-macbook -name '*.log' -mtime +90 -delete
    log=/var/log/nix-macbook/${job}-$(date +%F).log
    touch "$log" && chmod 644 "$log"
    exec > >(tee -a "$log") 2>&1
  '';

  # Garbage collection, run by the weekly job. Keeps the newest 3 generations of
  # the system and of home-manager and deletes the rest, then collects
  # unreferenced store paths, hard-links duplicates and clears Homebrew's cache.
  nixMacbookGc = pkgs.writeShellScriptBin "nix-macbook-gc" ''
    export PATH=/nix/var/nix/profiles/default/bin:/usr/bin:/bin:/usr/sbin:/sbin
    free_gb() { df -k /System/Volumes/Data | awk 'NR==2 { printf "%.1f", $4 / 1048576 }'; }
    ${logsTo "cleanup"}
    echo "=== $(date '+%F %T') · cleanup · $(free_gb) GB free ==="
    nix-env -p /nix/var/nix/profiles/system --delete-generations +3
    # home-manager keeps its profile in one of these, depending on the Nix setup.
    # Your own `nix profile` installs, if any, are pruned the same way.
    for p in ${home}/.local/state/nix/profiles/home-manager \
             /nix/var/nix/profiles/per-user/${user}/home-manager \
             ${home}/.local/state/nix/profiles/profile; do
      if [ -e "$p" ]; then
        /usr/bin/sudo -u ${user} -H /nix/var/nix/profiles/default/bin/nix-env -p "$p" --delete-generations +3
      fi
    done
    nix-collect-garbage
    nix store optimise
    /usr/bin/sudo -u ${user} -H /opt/homebrew/bin/brew cleanup --prune=all
    # Nix's download cache (flake inputs) is never pruned by Nix itself.
    # Yours is deleted as you: as root, a link at ~/.cache could point the
    # deletion anywhere.
    rm -rf /var/root/.cache/nix
    /usr/bin/sudo -u ${user} -H /bin/rm -rf ${home}/.cache/nix
    echo "=== cleanup done · $(free_gb) GB free ==="
  '';

  # Settings with no preferences file: keyboard backlight, Night Shift, charge
  # limit. See tools/mac-settings.m and the agent near the end.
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

  # Determinate Nix owns the install, the daemon and /etc/nix settings
  nix.enable = false;

  networking.hostName = host;
  networking.localHostName = host;

  users.users.${user} = {
    name = user;
    inherit home;
  };

  security.pam.services.sudo_local.touchIdAuth = true;

  # Fonts for every app (installed to /Library/Fonts/Nix Fonts).
  # Atkinson Hyperlegible Mono: Ghostty's font, chosen for legibility (home.nix).
  fonts.packages = [ pkgs.atkinson-hyperlegible-mono ];

  environment.systemPackages = [
    nixMacbookGc
  ];

  # No telemetry from command-line tools, in every shell. Homebrew: usage
  # analytics. Claude Code: usage telemetry and error reports.
  environment.variables = {
    HOMEBREW_NO_ANALYTICS = "1";
    DISABLE_TELEMETRY = "1";
    DISABLE_ERROR_REPORTING = "1";
  };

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
      # http://127.0.0.1:1234 (OpenAI- and Anthropic-style APIs); opencode
      # uses it (home.nix). Updates itself.
      "lm-studio"
      "ghostty" # the default terminal, see postActivation
      # Zen browser. Configured by the zen-browser module in home.nix
      # (policies, extensions, containers, spaces); updates itself.
      "zen"
      # OmniWM: tiling window manager (github.com/OmniNull/OmniWM). Started at
      # login by launchd.user.agents.omniwm below; updates itself. Its settings
      # are in omniwm/ in this repo (home.nix). Also links omniwmctl into the PATH.
      "omniwm"
      # VPN. Its DNS is pointed at the website blocker by the guardian
      # (blocker/). An installer package, like microsoft-teams: a first install
      # asks for your password. Both update themselves.
      "mullvad-vpn"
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
      "com.apple.controlcenter" = {
        # Menu bar always hides automatically.
        # 0 always, 1 on the desktop only, 2 in full screen only, 3 never
        # (checked in System Settings on macOS 27.3).
        AutoHideMenuBarOption = 0;
        "NSStatusItem VisibleCC Clock" = true;
        "NSStatusItem VisibleCC Battery" = true;
        "NSStatusItem VisibleCC BentoBox-0" = true; # the Control Center icon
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
      };
      "com.apple.Spotlight"."NSStatusItem VisibleCC Item-0" = false;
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
  # sleeps after 1 minute on battery and on power; the display after 2 minutes on
  # battery and 10 on power. nix-darwin's power.sleep sets one value for both
  # power sources, so this calls pmset directly at every switch.
  # mkAfter: runs after home-manager's activation (also in postActivation), so
  # Zen.app exists when the default browser is set below.
  # Every step here only warns when it fails. The activation script stops at
  # the first failing command (set -e), after Homebrew, launchd and home-manager
  # have already been applied but before /run/current-system moves to the new
  # system, so a failure here would only leave a half-finished switch.
  system.activationScripts.postActivation.text = lib.mkAfter ''
    warn() { echo "warning: $1" >&2; }

    /usr/bin/pmset -b sleep 1 displaysleep 2 || warn "battery sleep timers (pmset)"
    /usr/bin/pmset -c sleep 1 displaysleep 10 || warn "power adapter sleep timers (pmset)"

    as_primary_user() { launchctl asuser "$(id -u -- ${user})" sudo --user=${user} -- "$@"; }

    # Menu bar: the ByHost values are in home.nix (currentHostDefaults). These
    # keys must be absent, and no option deletes a key, so they stay here.
    # ShowSuggestions belongs in the ByHost file only; this Mac has no
    # "visible" key for hidden items, so drop any a fresh Mac has.
    as_primary_user defaults delete com.apple.controlcenter ShowSuggestions 2>/dev/null || true
    for item in WiFi Bluetooth AirDrop FocusModes NowPlaying Spotlight VoiceControl Sound Siri; do
      as_primary_user defaults delete com.apple.controlcenter "NSStatusItem VisibleCC $item" 2>/dev/null || true
    done

    # Window shortcuts macOS would otherwise compete with OmniWM for, off.
    # System Settings > Keyboard > Keyboard Shortcuts keeps them as numbered
    # symbolic hotkeys (numbers and keys from KeyboardSettings.appex's
    # DefaultShortcutsTable.xml, macOS 27.3). -dict-add leaves the others alone.
    hotkey_off() { # id char keycode modifiers
      as_primary_user defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add "$1" \
        "{ enabled = 0; value = { parameters = ($2, $3, $4); type = standard; }; }" \
        || warn "keyboard shortcut $1 off"
    }
    hotkey_off 27 96 50 1048576            # ⌘` move focus to next window
    hotkey_off 36 65535 103 8388608        # F11 show desktop
    hotkey_off 37 65535 103 8519680        #   (its slow-motion ⇧ variant)
    hotkey_off 233 109 46 1048576          # ⌘M minimize
    hotkey_off 237 102 3 8650752           # Globe-⌃F fill
    hotkey_off 238 99 8 8650752            # Globe-⌃C center
    hotkey_off 240 65535 123 8650752       # Globe-⌃← left half
    hotkey_off 241 65535 124 8650752       # Globe-⌃→ right half
    hotkey_off 242 65535 126 8650752       # Globe-⌃↑ top half
    hotkey_off 243 65535 125 8650752       # Globe-⌃↓ bottom half
    hotkey_off 248 65535 123 8781824       # Globe-⌃⇧← arrange left & right
    hotkey_off 249 65535 124 8781824       # Globe-⌃⇧→ arrange right & left
    hotkey_off 250 65535 126 8781824       # Globe-⌃⇧↑ arrange top & bottom
    hotkey_off 251 65535 125 8781824       # Globe-⌃⇧↓ arrange bottom & top
    as_primary_user /System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u || true

    # Menu-item shortcuts (App Shortcuts, all apps): ⌃⌘F full screen, ⌥⌘H hide
    # others, ⌘M minimize, and ⌘H "Hide <app>", whose title differs per app,
    # so one entry per installed app. '\0' (defaults stores a NUL) leaves the
    # item with no usable key; tested with a small AppKit program, 2026-12-19.
    # Apps pick this up when they next start.
    # Keys go in double quotes: defaults parses its arguments as plists, and a
    # title like "Hide Zen Browser (Beta)" would otherwise read as an array.
    menu_off=()
    menu_key() { local k=''${1//\\/\\\\}; menu_off+=("\"''${k//\"/\\\"}\"" '\0'); }
    for t in "Enter Full Screen" "Exit Full Screen" "Hide Others" "Minimize"; do menu_key "$t"; done
    for app in /Applications/*.app /Applications/*/*.app /System/Applications/*.app \
      /System/Applications/*/*.app \
      /System/Library/CoreServices/Finder.app; do
      [ -d "$app" ] || continue
      for name in "$(basename "$app" .app)" \
        "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleName' "$app/Contents/Info.plist" 2>/dev/null)"; do
        [ -n "$name" ] && menu_key "Hide $name"
      done
    done
    as_primary_user defaults write -g NSUserKeyEquivalents -dict-add "''${menu_off[@]}" \
      || warn "menu shortcuts off (NSUserKeyEquivalents)"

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
    # path has a space ("Application Support"). Homebrew's own analytics switch
    # is per install; turn it off too (HOMEBREW_NO_ANALYTICS covers shells).
    defaults write "/Library/Application Support/CrashReporter/DiagnosticMessagesHistory.plist" AutoSubmit -bool false \
      || warn "Mac analytics off"
    defaults write "/Library/Application Support/CrashReporter/DiagnosticMessagesHistory.plist" ThirdPartyDataSubmit -bool false \
      || warn "analytics for app developers off"
    as_primary_user /opt/homebrew/bin/brew analytics off || true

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

    # Zen as the default browser, once. macOS asks you to confirm the http/https
    # change (it always does, by design), so this runs only on the first switch
    # that finds Zen, leaves a marker, and never overrides a later choice of yours.
    marker=/var/db/nix-macbook.default-browser-set
    zen=/Applications/Zen.app # the Homebrew cask
    if [ ! -e "$marker" ] && [ -d "$zen" ]; then
      as_primary_user /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$zen" \
        || warn "registering Zen"
      # URL schemes take no role argument (with one, duti reads them as file types
      # and fails with error -50); file types need one.
      browser_ok=1
      for scheme in http https; do
        as_primary_user ${pkgs.duti}/bin/duti -s app.zen-browser.zen "$scheme" || browser_ok=0
      done
      for type in public.html public.xhtml .html .htm; do
        as_primary_user ${pkgs.duti}/bin/duti -s app.zen-browser.zen "$type" all || true
      done
      # Only a successful run is final; otherwise the next switch tries again.
      if [ "$browser_ok" = 1 ]; then touch "$marker"; fi
    fi
  '';

  # Weekly cleanup, Sunday 03:00 (on wake if asleep). nix-darwin's nix.gc needs
  # nix.enable, which is off for Determinate. Stopped after 3 h (noted in
  # launchd-errors.log).
  # The work is in nix-macbook-gc above: keep the newest 3 system and
  # home-manager generations, collect unreferenced store paths, hard-link
  # duplicates, clear Homebrew's cache. Project dev shells stay while their
  # project folder exists. Fixed path, so the plist never changes.
  launchd.daemons.nix-gc = {
    command = "/usr/bin/timeout -v -k 5m 3h /run/current-system/sw/bin/nix-macbook-gc";
    serviceConfig = {
      # timeout's own message; the cleanup itself logs to cleanup-DATE.log.
      StandardErrorPath = "/var/log/nix-macbook/launchd-errors.log";
      StartCalendarInterval = [
        {
          Weekday = 0;
          Hour = 3;
          Minute = 0;
        }
      ];
    };
  };

  # Display, keyboard backlight, Night Shift and charge limit, at every login and
  # whenever a switch changes this agent (its values, or the program's store path). Display: no automatic brightness.
  # Keyboard: adjusts in low light, brightness 1/16 (the lowest step of the
  # brightness keys above off), off after 5 s without input. Night Shift: sunset to sunrise (needs Location Services for
  # System Services > Setting time zone), colour temperature 50%. Charge limit
  # 85% (macOS 26.4+). Finder sidebar: ~/Projects in Favorites (added back if
  # removed). Display: "Default" resolution. Continuity Camera: off. Output: /tmp/mac-settings.log.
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

  launchd.user.agents.mac-settings = {
    command = "${macSettings}/bin/mac-settings --display-auto 0 --keyboard-auto 1 --keyboard-brightness 0.0625 --keyboard-idle-dim 5 --night-shift sunset --night-shift-strength 0.5 --charge-limit 85 --finder-favorite ${home}/Projects --display-resolution default --continuity-camera 0";
    serviceConfig = {
      RunAtLoad = true;
      StandardOutPath = "/tmp/mac-settings.log";
      StandardErrorPath = "/tmp/mac-settings.log";
    };
  };

  home-manager = {
    useGlobalPkgs = true;
    useUserPackages = true;
    backupFileExtension = "backup";
    overwriteBackup = true; # a stale .backup must not abort every switch
    users.${user} = import ./home.nix;
  };
}
