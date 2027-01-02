# OpenWrt router (Cudy TR3000)

OpenWrt cannot evaluate Nix on-device. Everything is evaluated and built on the
NixOS host with the official OpenWrt ImageBuilder, and the result is a normal
`sysupgrade` image.

The current example host is `cudy-tr3000` (`modules/hosts/cudy-tr3000.nix`):
Cudy TR3000 v1, target `mediatek/filogic`, profile `cudy_tr3000-v1`, aarch64.

## Files

| Path | Purpose |
| --- | --- |
| `lib/openwrt/options.nix` | Core typed option schema (`openwrt.*`) and shared option types |
| `lib/openwrt/modules/` | Feature modules (`xray`, `adguard`): options plus generated services/payloads/files |
| `lib/openwrt/build.nix` | Builds payloads, renders files, invokes ImageBuilder |
| `lib/openwrt/base.nix` | Default `system`/`network`/`dhcp`/`firewall` UCI |
| `lib/openwrt/uci.nix` | Deterministic UCI renderer |
| `lib/openwrt/procd.nix` | procd init-script renderer |
| `lib/openwrt/nft.nix` | TPROXY nftables rules |
| `modules/flake/hosts/openwrt.nix` | Flake outputs and the deploy app |
| `modules/hosts/cudy-tr3000.nix` | Host manifest |
| `modules/hosts/cudy-tr3000-xray.json` | Xray config (contains placeholders) |

## Build

The ImageBuilder only runs on `x86_64-linux`.

```sh
nix build .#openwrt.images.cudy-tr3000 -L
# result/openwrt-25.12.7-nix-openwrt-mediatek-filogic-cudy_tr3000-v1-squashfs-sysupgrade.bin
```

Only the file tree (without building the image) can be built quickly while
iterating:

```sh
nix build .#openwrt.imageFiles.cudy-tr3000
```

## Deploy

```sh
# sysupgrade the router with the built image (recommended)
nix run .#openwrt-deploy-cudy-tr3000 -- 192.168.1.1 --image

# copy the file tree to an already nix-openwrt-flashed router and reboot
nix run .#openwrt-deploy-cudy-tr3000 -- 192.168.1.1
```

`--image` is a clean install (`sysupgrade -n`), so router-side state is lost.
The push mode only updates an existing nix-openwrt installation: it assumes the
target already has the packages baked into the image (`kmod-nft-tproxy`,
`ip-full`, `xz-utils`, `tar`, `ca-bundle`). It writes the ~17 MB of payloads to
the overlay, which may not fit if the overlay is nearly full.

## WiFi

No WiFi network is served unless enabled. The two options are independent and
can run at the same time, typically on different radios:

* `openwrt.wifi.ap` creates a normal access point, bridged into the `lan`
  network, so WiFi clients behave like Ethernet LAN devices.
* `openwrt.wifi.client` makes the router join an upstream access point in STA
  mode and use it as its WAN gateway.

The Cudy host declares `radio0` (2.4 GHz) and `radio1` (5 GHz) in
`openwrt.wifi.radios`, which keeps the section names stable. For other devices,
declare the radios the same way using the path shown by `wifi config`, or leave
`wifi.radios = {}` and let OpenWrt autodetect `radio0`, `radio1`, ... at first
boot.

```nix
wifi = {
  country = "RU";
  ap = {
    enable = true;
    device = "radio1";
    ssid = "cudy-tr3000";
    key = "change-me";
  };
  client = {
    enable = true;
    device = "radio0";
    ssid = "upstream-wifi";
    key = "change-me";
  };
};
```

Enabling the AP also promotes the wired LAN device to a `br-lan` bridge, so
wired and wireless clients share the same L2 segment and DHCP/RA setup.

The uplink defaults to a separate `wwan` DHCP interface that is added to the
`wan` firewall zone, so the wired WAN (`eth0`) can stay connected as a fallback.
Set `wifi.client.network = "wan"` to attach the uplink to the existing `wan`
interface instead. `wifi.ap.encryption` and `wifi.client.encryption` default to
`psk2+ccmp`; use `none` for an open network, in which case no key is needed.
The generated uplink interface uses route metric `10` (`wifi.client.metric`),
so a connected wired WAN is preferred and WiFi becomes the fallback.

## Required placeholders

Replace these before real use:

1. `modules/hosts/cudy-tr3000-xray.json` — `outbounds[].settings.id`
   (`REPLACE-WITH-UUID`) with the VLESS UUID from the xray server.
2. `modules/hosts/cudy-tr3000.nix` — `adguard.adminPasswordHash`. The default
   hash is the bcrypt hash of `changeme`. Generate a new one with
   `mkpasswd -m bcrypt 'new-password'`.
