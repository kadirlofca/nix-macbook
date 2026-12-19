{ lib, pkgs, user, host, repoUrl, ... }:
let
  # user and host come from flake.nix (specialArgs).
  home = "/Users/${user}";
  repo = "${home}/Projects/nix-macbook";

  # The report: one Markdown file of what the updater and the cleanup did, newest
  # first, the last 60 entries (read it with glow). Reads one entry on stdin and
  # puts it on top. In /var/log/nix-macbook/ with the raw logs of both jobs.
  nixMacbookReport = pkgs.writeShellScriptBin "nix-macbook-report" ''
    export PATH=/usr/bin:/bin:/usr/sbin
    mkdir -p /var/log/nix-macbook
    log=/var/log/nix-macbook/report.md
    new=$(mktemp)
    {
      printf '# nix-macbook report\n\nUpdates and cleanups on this Mac, newest first (the last 60).\n\n'
      cat
      echo
      [ -f "$log" ] && awk '/^## /{n++} n>=1 && n<=59' "$log"
    } > "$new"
    mv "$new" "$log" && chmod 644 "$log"
  '';

  # Garbage collection, shared by the weekly job and the updater. Keeps the newest
  # 3 generations of the system and of home-manager, and deletes the rest.
  # --generations-only stops there (cheap, run after every update); without it the
  # unreferenced store paths are collected too, duplicates hard-linked and
  # Homebrew's cache cleared. Takes no lock itself: callers already hold one.
  nixMacbookGc = pkgs.writeShellScriptBin "nix-macbook-gc" ''
    export PATH=/nix/var/nix/profiles/default/bin:/usr/bin:/bin:/usr/sbin:/sbin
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
    [ "$1" = "--generations-only" ] && exit 0
    free_gb() { df -k /System/Volumes/Data | awk 'NR==2 { printf "%.1f", $4 / 1048576 }'; }
    free_before=$(free_gb)
    out=$(mktemp)
    nix-collect-garbage 2>&1 | tee "$out"
    gc=$(grep -E 'store paths deleted' "$out" | tail -1)
    nix store optimise 2>&1 | tee "$out"
    linked=$(grep -E 'freed by hard-linking' "$out" | tail -1)
    /usr/bin/sudo -u ${user} -H /opt/homebrew/bin/brew cleanup --prune=all
    # Nix's download cache (flake inputs) is never pruned by Nix itself.
    rm -rf /var/root/.cache/nix ${home}/.cache/nix
    rm -f "$out"
    {
      echo "## $(date '+%Y-%m-%d %H:%M') · Cleanup: done"
      echo
      echo "- Old store paths: ''${gc:-none deleted}"
      echo "- Duplicates: ''${linked:-nothing to hard-link}"
      echo "- Free space: $free_before GB → $(free_gb) GB"
    } | ${nixMacbookReport}/bin/nix-macbook-report
  '';

  # Settings with no preferences file: keyboard backlight, Night Shift, charge
  # limit. See tools/mac-settings.m and the agent near the end.
  macSettings = pkgs.runCommandCC "mac-settings" { } ''
    mkdir -p $out/bin
    $CC -Wall -fobjc-arc -framework Foundation -framework CoreGraphics -framework CoreServices -framework AVFoundation \
      -o $out/bin/mac-settings ${./tools/mac-settings.m}
  '';

  # The unattended updater. It lives in the system profile and the launchd job
  # points at its fixed path, so the job's plist never changes: a switch can no
  # longer reload (and kill) the job that is running it. UNTESTED.
  nixMacbookUpdate = pkgs.writeShellScriptBin "nix-macbook-update" ''
    export PATH=/nix/var/nix/profiles/default/bin:/run/current-system/sw/bin:/usr/bin:/bin:/usr/sbin:/sbin
    export HOME=/var/root # sudo keeps the user's HOME; Nix warns about it
    user=${user}
    repo=${repo}
    stamp=/var/db/auto-update.last-success
    # Read by new terminals (see home.nix); removed by the next successful run.
    failed=/var/db/nix-macbook-update.failed

    # One run at a time (the daily job, `update`, and the weekly cleanup share it).
    if [ "$NIX_MACBOOK_LOCKED" != 1 ]; then
      NIX_MACBOOK_LOCKED=1 /usr/bin/lockf -t 0 /var/run/nix-macbook.lock "$0" "$@"
      rc=$?
      [ "$rc" = 75 ] && echo "another nix-macbook run is already in progress"
      exit $rc
    fi

    # The report entry (see nix-macbook-report): this run's details collect in
    # $rep; report() puts them under a heading with the outcome.
    trigger="daily job"
    [ "$1" = "--now" ] && trigger=manual
    rep=$(mktemp)
    report() {
      { echo "## $(date '+%Y-%m-%d %H:%M') · Update ($trigger): $1"; echo; cat "$rep"; } \
        | ${nixMacbookReport}/bin/nix-macbook-report
      rm -f "$rep"
    }

    # Skip if a run succeeded in the last 20 h, unless asked with --now.
    if [ "$1" != "--now" ] && [ -f "$stamp" ] && [ $(( $(date +%s) - $(cat "$stamp") )) -lt 72000 ]; then
      echo "Already updated at $(date -r "$(cat "$stamp")" '+%Y-%m-%d %H:%M'), within the last 20 h." > "$rep"
      report "skipped"
      exit 0
    fi
    echo "=== $(date) ==="

    as_user() { /usr/bin/sudo -u $user -H env PATH="$PATH" "$@"; }

    # On failure: a report entry, a line every new terminal prints until the next
    # success, and, for unattended runs (no terminal), an alert that stays on
    # screen until dismissed. The alert outlives this job (AbandonProcessGroup
    # below). UNTESTED.
    fail() {
      echo "FAILED: $1"
      echo "**Error:** $1" >> "$rep"
      if [ -s "''${out:-}" ]; then
        { echo; echo "Last lines of the build:"; echo; echo '```text'; tail -n 30 "$out"; echo '```'; } >> "$rep"
      fi
      report "FAILED"
      printf '%s  %s\n' "$(date '+%Y-%m-%d %H:%M')" "$1" > "$failed"
      chmod 644 "$failed"
      if [ ! -t 1 ]; then
        /bin/launchctl asuser "$(id -u $user)" /usr/bin/sudo -u $user /usr/bin/osascript \
          -e "display alert \"nix-macbook update failed\" message \"$1 Report: /var/log/nix-macbook/report.md\" as critical" \
          >/dev/null 2>&1 &
      fi
      exit 1
    }

    # Wait for the network (up to 5 min); a quiet exit retries at the next trigger.
    n=0
    until /usr/bin/curl -sfI -m 5 https://github.com >/dev/null; do
      n=$((n + 1))
      if [ "$n" -ge 30 ]; then
        echo "no network, will retry at the next trigger"
        echo "GitHub was unreachable for 5 minutes; the next trigger retries." > "$rep"
        report "no network"
        exit 1
      fi
      sleep 10
    done

    # Refuse to switch with less than 20 GB free; a full disk mid-switch can leave
    # the system half-activated.
    free_gb() { df -k /System/Volumes/Data | awk 'NR==2 { print int($4 / 1048576) }'; }
    if [ "$(free_gb)" -lt 20 ]; then
      ${nixMacbookGc}/bin/nix-macbook-gc
      [ "$(free_gb)" -ge 20 ] || fail "Less than 20 GB free, update skipped."
    fi

    # The repo always lives at $repo; clone it there if it is missing.
    if [ ! -d "$repo/.git" ]; then
      [ -e "$repo" ] && fail "$repo exists but is not a git clone."
      as_user mkdir -p "$(dirname "$repo")"
      as_user git clone --quiet ${repoUrl} "$repo" || fail "Cloning the repo to $repo failed."
    fi
    cd "$repo" || fail "Repo not found at $repo."

    # Never build a half-edited or diverged repo.
    # GitHub sometimes answers 503 for a moment; retry before giving up.
    n=0
    until as_user git fetch --quiet; do
      n=$((n + 1))
      [ "$n" -ge 4 ] && fail "git fetch failed (GitHub unreachable or erroring)."
      echo "git fetch failed, retrying in 15 s ($n/3)"
      sleep 15
    done
    if [ -n "$(as_user git status --porcelain)" ]; then
      fail "Repo has uncommitted changes, update skipped."
    fi
    if as_user git rev-parse --verify --quiet '@{u}' >/dev/null; then
      if [ "$(as_user git rev-list --count 'HEAD..@{u}')" != 0 ]; then
        as_user git merge --ff-only '@{u}' || fail "Repo diverged from origin, update skipped."
      fi
    fi
    # Commits applied: those since the commit the running system was built from.
    applied=$(sed -n 's/.*"configurationRevision": *"\([0-9a-f]*\)".*/\1/p' /run/current-system/darwin-version.json)
    {
      echo "**Commits applied:**"
      echo
      if [ -n "$applied" ] && as_user git cat-file -e "$applied^{commit}" 2>/dev/null; then
        as_user git log --no-decorate --format='- `%h` %s' "$applied..HEAD" | grep . || echo "- none"
      else
        as_user git log --no-decorate --format='- `%h` %s' -1
      fi
      echo
    } >> "$rep"

    # No `nix flake update` here: GitHub updates the committed flake.lock daily and
    # only after the new versions build (.github/workflows/update.yml), so this
    # applies a set that is known to build. The pull above brought it in.
    brew_list() { as_user /opt/homebrew/bin/brew list --versions 2>/dev/null; }
    brew_before=$(mktemp); brew_list > "$brew_before"
    before=$(readlink /run/current-system)
    out=$(mktemp)
    darwin-rebuild switch --flake "$repo#${host}" 2>&1 | tee "$out"
    if [ "''${PIPESTATUS[0]}" = 0 ]; then
      date +%s > "$stamp"
      # What changed, for the terminal and the report (Nix packages: old → new
      # version, size change; Homebrew: - old, + new).
      changes=$(nix store diff-closures "$before" /run/current-system 2>&1)
      [ -n "$changes" ] && echo "$changes"
      {
        echo "**Nix packages:**"
        echo
        if [ -n "$changes" ]; then
          echo '```text'
          echo "$changes" | head -n 80
          [ "$(echo "$changes" | wc -l)" -gt 80 ] && echo "… and $(( $(echo "$changes" | wc -l) - 80 )) more"
          echo '```'
        else
          echo "- no changes"
        fi
        echo
        echo "**Homebrew:**"
        echo
        brew_changes=$(brew_list | diff -U0 "$brew_before" - | grep -E '^[+-][^+-]')
        if [ -n "$brew_changes" ]; then
          echo '```text'; echo "$brew_changes"; echo '```'
        else
          echo "- no changes"
        fi
      } >> "$rep"
      rm -f "$brew_before" "$out"
      # Keep only the newest 3 generations; the weekly job frees the space.
      ${nixMacbookGc}/bin/nix-macbook-gc --generations-only
      rm -f "$failed"
      report "ok"
      echo "update ok"
    else
      fail "Update failed to build or switch."
    fi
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

  environment.systemPackages = [ nixMacbookUpdate nixMacbookGc pkgs.omniwm ];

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
      # Upgrades declared formulae/casks that are outdated. Most of the casks below
      # update themselves, so this mostly applies to the rest.
      upgrade = true;
      # Removes undeclared formulae and casks but keeps their data and settings.
      # "zap" would also delete app data (e.g. Docker's images) with no prompt.
      cleanup = "uninstall";
      extraEnv.HOMEBREW_NO_ANALYTICS = "1"; # activation runs outside your shell
    };
    brews = [ ];
    casks = [
      "docker-desktop"
      "affinity"
      "blender"
      "whatsapp"
      "obsidian"
      "microsoft-teams"
      "fluidvoice" # offline speech-to-text dictation
      "yubico-authenticator"
      "claude-code"
      "ghostty" # the default terminal, see postActivation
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
    # they are set in postActivation below instead.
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
      # Desktop & Dock → Dim widgets on desktop: Always. 0 automatic, 1 always
      # (checked in System Settings on macOS 27.3).
      "com.apple.widgets".widgetAppearance = 1;
      # Wallpaper → Clock Appearance: the serif font (New York), weight 10% of
      # the maximum (the weight runs to 1000, like the system font's weight axis).
      "com.apple.loginwindow" = {
        ClockFontIdentifier = "newYork";
        ClockFontWeight = 100.0;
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
    CustomSystemPreferences = {
      "com.apple.SoftwareUpdate" = {
        AutomaticCheckEnabled = true;
        AutomaticDownload = true;
        CriticalUpdateInstall = true;
        ConfigDataInstall = true;
      };
      "com.apple.commerce".AutoUpdate = true;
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
  system.activationScripts.postActivation.text = lib.mkAfter ''
    # The background jobs' logs and report (see auto-update and nix-gc below).
    mkdir -p /var/log/nix-macbook

    /usr/bin/pmset -b sleep 1 displaysleep 2
    /usr/bin/pmset -c sleep 1 displaysleep 10

    # Menu bar items (see the menu bar comment above), in the ByHost file.
    # 2 = show when active, 8 = don't show; this Mac's values.
    # Takes effect at the next login (no ControlCenter restart, so the nightly
    # switch doesn't flicker the menu bar).
    as_primary_user() { launchctl asuser "$(id -u -- ${user})" sudo --user=${user} -- "$@"; }
    menubar_item() { as_primary_user defaults -currentHost write com.apple.controlcenter "$@"; }
    menubar_item BatteryShowPercentage -bool false
    # Menu Bar → Show suggestions in Control Gallery: off. ByHost, unlike most
    # Menu Bar settings (read from this Mac, 2026-12-19).
    menubar_item ShowSuggestions -bool false
    as_primary_user defaults delete com.apple.controlcenter ShowSuggestions 2>/dev/null || true
    menubar_item Sound -int 2
    for item in WiFi Bluetooth AirDrop FocusModes NowPlaying Spotlight VoiceControl; do
      menubar_item "$item" -int 8
      # This Mac has no "visible" key for hidden items; drop any a fresh Mac has.
      as_primary_user defaults delete com.apple.controlcenter "NSStatusItem VisibleCC $item" 2>/dev/null || true
    done
    as_primary_user defaults delete com.apple.controlcenter "NSStatusItem VisibleCC Sound" 2>/dev/null || true
    as_primary_user defaults delete com.apple.controlcenter "NSStatusItem VisibleCC Siri" 2>/dev/null || true

    # Spotlight's menu bar icon is Spotlight's own setting on macOS 26.
    as_primary_user defaults -currentHost write com.apple.Spotlight MenuItemHidden -bool true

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
    finder_grid || echo "warning: setting Finder's snap to grid failed"

    # Analytics & Improvements: don't share Mac analytics with Apple or with app
    # developers. Mac-wide, so root writes it. Homebrew's own analytics switch
    # is per install; turn it off too (HOMEBREW_NO_ANALYTICS covers shells).
    defaults write "/Library/Application Support/CrashReporter/DiagnosticMessagesHistory.plist" AutoSubmit -bool false
    defaults write "/Library/Application Support/CrashReporter/DiagnosticMessagesHistory.plist" ThirdPartyDataSubmit -bool false
    as_primary_user /opt/homebrew/bin/brew analytics off || true

    # Lock screen picture: black, like the desktop. desktoppr (home.nix) doesn't
    # update the copy the lock screen reads, so it fell back to Apple's default.
    # Tested on macOS 26 (2026-12-18).
    lock_uuid=$(dscl . -read /Users/${user} GeneratedUID | awk '{ print $2 }')
    lock_dir="/Library/Caches/Desktop Pictures/$lock_uuid"
    lock_src="/System/Library/Desktop Pictures/Solid Colors/Black.png"
    if [ -n "$lock_uuid" ] && ! cmp -s "$lock_src" "$lock_dir/lockscreen.png"; then
      mkdir -p "$lock_dir"
      chown ${user}:_securityagent "$lock_dir"
      chmod 750 "$lock_dir"
      cp "$lock_src" "$lock_dir/lockscreen.png"
      chown ${user}:_securityagent "$lock_dir/lockscreen.png"
      chmod 644 "$lock_dir/lockscreen.png"
    fi

    # Lock Screen: require password 1 minute after the screen saver starts or the
    # display turns off. macOS 13+ ignores the old com.apple.screensaver keys;
    # only sysadminctl changes it, and it needs the user's password. So: set it
    # only when it differs, and only from `update` in a terminal (it asks for the
    # password); the unattended 19:00 run just logs it. UNTESTED (the setter).
    if ! as_primary_user sysadminctl -screenLock status 2>&1 | grep -q "delay is 60 seconds"; then
      if [ -t 0 ]; then
        echo "Lock Screen: setting password delay to 1 minute; enter your login password:"
        as_primary_user sysadminctl -screenLock 60 -password - \
          || echo "warning: setting the Lock Screen password delay failed"
      else
        echo "note: Lock Screen password delay isn't 1 minute; run update in a terminal to set it"
      fi
    fi

    # Battery: don't dim the display on battery; optimize video streaming on
    # battery (System Settings > Battery > Options). The second is a system-wide
    # preference; the notification tells running apps it changed.
    /usr/bin/pmset -b lessbright 0
    defaults write /Library/Preferences/.GlobalPreferences \
      com.apple.coremedia.optimizeVideoStreamingOnBattery -bool true
    /usr/bin/notifyutil -p com.apple.coremedia.optimizeVideoStreamingOnBattery

    # Ghostty opens what Terminal opens by default: .command and .tool scripts
    # and executables. Not folders or .sh files (Ghostty can claim those too, but
    # then a double-click opens a terminal instead of Finder or an editor).
    # Homebrew has installed Ghostty by now; register it so Launch Services
    # knows it before the first launch.
    if [ -d /Applications/Ghostty.app ]; then
      as_primary_user /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f /Applications/Ghostty.app
      for type in .command .tool public.unix-executable; do
        as_primary_user ${pkgs.duti}/bin/duti -s com.mitchellh.ghostty "$type" all || true
      done
    fi

    # Zen as the default browser, once. macOS asks you to confirm the http/https
    # change (it always does, by design), so this runs only on the first switch
    # that finds Zen, leaves a marker, and never overrides a later choice of yours.
    marker=/var/db/nix-macbook.default-browser-set
    zen=
    for app in "${home}/Applications/Home Manager Apps"/Zen*.app; do
      if [ -d "$app" ]; then zen=$app; break; fi
    done
    if [ ! -e "$marker" ] && [ -n "$zen" ]; then
      as_primary_user /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$zen"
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

  # Self-updating: daily at 19:00. If the Mac was asleep, launchd runs it on wake;
  # if it was off, the next day's run catches up. The work is in nix-macbook-update
  # above (network wait, repo checks, disk check, pull, switch, failure
  # alert plus a line in new terminals). The job's definition is fixed on
  # purpose. No RunAtLoad: a switch that reloaded it would start a second switch.
  launchd.daemons.auto-update = {
    command = "/run/current-system/sw/bin/nix-macbook-update";
    serviceConfig = {
      StartCalendarInterval = [{ Hour = 19; Minute = 0; }];
      AbandonProcessGroup = true; # let the failure alert stay after the job exits
      StandardOutPath = "/var/log/nix-macbook/update.log";
      StandardErrorPath = "/var/log/nix-macbook/update.log";
    };
  };

  # Weekly cleanup, Sunday 03:00 (on wake if asleep). nix-darwin's nix.gc needs
  # nix.enable, which is off for Determinate. Waits (up to 1 h) for a running update.
  # The work is in nix-macbook-gc above: keep the newest 3 system and
  # home-manager generations, collect unreferenced store paths, hard-link
  # duplicates, clear Homebrew's cache. Project dev shells stay while their
  # project folder exists. Fixed path, like the updater, so the plist never changes.
  launchd.daemons.nix-gc = {
    command = "/usr/bin/lockf -t 3600 /var/run/nix-macbook.lock /run/current-system/sw/bin/nix-macbook-gc";
    serviceConfig = {
      StartCalendarInterval = [{ Weekday = 0; Hour = 3; Minute = 0; }];
      StandardOutPath = "/var/log/nix-macbook/cleanup.log";
      StandardErrorPath = "/var/log/nix-macbook/cleanup.log";
    };
  };

  # FluidVoice is a login item on this Mac; there is no declarative login-item
  # option, so a user agent opens it at login. UNTESTED.
  launchd.user.agents.fluidvoice-login = {
    command = "/usr/bin/open -a FluidVoice";
    serviceConfig.RunAtLoad = true;
  };

  # Display, keyboard backlight, Night Shift and charge limit, at every login and
  # whenever a switch changes these values. Display: no automatic brightness.
  # Keyboard: adjust to low light, off after 5 s
  # without input. Night Shift: sunset to sunrise (needs Location Services for
  # System Services > Setting time zone), colour temperature 50%. Charge limit
  # 85% (macOS 26.4+). Finder sidebar: ~/Projects in Favorites (added back if
  # removed). Display: "Default" resolution. Continuity Camera: off. Output: /tmp/mac-settings.log.
  # OmniWM: tiling window manager (github.com/OmniNull/OmniWM, GPL-2.0), Niri-style
  # scrolling columns or Hyprland-style splits. nixpkgs ships the developer's
  # signed, notarized release, so its Accessibility and Input Monitoring grants
  # survive updates. Started here rather than by its own "Start at Login": that
  # would record the app's Nix store path, which changes with every update.
  # Quitting it from its menu keeps it quit until the next login; a crash
  # restarts it. Its settings stay in the app (Settings, or
  # ~/.config/omniwm/settings.luau), not in this repo.
  launchd.user.agents.omniwm = {
    command = "${pkgs.omniwm}/Applications/OmniWM.app/Contents/MacOS/OmniWM";
    serviceConfig = {
      RunAtLoad = true;
      KeepAlive.SuccessfulExit = false;
      ProcessType = "Interactive";
    };
  };

  launchd.user.agents.mac-settings = {
    command = "${macSettings}/bin/mac-settings --display-auto 0 --keyboard-auto 1 --keyboard-idle-dim 5 --night-shift sunset --night-shift-strength 0.5 --charge-limit 85 --finder-favorite ${home}/Projects --display-resolution default --continuity-camera 0";
    serviceConfig = {
      RunAtLoad = true;
      StandardOutPath = "/tmp/mac-settings.log";
      StandardErrorPath = "/tmp/mac-settings.log";
    };
  };

  # Rotate the two logs: path, mode, files kept, max size in KB, no time trigger,
  # bzip2.
  environment.etc."newsyslog.d/nix-macbook.conf".text = ''
    /var/log/nix-macbook/update.log 644 5 1000 * J
    /var/log/nix-macbook/cleanup.log 644 5 1000 * J
  '';

  home-manager = {
    useGlobalPkgs = true;
    useUserPackages = true;
    backupFileExtension = "backup";
    overwriteBackup = true; # a stale .backup must not abort every nightly switch
    users.${user} = import ./home.nix;
  };
}
