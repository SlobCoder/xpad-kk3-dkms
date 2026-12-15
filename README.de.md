# xpad-kk3-dkms

[English](README.md)

Out-of-Tree-DKMS-Treiber auf Basis von [`paroj/xpad`](https://github.com/paroj/xpad), der zufällige Phantom-/Geistereingaben des **GuliKit KK3 Max** im kabelgebundenen USB-XInput-Modus (`045e:028e`, `XTYPE_XBOX360`) unter Linux verhindert.

## Problem & Ursache

Bekannte Upstream-Issues: [`paroj/xpad#280`](https://github.com/paroj/xpad/issues/280) und [`ValveSoftware/SteamOS#1451`](https://github.com/ValveSoftware/SteamOS/issues/1451).

Im USB-XInput-Betrieb sendet der GuliKit KK3 Max sporadisch kurze oder Status-/Vendor-Pakete auf dem Interrupt-IN-Endpoint, deren erstes Byte zwar `0x00` ist, deren zweites Byte (`data[1]`) aber **nicht** der regulären 20-Byte-Eingabelänge `0x14` entspricht.

- **Windows (`xusb22.sys`):** Verwirft Pakete außerhalb von `0x00 0x14` bereits im Treiber.
- **Standard-Linux-`xpad`:** Prüft in `xpad360_process_packet()` nur `data[0] != 0x00` und interpretiert solche Sonderpakete fälschlich als gedrückte Tasten (oft Guide/Home, Trigger oder Stick-Sprünge).

### Kompatibilität

- **Xbox 360 Wireless (`XTYPE_XBOX360W`):** Wireless-Empfänger leiten 19-Byte-Pakete mit Header `0x00 0x13` weiter. Die Prüfung `data[1] != 0x14` greift ausschließlich bei `xpad->xtype == XTYPE_XBOX360`, sodass Xbox-360-Wireless-Controller unverändert funktionieren.
- **GuliKit Hyperlink 2,4-GHz-Adapter:** Meldet reguläre 20-Byte-`0x00 0x14`-Pakete (`XTYPE_XBOX360`) und bleibt voll kompatibel.

## Änderungen gegenüber Upstream (`paroj/xpad`)

Basis ist `paroj/xpad`-Commit [`574ae4ee61f5b460eec5238c874228f4d55211f4`](https://github.com/paroj/xpad/commit/574ae4ee61f5b460eec5238c874228f4d55211f4):

- **`xpad360_process_packet()`**: Verwirft `XTYPE_XBOX360`-Pakete, wenn `data[0] != 0x00 || (xpad->xtype == XTYPE_XBOX360 && data[1] != 0x14)`.
- **`xpad_irq_in()` (`case XTYPE_XBOX360`)**: Verwirft zu kurze Pakete (`urb->actual_length < 20`) sauber per `break`, damit der URB weiter eingereicht bleibt.
- **Optionaler Modulparameter `log_dropped`**: Standard `0`; mit `1` werden verworfene Pakete rate-limitiert (`dev_info_ratelimited`) im Kernel-Log protokolliert.
- **`MODULE_VERSION("0.1.0-kk3")`**: Zur eindeutigen Identifikation via `modinfo xpad`.
- **Sauberer Build**: Behebt zwei `-Wimplicit-fallthrough`-Warnungen in `xpad_set_up_abs()` (inkl. Pre-5.4-Compat-Makro) und erkennt Clang-Kernel (`CONFIG_CC_IS_CLANG=y`) im [Makefile](Makefile) automatisch.

---

## Installation

### Generisches Linux (alle Distributionen mit DKMS)

`dkms`, passende Kernel-Header sowie Compiler/Build-Tools installieren und ausführen:

```sh
git clone https://github.com/SlobCoder/xpad-kk3-dkms.git
cd xpad-kk3-dkms
sudo ./install.sh
```

Optionen:
- `sudo ./install.sh -k <kernel-version>` – nur für eine bestimmte Kernel-Version bauen.
- `sudo ./install.sh --all` – für alle Kernel mit installierten Headern unter `/lib/modules/*/build` bauen.
- `sudo ./uninstall.sh` – DKMS-Eintrag entfernen und wieder den Standard-`xpad`-Treiber aktivieren.

### Arch Linux / CachyOS / Manjaro / EndeavourOS

Paketdefinitionen liegen unter [`packaging/arch/`](packaging/arch/):

```sh
# Release-Tarball-PKGBUILD (nach Tag/Release v0.1.0):
cd packaging/arch
makepkg -si

# Oder direkt vom Git-Stand:
makepkg -p PKGBUILD-git -si
```

Hinweis: Falls `xpad-dkms` oder `xpad-noone-dkms` installiert ist, dieses vorher entfernen.

### Debian / Ubuntu / Linux Mint / Pop!_OS

Fertiges `.deb` aus den GitHub Releases installieren:

```sh
sudo apt update
sudo apt install ./xpad-kk3-dkms_*.deb
```

Oder lokal selbst bauen:

```sh
sudo apt update
sudo apt install build-essential debhelper dh-dkms dkms linux-headers-$(uname -r)
cp -a packaging/debian debian
dpkg-buildpackage -us -uc -b
sudo apt install ../xpad-kk3-dkms_*.deb
```

### Fedora / Nobara / RHEL / openSUSE

Fertiges `.rpm` aus den GitHub Releases installieren:

```sh
sudo dnf install ./xpad-kk3-dkms-*.noarch.rpm
```

Oder über das RPM-Spec selbst bauen:

```sh
sudo dnf install rpm-build dkms kernel-devel kernel-headers
mkdir -p ~/rpmbuild/SOURCES
tar --exclude='.git' --exclude='.jj' --transform 's,^\.,xpad-kk3-dkms-0.1.0,' -czf ~/rpmbuild/SOURCES/xpad-kk3-dkms-0.1.0.tar.gz .
rpmbuild -bb packaging/rpm/xpad-kk3-dkms.spec
sudo dnf install ~/rpmbuild/RPMS/noarch/xpad-kk3-dkms-*.rpm
```

Alternativ direkt `sudo ./install.sh` verwenden.

### NixOS

Im Repo liegt eine [`flake.nix`](flake.nix) mit `packages.<system>.xpad-kk3` und `nixosModules.default`:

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
          # Optional: verworfene Pakete ins Kernel-Log schreiben
          # hardware.xpad-kk3.logDropped = true;
        }
      ];
    };
  };
}
```

Alternativ lässt sich [`patches/0001-xpad-kk3-max-packet-filter-linux.patch`](patches/0001-xpad-kk3-max-packet-filter-linux.patch) direkt über `boot.kernelPatches` einbinden:

```nix
boot.kernelPatches = [{
  name = "xpad-kk3-max-packet-filter";
  patch = ./patches/0001-xpad-kk3-max-packet-filter-linux.patch;
}];
```

### Gentoo & Custom-Kernel

Wer den Kernel direkt selbst baut, kann statt DKMS den kompakten Kernel-Patch direkt anwenden:

- Kernel-Patch: [`patches/0001-xpad-kk3-max-packet-filter-linux.patch`](patches/0001-xpad-kk3-max-packet-filter-linux.patch)
- Upstream-`paroj/xpad`-Diff: [`patches/0001-xpad-kk3-max-packet-filter-paroj.patch`](patches/0001-xpad-kk3-max-packet-filter-paroj.patch)

```sh
patch -Np1 -d /usr/src/linux -i patches/0001-xpad-kk3-max-packet-filter-linux.patch
```

### SteamOS (Steam Deck) & Immutable-Distributionen (Bazzite / Fedora Atomic)

- **SteamOS:** Das Root-Dateisystem ist schreibgeschützt und System-Updates überschreiben nachgerüstete Pakete/Header; klassisches DKMS überlebt Updates nicht zuverlässig.
- **Fedora Atomic / Bazzite:** Einbau gelingt am saubersten über das RPM-Spec ([`packaging/rpm/xpad-kk3-dkms.spec`](packaging/rpm/xpad-kk3-dkms.spec)) in einem eigenen Image-Layer oder nach Upstream-Aufnahme des Kernel-Patches.

Die dauerhafte Lösung für Immutable-Systeme ist das Einreichen von [`patches/0001-xpad-kk3-max-packet-filter-linux.patch`](patches/0001-xpad-kk3-max-packet-filter-linux.patch) bei `paroj/xpad` und im Linux-Kernel.

---

## Prüfung & Debug-Logging

Prüfen, ob das DKMS-Modul aktiv ist:

```sh
modinfo xpad | grep -E '^(filename|version|parm):'
```

Die Ausgabe sollte den Pfad unter `updates/` (bzw. `updates/dkms/` / `extra/`) sowie `version: 0.1.0-kk3` anzeigen. Bei Bedarf neu laden:

```sh
sudo modprobe -r xpad && sudo modprobe xpad
```

Gefilterte Pakete live beobachten:

```sh
echo 1 | sudo tee /sys/module/xpad/parameters/log_dropped
sudo dmesg -w | grep xpad-kk3
```

Zum Deaktivieren wieder `0` schreiben (oder dauerhaft per `/etc/modprobe.d/*.conf` mit `options xpad log_dropped=1` konfigurieren).

---

## Secure Boot (MOK-Signierung)

Bei aktivem Secure Boot (z. B. Ubuntu/Debian/Fedora/openSUSE mit Dual-Boot) schlägt `modprobe xpad` ohne MOK-Schlüssel mit `Key was rejected by service` fehl. In diesem Fall den DKMS-MOK-Key einmalig registrieren:

```sh
sudo mokutil --import /var/lib/dkms/mok.pub
```

Danach neu starten und die MOK-Registrierung im MokManager bestätigen.

---

## Upstream & Lizenz

- Steht unter **GPL-2.0-or-later** ([`LICENSE`](LICENSE)).
- Basiert auf [`paroj/xpad`](https://github.com/paroj/xpad) Commit [`574ae4ee61f5b460eec5238c874228f4d55211f4`](https://github.com/paroj/xpad/commit/574ae4ee61f5b460eec5238c874228f4d55211f4).
- Eigenständige Patches für Upstream/Kernel liegen unter [`patches/`](patches/).

## Entwicklung (Jujutsu / `jj`)

Dieses Repository nutzt [Jujutsu (`jj`)](https://github.com/jj-vcs/jj) colokiert mit Git (`jj git init --colocate`). Status und Verlauf können mit `jj status` und `jj log` geprüft werden.
