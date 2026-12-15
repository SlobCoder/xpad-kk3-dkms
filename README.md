# xpad-kk3-dkms

[Deutsch](README.de.md)

Out-of-tree DKMS Linux kernel driver based on [`paroj/xpad`](https://github.com/paroj/xpad) that eliminates random phantom/ghost inputs on the **GuliKit KK3 Max** controller when connected over wired USB in XInput mode (`045e:028e`, `XTYPE_XBOX360`).

## Problem & Root Cause

Tracked upstream in [`paroj/xpad#280`](https://github.com/paroj/xpad/issues/280) and [`ValveSoftware/SteamOS#1451`](https://github.com/ValveSoftware/SteamOS/issues/1451):

When used over USB in XInput mode, the GuliKit KK3 Max occasionally sends short or vendor/status packets on the interrupt IN endpoint whose first byte is `0x00`, while byte 1 (`data[1]`) is **not** the standard Xbox 360 input-report length `0x14` (20 bytes).

- **Windows (`xusb22.sys`):** Already ignores non-`0x00 0x14` packets, so Windows is unaffected.
- **Stock Linux `xpad`:** Only checks `if (data[0] != 0x00)` inside `xpad360_process_packet()`, so it misinterprets these non-input packets as bogus button presses, Guide/Home taps, trigger spikes, or stick jumps.

### Compatibility Notes

- **Xbox 360 Wireless (`XTYPE_XBOX360W`):** Wireless receivers forward 19-byte `0x00 0x13` reports into `xpad360_process_packet()`. The `data[1] != 0x14` check here is gated on `xpad->xtype == XTYPE_XBOX360`, so `XTYPE_XBOX360W` continues to work unchanged.
- **GuliKit Hyperlink 2.4 GHz Adapter:** Emulates a wired Xbox 360 device with standard 20-byte `0x00 0x14` input packets and remains compatible.

## What Changed vs. Upstream `paroj/xpad`

Based on `paroj/xpad` commit [`574ae4ee61f5b460eec5238c874228f4d55211f4`](https://github.com/paroj/xpad/commit/574ae4ee61f5b460eec5238c874228f4d55211f4):

- **`xpad360_process_packet()`**: Drops wired Xbox 360 packets unless both `data[0] == 0x00` and `data[1] == 0x14` (`xpad->xtype == XTYPE_XBOX360`).
- **`xpad_irq_in()` (`case XTYPE_XBOX360`)**: Drops truncated packets with `urb->actual_length < 20` cleanly via `break` so the URB continues to be resubmitted.
- **`log_dropped` module parameter**: Optional runtime boolean (default `0`) to log dropped packets (rate-limited via `dev_info_ratelimited`) to `dmesg`.
- **`MODULE_VERSION("0.1.0-kk3")`**: Makes the active DKMS override immediately visible in `modinfo xpad`.
- **Clean compilation**: Fixes two `-Wimplicit-fallthrough` warnings in `xpad_set_up_abs()` (with a pre-5.4 `fallthrough` compatibility macro) and auto-detects `LLVM=1` for Clang-built kernels in [Makefile](Makefile).

---

## Installation

### Generic Linux (Any DKMS Distro)

Install `dkms`, your kernel headers, and build tools (`gcc`/`make` or `clang`/`lld` on Clang-built kernels), then run:

```sh
git clone https://github.com/SlobCoder/xpad-kk3-dkms.git
cd xpad-kk3-dkms
sudo ./install.sh
```

Options:
- `sudo ./install.sh -k <kernel-version>` — build for a specific installed kernel version.
- `sudo ./install.sh --all` — build for every kernel with headers under `/lib/modules/*/build`.
- `sudo ./uninstall.sh` — remove DKMS registration and restore the stock `xpad` module.

### Arch Linux / CachyOS / Manjaro / EndeavourOS

Package definitions live under [`packaging/arch/`](packaging/arch/):

```sh
# Release tarball PKGBUILD (after creating/publishing v0.1.0 release):
cd packaging/arch
makepkg -si

# Or track the git repository directly:
makepkg -p PKGBUILD-git -si
```

Note for Arch derivatives: DKMS installs into `updates/` and automatically takes priority over the kernel's built-in `xpad` module via `/usr/lib/depmod.d/search.conf`. Remove `xpad-dkms` or `xpad-noone-dkms` if previously installed.

### Debian / Ubuntu / Linux Mint / Pop!_OS

Install a prebuilt `.deb` from GitHub Releases:

```sh
sudo apt update
sudo apt install ./xpad-kk3-dkms_*.deb
```

Or build the `.deb` locally from source:

```sh
sudo apt update
sudo apt install build-essential debhelper dh-dkms dkms linux-headers-$(uname -r)
cp -a packaging/debian debian
dpkg-buildpackage -us -uc -b
sudo apt install ../xpad-kk3-dkms_*.deb
```

### Fedora / Nobara / RHEL / openSUSE

Install a prebuilt `.rpm` from GitHub Releases:

```sh
sudo dnf install ./xpad-kk3-dkms-*.noarch.rpm
```

Or build from the RPM spec:

```sh
sudo dnf install rpm-build dkms kernel-devel kernel-headers
mkdir -p ~/rpmbuild/SOURCES
tar --exclude='.git' --exclude='.jj' --transform 's,^\.,xpad-kk3-dkms-0.1.0,' -czf ~/rpmbuild/SOURCES/xpad-kk3-dkms-0.1.0.tar.gz .
rpmbuild -bb packaging/rpm/xpad-kk3-dkms.spec
sudo dnf install ~/rpmbuild/RPMS/noarch/xpad-kk3-dkms-*.rpm
```

Or use `sudo ./install.sh` directly.

### NixOS

This repository ships a [`flake.nix`](flake.nix) exposing `packages.<system>.xpad-kk3` and `nixosModules.default`.

In your `flake.nix`:

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    xpad-kk3.url = "github:SlobCoder/xpad-kk3-dkms";
  };

  outputs = { self, nixpkgs, xpad-kk3, ... }: {
    nixosConfigurations.myhost = nixpkgs.lib.nixosSystem {
      modules = [
        xpad-kk3.nixosModules.default
        {
          hardware.xpad-kk3.enable = true;
          # Optional: log dropped packets to dmesg
          # hardware.xpad-kk3.logDropped = true;
        }
      ];
    };
  };
}
```

Alternatively, apply [`patches/0001-xpad-kk3-max-packet-filter-linux.patch`](patches/0001-xpad-kk3-max-packet-filter-linux.patch) cleanly via `boot.kernelPatches`:

```nix
boot.kernelPatches = [{
  name = "xpad-kk3-max-packet-filter";
  patch = ./patches/0001-xpad-kk3-max-packet-filter-linux.patch;
}];
```

### Gentoo & Custom Kernels

If you compile your own kernel and prefer not to use DKMS, apply the minimal upstream-style kernel patch directly to your kernel tree:

- Kernel tree patch: [`patches/0001-xpad-kk3-max-packet-filter-linux.patch`](patches/0001-xpad-kk3-max-packet-filter-linux.patch)
- Upstream `paroj/xpad` diff: [`patches/0001-xpad-kk3-max-packet-filter-paroj.patch`](patches/0001-xpad-kk3-max-packet-filter-paroj.patch)

```sh
patch -Np1 -d /usr/src/linux -i patches/0001-xpad-kk3-max-packet-filter-linux.patch
```

### SteamOS (Steam Deck) & Immutable Distros (Bazzite / Fedora Atomic)

- **SteamOS:** The root filesystem is read-only and stock OS updates wipe custom packages/headers; out-of-tree DKMS is generally impractical without unlocking `steamos-readonly` and sourcing matching kernel headers after every update.
- **Fedora Atomic / Bazzite / Bluefin / Kinoite:** Out-of-tree modules work best via an RPM built from [`packaging/rpm/xpad-kk3-dkms.spec`](packaging/rpm/xpad-kk3-dkms.spec) (or custom Universal Blue image / upstream kernel inclusion).

The long-term fix for immutable distributions is merging [`patches/0001-xpad-kk3-max-packet-filter-linux.patch`](patches/0001-xpad-kk3-max-packet-filter-linux.patch) upstream into `paroj/xpad` and the mainline Linux kernel.

---

## Verification & Debug Logging

Confirm the patched DKMS module is loaded instead of the built-in kernel module:

```sh
modinfo xpad | grep -E '^(filename|version|parm):'
```

Expected output shows the path under `updates/` (or `updates/dkms/` / `extra/`) and `version: 0.1.0-kk3`.

If your controller was already plugged in, reload the module (or replug the controller):

```sh
sudo modprobe -r xpad && sudo modprobe xpad
```

To watch malformed packets get filtered live in the kernel log:

```sh
echo 1 | sudo tee /sys/module/xpad/parameters/log_dropped
sudo dmesg -w | grep xpad-kk3
```

Disable logging again by writing `0` (or load permanently with `options xpad log_dropped=1` under `/etc/modprobe.d/`).

---

## Secure Boot (MOK Signing)

If Secure Boot is enabled (common on dual-boot Ubuntu/Debian/Fedora/openSUSE setups), `modprobe xpad` may fail with:

```text
modprobe: ERROR: could not insert 'xpad': Key was rejected by service
```

DKMS automatically signs modules with its Machine Owner Key (`/var/lib/dkms/mok.pub`). Enroll it once:

```sh
sudo mokutil --import /var/lib/dkms/mok.pub
```

Reboot and complete the MOK enrollment prompt in the blue MokManager screen.

---

## Upstream & License

- Licensed under **GPL-2.0-or-later** ([`LICENSE`](LICENSE)).
- Based on [`paroj/xpad`](https://github.com/paroj/xpad) commit [`574ae4ee61f5b460eec5238c874228f4d55211f4`](https://github.com/paroj/xpad/commit/574ae4ee61f5b460eec5238c874228f4d55211f4).
- Standalone upstream-ready patches are included under [`patches/`](patches/).

## Development (Jujutsu / `jj`)

This repository uses [Jujutsu (`jj`)](https://github.com/jj-vcs/jj) colocated with Git (`jj git init --colocate`). Use `jj status` / `jj log` for local development.
