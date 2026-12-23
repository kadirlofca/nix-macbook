# Website blocking for the whole Mac: every app's DNS lookups go through
# dnscrypt-proxy on 127.0.0.1, which answers "blocked" for the domains in the
# lists and sends the rest, encrypted, to public resolvers that keep no logs.
#
#   blocklists.txt       lists downloaded daily (HaGeZi)
#   blocked-domains.txt  your own additions (YouTube, Discord, Twitch, Kick)
#   allowed-domains.txt  never blocked (Mullvad)
#
# There is no on/off switch: the config is the only control. Every `update`
# applies it: the Mac's DNS (networking.dns), Mullvad's DNS, the lists, and
# the resolver itself. Anything changed by hand lasts until the next update.
{
  lib,
  pkgs,
  user,
  ...
}:
let
  state = "/var/lib/dns-blocker";
  # One file per day, like the other logs (deleted after 90 days at update).
  log = "/var/log/nix-macbook/dns-blocker-$(date +%F).log";

  common = ''
    export PATH=/usr/bin:/bin:/usr/sbin:/sbin
    mkdir -p /var/log/nix-macbook
    log() { echo "$(date '+%F %T') $*" >> ${log}; }
    flush_dns() { dscacheutil -flushcache; killall -HUP mDNSResponder 2>/dev/null || true; }
  '';

  # Downloads the lists (unless --combine), then joins them with your own list
  # into the one file dnscrypt-proxy reads, and has it reload. A failed
  # download keeps the last copy.
  lists = pkgs.writeShellScriptBin "dns-blocker-lists" ''
    ${common}
    set -u
    mkdir -p ${state}/lists
    urls() { sed 's/#.*//; s/[[:space:]]//g' ${./blocklists.txt} | grep .; }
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
    out=$(mktemp ${state}/blocked.XXXXXX)
    {
      for url in $(urls); do
        f=$(file "$url")
        if [ -f "$f" ]; then cat "$f"; else log "lists: not downloaded yet: $url"; fi
      done
      cat ${./blocked-domains.txt}
    } | sed 's/#.*//; s/[[:space:]]//g' | grep . | LC_ALL=C sort -u > "$out"
    chmod 644 "$out"
    mv -f "$out" ${state}/blocked.txt
    # dnscrypt-proxy notices the new file itself (enable_hot_reload) and reloads
    # it without a restart, so DNS has no gap. No signal: SIGHUP would make it
    # quit, and DNS fails until it has restarted (up to about 2 minutes).
  '';

  # For a hotel or café Wi-Fi whose login page needs the network's own DNS:
  # DNS from the network until the internet works (5 minutes at most), then
  # back to the blocker. Refused while the internet works.
  portal = pkgs.writeShellScriptBin "dns-portal" ''
    ${common}
    if [ "$(id -u)" != 0 ]; then echo "Run it with sudo: sudo dns-portal"; exit 1; fi
    # Apple's captive portal check, by IP address: works only once you're online.
    online() {
      curl -s -m 4 --resolve captive.apple.com:80:17.253.109.201 \
        http://captive.apple.com/hotspot-detect.html 2>/dev/null | grep -q Success
    }
    if online; then
      echo "The internet works, so there's no login page to reach. Nothing changed."
      exit 1
    fi
    services() { networksetup -listallnetworkservices | tail -n +2 | sed 's/^\*//'; }
    restore() {
      while IFS= read -r svc; do networksetup -setdnsservers "$svc" 127.0.0.1 ::1; done < <(services)
      flush_dns
      log "portal: over; DNS back to the blocker"
      echo "Blocking is back on."
    }
    trap restore EXIT
    while IFS= read -r svc; do networksetup -setdnsservers "$svc" Empty; done < <(services)
    flush_dns
    log "portal: on"
    echo "DNS now comes from this network, so its login page can load."
    echo "Keep this window open. Blocking comes back as soon as you're online, after 5 minutes, or with Ctrl-C."
    for _ in $(seq 60); do
      sleep 5
      online && break
    done
  '';
in
{
  # The resolver: nix-darwin's module. It runs as root here, because only root
  # may listen on 127.0.0.1:53 on macOS; dnscrypt-proxy then switches itself to
  # the module's _dnscrypt-proxy user (user_name). Its log:
  # /var/lib/dnscrypt-proxy/dnscrypt-proxy.log. Any settings change, including
  # the allowlist (read from the store), restarts it at the next update.
  services.dnscrypt-proxy = {
    enable = true;
    settings = {
      listen_addresses = [
        "127.0.0.1:53"
        "[::1]:53"
      ];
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
      # Reloads the block and allow lists when their files change, without a
      # restart (dns-blocker-lists replaces blocked.txt at every update and
      # daily).
      enable_hot_reload = true;
      blocked_names.blocked_names_file = "${state}/blocked.txt";
      allowed_names.allowed_names_file = "${./allowed-domains.txt}";
      # Answered without asking a resolver, so macOS can still detect a hotel or
      # café login page (a captive portal) before the internet works.
      captive_portals.map_file = "${pkgs.writeText "captive-portals.txt" ''
        captive.apple.com  17.253.109.201, 17.253.113.202
        ipv4only.arpa      192.0.0.170, 192.0.0.171
      ''}";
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
  };
  launchd.daemons.dnscrypt-proxy.serviceConfig = {
    UserName = lib.mkForce null;
    GroupName = lib.mkForce null;
  };

  # The Mac's DNS is the blocker, set at every update. A network service not
  # listed here (USB Ethernet, iPhone) uses its network's DNS until added.
  networking.knownNetworkServices = [
    "Wi-Fi"
    "Thunderbolt Bridge"
  ];
  networking.dns = [
    "127.0.0.1"
    "::1"
  ];

  environment.systemPackages = [
    lists
    portal
  ];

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

  # Zen asks the blocker too: its own DNS over HTTPS off, and locked.
  home-manager.users.${user}.programs.zen-browser.policies.DNSOverHTTPS = {
    Enabled = false;
    Locked = true;
  };

  system.activationScripts.postActivation.text = ''
    echo "setting up website blocking..."
    mkdir -p ${state}
    # Your own list applies now (the downloaded ones are kept), reloaded
    # without a restart. On a fresh Mac the resolver started before this file
    # existed, so it is restarted once.
    fresh=0; [ -s ${state}/blocked.txt ] || fresh=1
    ${lists}/bin/dns-blocker-lists --combine
    if [ $fresh = 1 ]; then
      launchctl kickstart -k system/org.nixos.dnscrypt-proxy 2>/dev/null || true
    fi
    # The blocker's jobs back on, if stopped or disabled since the last update
    # (nix-darwin restores a job file that was edited or removed, but doesn't
    # reload one that was only stopped).
    for job in dnscrypt-proxy dns-blocker-lists; do
      launchctl enable system/org.nixos.$job
      launchctl print system/org.nixos.$job >/dev/null 2>&1 \
        || launchctl bootstrap system /Library/LaunchDaemons/org.nixos.$job.plist \
        || echo "warning: starting $job failed" >&2
    done
    # Mullvad VPN, if installed: its DNS is the blocker too.
    m="/Applications/Mullvad VPN.app/Contents/Resources/mullvad"
    if [ -x "$m" ] && ! "$m" dns get 2>/dev/null | grep -q '127\.0\.0\.1'; then
      "$m" dns set custom 127.0.0.1 >/dev/null 2>&1 || echo "warning: setting Mullvad's DNS failed" >&2
    fi
    dscacheutil -flushcache; killall -HUP mDNSResponder 2>/dev/null || true
  '';
}