3. `modules/hosts/cudy-tr3000.nix` — `lan.address` if the LAN should not be
   `192.168.1.1`.
4. Optional WireGuard: uncomment `openwrt.wireguard` in the host manifest and
   fill in the private key, addresses and peer public key/endpoint.

The router's `sshKeys` are installed as `/etc/dropbear/authorized_keys`, so the
deploy app can log in as root with the matching private key (the current host
reuses the `tias@laptop-tias` key).

AdGuard starts with no filter lists. Add them declaratively, for example:

```nix
adguard.filters = [
  {
    name = "AdGuard DNS filter";
    url = "https://adguardteam.github.io/HostlistsRegistry/assets/filter_1.txt";
  }
];
```

## How it fits together

* **Feature modules.** `lib/openwrt/modules/*.nix` are normal modules imported
  into the option evaluation by `modules/flake/hosts/openwrt.nix`. Enabling
  `openwrt.xray.enable` / `openwrt.adguard.enable` adds the payload, service
  and config file from inside the module, so the merged configuration is
  available to the host like any NixOS option (see below).
* **Payloads.** `xray` (`xray`, `geoip.dat`, `geosite.dat`) and
  `AdGuardHome` are packed as `tar.xz` into
  `/usr/share/nix-openwrt/payloads/`. At boot `nix-payloads` (`START=00`)
  extracts them into `/tmp/xray` and `/tmp/adguardhome`, so the binaries are
  compressed in flash and run from tmpfs. The image is ~27 MB; the payloads are
  ~9.5 MB (xray) and ~7.8 MB (AdGuard).
* **Services.** xray starts at `START=60`, AdGuard at `START=61`; both are
  plain procd services generated from `openwrt.services`, and the module values
  are defaults (`lib.mkDefault`).
* **DNS.** AdGuard listens on `0.0.0.0:53` (dnsmasq is moved to port 0) and
  serves DHCP option 6 to LAN clients. The firewall DNATs any other LAN
  port-53 traffic to AdGuard. AdGuard's upstream DoH (`:443`) is generated by a
  local process, so it is marked by the `xray_output` chain and proxied by
  xray.
* **TPROXY.** Forwarded traffic is redirected at `prerouting`/`mangle` to
  `127.0.0.1:12345`. Locally generated traffic is only *marked* in the
  `output` hook; the `fwmark 0x1 -> table 100` rule plus the
  `local default dev lo` route sends it back through `prerouting`, where the
  TPROXY statement handles it. This mirrors the working NixOS setup in
  `modules/services/xray-client.nix`.
  `nftables.tproxy.bypassDns` leaves port 53 alone so the DNAT hook (priority
  `-100`, which runs *after* the mangle hook at `-150`) can deliver DNS to
  AdGuard.
* **Routing marks.** `0x1/0xff` selects table `100` (tproxy loopback),
  `0x2/0xff` selects `main` (xray's own outbound sockets).
* **Offloading.** Flow offloading and hardware offloading are disabled, as they
  bypass the nftables TPROXY path.

`/etc/config/*` is written directly into the image and also applied by
`/etc/uci-defaults/99-nix-openwrt` on first boot.

## Overriding generated configuration

Feature modules define their generated services, payloads and files as module
defaults. A host can therefore change any generated option directly, without
losing the rest of the module:

```nix
openwrt = {
  xray = {
    enable = true;
    config = ./cudy-tr3000-xray.json;
  };

  # Module-generated values are defaults, a plain definition wins.
  services.xray = {
    preStart = ''
      mkdir -p /tmp/xray
    '';
    start = 70;
  };
};
```

The same applies to `openwrt.payloads.<name>`, `openwrt.files.<path>` and the
`openwrt.assertions` list that feature modules use for their own checks.

## Limitations

* **IPv4 only.** The nftables rules use `ip`/`ip protocol`, so IPv6 traffic is
  neither proxied nor filtered by the TPROXY chains. If IPv6 leaks matter for
  your setup, disable IPv6 on WAN (remove `wan6` and `lan.ip6assign`) or add
  equivalent `ip6` TPROXY rules and an IPv6 `local ::/0 dev lo` table.
* The AdGuard web UI is plain HTTP on `0.0.0.0:3000` and is only reachable from
  LAN. Change the default `changeme` password.
* The image is built for `x86_64-linux` build hosts because that is the only
  host platform for which OpenWrt publishes an ImageBuilder.

## Known maintenance issue

`downloads.openwrt.org` regenerates package indexes more often than the pinned
`nix-openwrt-imagebuilder` cache is refreshed. `lib/openwrt/build.nix`
(`patchedCache`) rewrites the `25.12.7` feed hashes to the live ones. If the
server regenerates the indexes again, the build fails with a hash mismatch and
those `sed` replacements must be updated.
