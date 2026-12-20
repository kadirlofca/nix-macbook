# The unattended updater (nix-macbook-update, daily and `update`) and the
# weekly cleanup. A file of its own because it enforces the website blocking
# cool-down (blocker/): changes to this file count as loosening the blocking.
{ pkgs, user, host, repoUrl, ... }:
let
  home = "/Users/${user}";
  repo = "${home}/Projects/nix-macbook";

  # The background jobs' logs: one file per job and day in /var/log/nix-macbook/,
  # e.g. update-2026-12-20.log; runs on the same day append to it. A manual
  # `update` also prints to the terminal. Files older than 90 days are deleted.
  logsTo = job: ''
    mkdir -p /var/log/nix-macbook
    find /var/log/nix-macbook -name '*.log' -mtime +90 -delete
    log=/var/log/nix-macbook/${job}-$(date +%F).log
    touch "$log" && chmod 644 "$log"
    exec > >(tee -a "$log") 2>&1
  '';

  # Garbage collection, shared by the weekly job and the updater. Keeps the newest
  # 3 generations of the system and of home-manager, and deletes the rest.
  # --generations-only stops there (cheap, run after every update); without it the
  # unreferenced store paths are collected too, duplicates hard-linked and
  # Homebrew's cache cleared. Takes no lock itself: callers already hold one.
  nixMacbookGc = pkgs.writeShellScriptBin "nix-macbook-gc" ''
    export PATH=/nix/var/nix/profiles/default/bin:/usr/bin:/bin:/usr/sbin:/sbin
    free_gb() { df -k /System/Volumes/Data | awk 'NR==2 { printf "%.1f", $4 / 1048576 }'; }
    if [ "$1" != "--generations-only" ]; then
      ${logsTo "cleanup"}
      echo "=== $(date '+%F %T') · cleanup · $(free_gb) GB free ==="
    fi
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
    nix-collect-garbage
    nix store optimise
    /usr/bin/sudo -u ${user} -H /opt/homebrew/bin/brew cleanup --prune=all
    # Nix's download cache (flake inputs) is never pruned by Nix itself.
    rm -rf /var/root/.cache/nix ${home}/.cache/nix
    echo "=== cleanup done · $(free_gb) GB free ==="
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
    # Also read by new terminals: a website-blocking change waiting out its
    # cool-down (see gate below).
    held=/var/db/nix-macbook-update.held

    # One run at a time (the daily job, `update`, and the weekly cleanup share it).
    if [ "$NIX_MACBOOK_LOCKED" != 1 ]; then
      NIX_MACBOOK_LOCKED=1 /usr/bin/lockf -t 0 /var/run/nix-macbook.lock "$0" "$@"
      rc=$?
      [ "$rc" = 75 ] && echo "another nix-macbook run is already in progress"
      exit $rc
    fi

    # The job runs hourly. Each time: start the blocker's guardian if it was
    # stopped (each of the two restarts the other). Then a full run only when
    # one is due: from 19:00 once the last success is 20 h old, any time once
    # it is 24 h old (the Mac slept through 19:00), or while a held change
    # waits out its cool-down. Runs that aren't due leave no log.
    if [ "$1" != "--now" ]; then
      launchctl enable system/org.nixos.dns-guardian
      launchctl print system/org.nixos.dns-guardian >/dev/null 2>&1 \
        || launchctl bootstrap system /Library/LaunchDaemons/org.nixos.dns-guardian.plist 2>/dev/null
      age=999999
      [ -f "$stamp" ] && age=$(( $(date +%s) - $(cat "$stamp") ))
      if [ ! -f "$held" ] && [ "$age" -lt 86400 ] && { [ "$age" -lt 72000 ] || [ "$(date +%H)" -lt 19 ]; }; then
        exit 0
      fi
    fi

    ${logsTo "update"}
    trigger="daily job"
    [ -f "$held" ] && trigger="held change check"
    [ "$1" = "--now" ] && trigger=manual
    echo "=== $(date '+%F %T') · $trigger ==="

    as_user() { /usr/bin/sudo -u $user -H env PATH="$PATH" "$@"; }

    # On failure: a line every new terminal prints until the next success, and,
    # for the daily job, an alert that stays on screen until dismissed. The alert
    # outlives this job (AbandonProcessGroup below). UNTESTED.
    fail() {
      echo "=== FAILED: $1 ==="
      printf '%s  %s\n' "$(date '+%Y-%m-%d %H:%M')" "$1" > "$failed"
      chmod 644 "$failed"
      if [ "$trigger" = "daily job" ]; then
        /bin/launchctl asuser "$(id -u $user)" /usr/bin/sudo -u $user /usr/bin/osascript \
          -e "display alert \"nix-macbook update failed\" message \"$1 Log: $log\" as critical" \
          >/dev/null 2>&1 &
      fi
      exit 1
    }

    # Wait for the network (up to 5 min); a quiet exit retries at the next trigger.
    n=0
    until /usr/bin/curl -sfI -m 5 https://github.com >/dev/null; do
      n=$((n + 1))
      if [ "$n" -ge 30 ]; then
        echo "=== no network for 5 minutes, will retry at the next trigger ==="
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
    echo "Commits applied:"
    applied=$(sed -n 's/.*"configurationRevision": *"\([0-9a-f]*\)".*/\1/p' /run/current-system/darwin-version.json)
    if [ -n "$applied" ] && as_user git cat-file -e "$applied^{commit}" 2>/dev/null; then
      as_user git log --no-decorate --format='  %h %s' "$applied..HEAD" | grep . || echo "  none"
    else
      as_user git log --no-decorate --format='  %h %s' -1
    fi

    # No `nix flake update` here: GitHub updates the committed flake.lock daily and
    # only after the new versions build (.github/workflows/update.yml), so this
    # applies a set that is known to build. The pull above brought it in.
    # The website blocking cool-down. Compares the running system's blocker
    # (/etc/dns-blocker, blocker/) with the new one's. Loosening: a list or
    # domain removed, a domain allowed, the cool-down shortened, the blocker's
    # code, settings or jobs changed (store paths aside, so package updates
    # don't count), or the blocker gone. Loosening applies only once the same
    # new state has been seen for the cool-down (the running system's value),
    # timed on this Mac from the first run that saw it. Anything else applies
    # now. A held change holds the whole update; other commits wait with it.
    gate() {
      local old=/run/current-system new=$1 hold=/var/db/dns-blocker/hold
      local o=/run/current-system/etc/dns-blocker n=$1/etc/dns-blocker
      [ -d "$o" ] || return 0 # no blocker running yet
      lines() { sed 's/#.*//; s/[[:space:]]//g' "$1" 2>/dev/null | grep . | LC_ALL=C sort -u; }
      gone() { comm -23 <(lines "$1") <(lines "$2") | tr '\n' ' '; } # in $1, not in $2
      norm() { sed -E 's#/nix/store/[a-z0-9]{32}-[^/<"]*#/nix/store/-#g' "$1" 2>/dev/null; }
      local reasons=() r job p
      if [ ! -d "$n" ]; then
        reasons+=("website blocking removed")
      else
        r=$(gone "$o/blocklists.txt" "$n/blocklists.txt"); [ -z "$r" ] || reasons+=("lists removed: $r")
        r=$(gone "$o/blocked-domains.txt" "$n/blocked-domains.txt"); [ -z "$r" ] || reasons+=("unblocked: $r")
        r=$(gone "$n/allowed-domains.txt" "$o/allowed-domains.txt"); [ -z "$r" ] || reasons+=("allowed: $r")
        [ "$(lines "$n/cooldown-hours")" -ge "$(lines "$o/cooldown-hours")" ] 2>/dev/null \
          || reasons+=("cool-down shortened")
        for p in code-hash dnscrypt-proxy.toml pf.conf captive-portals.txt daemons; do
          cmp -s "$o/$p" "$n/$p" || reasons+=("$p changed")
        done
        for job in $(cat "$o/daemons"); do
          p=Library/LaunchDaemons/org.nixos.$job.plist
          if [ ! -f "$new/$p" ] || [ "$(norm "$old/$p")" != "$(norm "$new/$p")" ]; then
            reasons+=("job $job changed")
          fi
        done
      fi
      if [ ''${#reasons[@]} = 0 ]; then
        rm -f "$hold" "$held"
        return 0
      fi
      local fp since now until hours
      fp=$({ cat "$n"/* 2>/dev/null; for job in $(cat "$o/daemons"); do norm "$new/Library/LaunchDaemons/org.nixos.$job.plist"; done; } | shasum | cut -c1-40)
      mkdir -p /var/db/dns-blocker
      [ -f "$hold" ] && read -r hfp since < "$hold"
      now=$(date +%s)
      if [ "$hfp" != "$fp" ]; then since=$now; echo "$fp $since" > "$hold"; fi
      hours=$(lines "$o/cooldown-hours")
      until=$(( since + hours * 3600 ))
      echo "Website blocking loosened: $(IFS=';'; echo "''${reasons[*]}")"
      if [ "$now" -ge "$until" ]; then
        echo "  first seen $(date -r "$since" '+%F %H:%M'), cool-down of $hours h over: applying"
        rm -f "$hold" "$held"
        return 0
      fi
      echo "  first seen $(date -r "$since" '+%F %H:%M'); held until $(date -r "$until" '+%F %H:%M') ($hours h cool-down)"
      printf '%s  %s\n' "$(date -r "$until" '+%a %H:%M')" "$(IFS=';'; echo "''${reasons[*]}")" > "$held"
      chmod 644 "$held"
      return 1
    }

    brew_list() { as_user /opt/homebrew/bin/brew list --versions 2>/dev/null; }
    brew_before=$(mktemp); brew_list > "$brew_before"
    before=$(readlink /run/current-system)
    # Build first, then let the running system's gate decide whether the new
    # one may replace it (website blocking cool-down).
    new=$(nix build --no-link --print-out-paths "$repo#darwinConfigurations.${host}.system") \
      || fail "Update failed to build."
    if ! gate "$new"; then
      rm -f "$brew_before"
      echo "=== held: nothing applied ==="
      exit 0
    fi
    # Switch to exactly the system the gate checked (what `darwin-rebuild
    # switch` does after its own build): make it the current generation, then
    # activate it. Saves a second evaluation.
    if nix-env -p /nix/var/nix/profiles/system --set "$new" && "$new/activate"; then
      date +%s > "$stamp"
      # What changed. Nix packages: old → new version, size change.
      # Homebrew: - old, + new.
      echo "Nix packages changed:"
      nix store diff-closures "$before" /run/current-system | sed 's/^/  /' | grep . || echo "  none"
      echo "Homebrew changed:"
      brew_list | diff -U0 "$brew_before" - | grep -E '^[+-][^+-]' | sed 's/^/  /' | grep . || echo "  none"
      rm -f "$brew_before"
      # Keep only the newest 3 generations; the weekly job frees the space.
      ${nixMacbookGc}/bin/nix-macbook-gc --generations-only
      rm -f "$failed"
      echo "=== update ok ==="
    else
      fail "Update failed to build or switch."
    fi
  '';
in
{
  environment.systemPackages = [ nixMacbookUpdate nixMacbookGc ];

  # Self-updating: daily from 19:00. The job wakes hourly; nix-macbook-update
  # above decides when a full run is due (19:00 daily, on wake after a missed
  # day, hourly while a blocking change is held) and does the work (network
  # wait, repo checks, disk check, pull, build, cool-down gate, switch,
  # failure alert plus a line in new terminals). The job's definition is fixed
  # on purpose. No RunAtLoad: a switch that reloaded it would start a second switch.
  launchd.daemons.auto-update = {
    command = "/run/current-system/sw/bin/nix-macbook-update";
    serviceConfig = {
      StartCalendarInterval = [{ Minute = 0; }]; # every hour
      AbandonProcessGroup = true; # let the failure alert stay after the job exits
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
    };
  };
}
