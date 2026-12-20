# Website blocking for the whole Mac: every app's DNS lookups go through
# dnscrypt-proxy on 127.0.0.1, which answers "blocked" for the domains in the
# lists and sends the rest, encrypted, to public resolvers that keep no logs.
#
#   blocklists.txt       lists downloaded daily (HaGeZi)
#   blocked-domains.txt  your own additions (YouTube, Discord, Twitch, Kick)
#   allowed-domains.txt  never blocked (Mullvad)
#
# Made hard to switch off on a whim (README.md, "Website blocking"):
# - dns-guardian, every minute and whenever network settings change, sets
#   every network service's DNS back to 127.0.0.1, reloads stopped or removed
#   jobs, and re-enables the firewall rule below.
# - The firewall (pf) drops plain DNS, DNS over TLS and DNSCrypt sent anywhere
#   but this Mac, except by dnscrypt-proxy itself (and root), so apps can't
#   ask another DNS server directly.
# Changing it is a normal config change: edit these files, commit, `update`.
{
  config,
  lib,
  pkgs,
  user,
  ...
}:
let
  etc = "/etc/dns-blocker";
  state = "/var/lib/dns-blocker";
  # One file per day, like the other jobs' logs (deleted after 90 days).
  log = "/var/log/nix-macbook/dns-blocker-$(date +%F).log";
  resolverLog = "/var/log/nix-macbook/dnscrypt-proxy.log";
  dnscrypt = pkgs.dnscrypt-proxy;
  # nix-darwin's ids for _dnscrypt-proxy (modules/misc/ids.nix).
  uid = config.ids.uids._dnscrypt-proxy;
  gid = config.ids.gids._dnscrypt-proxy;

  # The blocker's jobs, which the guardian keeps running.
  daemons = [
    "dnscrypt-proxy"
    "dns-guardian"
    "dns-blocker-lists"
  ];

  settings = {
    listen_addresses = [
      "127.0.0.1:53"
      "[::1]:53"
    ];
    # Starts as root to listen on port 53, then switches to this user.
    user_name = "_dnscrypt-proxy";
    # Resolvers from the public list that use DNSSEC, keep no logs and don't
    # filter (blocking is done here). IPv6 resolvers off: not every network
    # has IPv6.
    ipv4_servers = true;
    ipv6_servers = false;
    dnscrypt_servers = true;
    doh_servers = true;
    require_dnssec = true;
    require_nolog = true;
    require_nofilter = true;
    # Used only to fetch the resolver list before any resolver works.
    bootstrap_resolvers = [
      "9.9.9.11:53"
      "1.1.1.1:53"
    ];
    ignore_system_dns = true;
    block_unqualified = true;
    block_undelegated = true;
    cache = true;
    blocked_names.blocked_names_file = "${state}/blocked.txt";
    allowed_names.allowed_names_file = "${etc}/allowed-domains.txt";
    # Answered without asking a resolver, so macOS can still detect a hotel or
    # café login page (a captive portal) before the internet works.
    captive_portals.map_file = "${etc}/captive-portals.txt";
    sources.public-resolvers = {
      urls = [
        "https://raw.githubusercontent.com/DNSCrypt/dnscrypt-resolvers/master/v3/public-resolvers.md"
        "https://download.dnscrypt.info/resolvers-list/v3/public-resolvers.md"
      ];
      cache_file = "/var/lib/dnscrypt-proxy/public-resolvers.md";
      minisign_key = "RWQf6LRCGA9i53mlYecO4IzT51TGPpvWucNSCh1CBM0QTaLn73Y7GFO3";
      refresh_delay = 73;
    };
  };

  # Plain DNS (53), DNS over TLS/QUIC (853) and DNSCrypt's other port (8853)
  # may only go to this Mac, for every user but root (0) and _dnscrypt-proxy
  # (${toString uid}). "0 >< ${toString uid}" is 1 to ${toString (uid - 1)}.
  pfRules = ''
    table <dns_local> const { 127.0.0.0/8, ::1 }
    block drop out quick proto { tcp, udp } from any to ! <dns_local> port { 53, 853, 8853 } user 0 >< ${toString uid}
    block drop out quick proto { tcp, udp } from any to ! <dns_local> port { 53, 853, 8853 } user > ${toString uid}
  '';

  # A request that only works with a working internet connection, without
  # DNS: Apple's captive portal check, by IP address.
  onlineCheck = ''
    online() {
      /usr/bin/curl -s -m 4 --resolve captive.apple.com:80:17.253.109.201 \
        http://captive.apple.com/hotspot-detect.html 2>/dev/null | grep -q Success
    }
  '';

  common = ''
    export PATH=/usr/bin:/bin:/usr/sbin:/sbin
    mkdir -p /var/log/nix-macbook
    log() { echo "$(date '+%F %T') $*" >> ${log}; }
    services() { networksetup -listallnetworkservices | tail -n +2 | sed 's/^\*//'; }
    flush_dns() { dscacheutil -flushcache; killall -HUP mDNSResponder 2>/dev/null || true; }
    # dnscrypt-proxy's own log (mostly server checks at start): emptied past
    # 1 MB, at its start and by the daily list job.
    trim_log() {
      [ "$(stat -f %z ${resolverLog} 2>/dev/null || echo 0)" -lt 1000000 ] || : > ${resolverLog}
    }
  '';

  # Downloads the lists (unless --combine), then joins them with your own list
  # into the one file dnscrypt-proxy reads, and has it reload. A failed
  # download keeps the last copy.
  lists = pkgs.writeShellScriptBin "dns-blocker-lists" ''
    ${common}
    set -u
    mkdir -p ${state}/lists
    urls() { sed 's/#.*//; s/[[:space:]]//g' ${etc}/blocklists.txt | grep .; }
    file() { echo "${state}/lists/$(echo "$1" | shasum | cut -c1-12)-$(basename "$1")"; }
    if [ "''${1:-}" != --combine ]; then
      for url in $(urls); do
        tmp=$(mktemp)
        if curl -sfL --retry 3 --retry-delay 20 -m 180 -o "$tmp" "$url" \
          && [ "$(grep -cv '^#' "$tmp")" -gt 10 ]; then
          mv -f "$tmp" "$(file "$url")"
        else
          rm -f "$tmp"
          log "lists: download failed, kept the last copy: $url"
        fi
      done
    fi
    trim_log
    out=$(mktemp ${state}/blocked.XXXXXX)
    {
      for url in $(urls); do
        f=$(file "$url")
        if [ -f "$f" ]; then cat "$f"; else log "lists: not downloaded yet: $url"; fi
      done
      cat ${etc}/blocked-domains.txt
    } | sed 's/#.*//; s/[[:space:]]//g' | grep . | LC_ALL=C sort -u > "$out"
    chmod 644 "$out"
    mv -f "$out" ${state}/blocked.txt
    # Reload the lists without a restart (no gap in DNS).
    launchctl kill SIGHUP system/org.nixos.dnscrypt-proxy 2>/dev/null || true
  '';

  guardian = pkgs.writeShellScriptBin "dns-guardian" ''
    ${common}
    ${onlineCheck}
    # Jobs: reloaded if stopped, disabled, or their file edited or removed.
    # Not itself: stopping its own job here would end this run before it could
    # start it again. Every update starts it (activation below).
    # Each job is compared with this generation's own job file, not
    # /run/current-system: an update runs the new guardian before it points
    # /run/current-system at the new generation.
    for entry in ${
      lib.concatMapStringsSep " " (
        job: "${job}=${config.environment.launchDaemons."org.nixos.${job}.plist".source}"
      ) (lib.remove "dns-guardian" daemons)
    }; do
      job=''${entry%%=*}
      ref=''${entry#*=}
      plist=/Library/LaunchDaemons/org.nixos.$job.plist
      launchctl enable system/org.nixos.$job
      if ! cmp -s "$ref" "$plist"; then
        launchctl bootout system/org.nixos.$job 2>/dev/null
        install -m 644 -o root -g wheel "$ref" "$plist"
        log "guardian: $job's job file was changed or removed; restored"
      fi
      if ! launchctl print system/org.nixos.$job >/dev/null 2>&1; then
        launchctl bootstrap system "$plist" && log "guardian: $job was stopped; started"
      fi
    done

    # Captive portal mode (dns-portal): DNS from the network for up to 5
    # minutes, ended early as soon as the internet works.
    portal=/var/run/dns-blocker.portal-until
    if [ -f $portal ]; then
      if [ "$(cat $portal)" -gt "$(date +%s)" ] && ! online; then exit 0; fi
      rm -f $portal
      log "guardian: captive portal mode over"
    fi

    # Every network service, including ones added later (USB Ethernet, iPhone).
    fixed=0
    while IFS= read -r svc; do
      cur=$(networksetup -getdnsservers "$svc" | tr '\n' ' ')
      if [ "$cur" != "127.0.0.1 ::1 " ]; then
        networksetup -setdnsservers "$svc" 127.0.0.1 ::1
        log "guardian: DNS for $svc was \"$cur\"; set back to 127.0.0.1"
        fixed=1
      fi
    done < <(services)
    [ $fixed = 1 ] && flush_dns

    # Firewall rule (pf). Apple's /etc/pf.conf loads anchors under com.apple/*.
    if ! pfctl -s info 2>/dev/null | grep -q 'Status: Enabled'; then
      pfctl -E >/dev/null 2>&1 && log "guardian: pf was off; enabled"
    fi
    if ! pfctl -a com.apple/250.dns-blocker -s rules 2>/dev/null | grep -q 'port'; then
      pfctl -a com.apple/250.dns-blocker -f ${etc}/pf.conf 2>/dev/null \
        && log "guardian: DNS firewall rule was missing; loaded"
    fi

    # Mullvad VPN, if installed: its DNS is this blocker.
    m="/Applications/Mullvad VPN.app/Contents/Resources/mullvad"
    if [ -x "$m" ] && ! "$m" dns get 2>/dev/null | grep -q '127\.0\.0\.1'; then
      "$m" dns set custom 127.0.0.1 >/dev/null 2>&1 && log "guardian: Mullvad's DNS set to 127.0.0.1"
    fi
    exit 0
  '';

  # For a hotel or café Wi-Fi whose login page needs the network's own DNS.
  # Refused while the internet works; lasts 5 minutes at most.
  portal = pkgs.writeShellScriptBin "dns-portal" ''
    ${common}
    ${onlineCheck}
    if [ "$(id -u)" != 0 ]; then echo "Run it with sudo: sudo dns-portal"; exit 1; fi
    if online; then
      echo "The internet works, so there's no login page to reach. Nothing changed."
      exit 1
    fi
    echo $(( $(date +%s) + 300 )) > /var/run/dns-blocker.portal-until
    pfctl -a com.apple/250.dns-blocker -F rules 2>/dev/null
    while IFS= read -r svc; do networksetup -setdnsservers "$svc" Empty; done < <(services)
    flush_dns
    log "portal: captive portal mode on (5 minutes at most)"
    echo "DNS now comes from this network, so its login page can load."
    echo "Blocking comes back as soon as you're online, or after 5 minutes."
  '';

  captivePortals = ''
    captive.apple.com  17.253.109.201, 17.253.113.202
    ipv4only.arpa      192.0.0.170, 192.0.0.171
  '';
in
{
  users.users._dnscrypt-proxy = {
    inherit uid gid;
    home = "/var/lib/dnscrypt-proxy";
    createHome = true;
    shell = "/usr/bin/false";
    description = "dnscrypt-proxy (website blocking)";
  };
  users.groups._dnscrypt-proxy = {
    inherit gid;
    description = "dnscrypt-proxy";
  };
  users.knownUsers = [ "_dnscrypt-proxy" ];
  users.knownGroups = [ "_dnscrypt-proxy" ];

  environment.systemPackages = [
    guardian
    lists
    portal
  ];

  # Fixed paths, so editing a list never changes a job's definition.
  environment.etc = {
    "dns-blocker/blocklists.txt".source = ./blocklists.txt;
    "dns-blocker/blocked-domains.txt".source = ./blocked-domains.txt;
    "dns-blocker/allowed-domains.txt".source = ./allowed-domains.txt;
    "dns-blocker/dnscrypt-proxy.toml".source =
      (pkgs.formats.toml { }).generate "dnscrypt-proxy.toml"
        settings;
    "dns-blocker/pf.conf".text = pfRules;
    "dns-blocker/captive-portals.txt".text = captivePortals;
  };

  launchd.daemons.dnscrypt-proxy = {
    script = ''
      ${common}
      # Before the first download, start with your own list.
      [ -s ${state}/blocked.txt ] || ${lists}/bin/dns-blocker-lists --combine
      trim_log
      exec ${dnscrypt}/bin/dnscrypt-proxy -config ${etc}/dnscrypt-proxy.toml
    '';
    serviceConfig = {
      RunAtLoad = true;
      KeepAlive = true;
      StandardOutPath = resolverLog;
      StandardErrorPath = resolverLog;
    };
  };

  # Daily at 12:00 (on wake if asleep) and at every boot.
  launchd.daemons.dns-blocker-lists = {
    command = "${lists}/bin/dns-blocker-lists";
    serviceConfig = {
      RunAtLoad = true;
      StartCalendarInterval = [
        {
          Hour = 12;
          Minute = 0;
        }
      ];
    };
  };

  launchd.daemons.dns-guardian = {
    command = "${guardian}/bin/dns-guardian";
    serviceConfig = {
      RunAtLoad = true;
      StartInterval = 60;
      # Network settings saved (System Settings, networksetup): check at once.
      WatchPaths = [ "/Library/Preferences/SystemConfiguration/preferences.plist" ];
    };
  };

  # Zen asks the blocker too: its own DNS over HTTPS off, and locked.
  home-manager.users.${user}.programs.zen-browser.policies.DNSOverHTTPS = {
    Enabled = false;
    Locked = true;
  };

  system.activationScripts.postActivation.text = ''
    echo "setting up website blocking..."
    mkdir -p ${state} /var/lib/dnscrypt-proxy
    chown _dnscrypt-proxy:_dnscrypt-proxy /var/lib/dnscrypt-proxy
    # Your own lists apply now; the downloaded ones are kept.
    ${lists}/bin/dns-blocker-lists --combine
    # Settings or allowlist changed: restart (lists alone reload above).
    sum=$(cat ${etc}/dnscrypt-proxy.toml ${etc}/allowed-domains.txt | shasum)
    if [ "$sum" != "$(cat ${state}/settings.sum 2>/dev/null)" ]; then
      launchctl kickstart -k system/org.nixos.dnscrypt-proxy 2>/dev/null || true
      echo "$sum" > ${state}/settings.sum
    fi
    pfctl -a com.apple/250.dns-blocker -f ${etc}/pf.conf 2>&1 | grep -v '^No ALTQ\|ALTQ related\|^$' || true
    # The guardian runs again even if it was stopped (it doesn't restart
    # itself), then checks everything now.
    launchctl enable system/org.nixos.dns-guardian
    launchctl bootstrap system /Library/LaunchDaemons/org.nixos.dns-guardian.plist 2>/dev/null || true
    launchctl kickstart system/org.nixos.dns-guardian 2>/dev/null || true
  '';
}
