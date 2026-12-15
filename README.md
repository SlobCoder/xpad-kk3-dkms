# xpad-kk3-dkms (GuliKit KK3 Max USB-Phantom-Input-Fix)

Dieses DKMS-Paket basiert auf `paroj/xpad` und behebt zufällige Phantom-/Geistereingaben (z. B. spontane Home-/Guide-, Trigger- oder D-Pad-Auslösungen) beim Betrieb des **GuliKit KK3 Max** per USB-Kabel im XInput-Modus (`045e:028e`) unter Linux.

## Was der Patch behebt

Bekannte Kernel-/Treiber-Issues (`paroj/xpad#280`, `ValveSoftware/SteamOS#1451`): Im kabelgebundenen USB-Modus sendet der KK3 Max sporadisch Status-/Sonderpakete auf dem Interrupt-IN-Endpoint, bei denen zwar `data[0] == 0x00` gilt, aber nicht der reguläre 20-Byte-Xbox-360-Input-Header `data[1] == 0x14` anliegt. Der Standard-`xpad`-Treiber prüft nur `data[0] != 0x00` und interpretiert solche Pakete fälschlich als gedrückte Tasten.

Änderungen in `xpad.c`:
- **`xpad360_process_packet()`**: Verwirft alle Pakete, bei denen `data[0] != 0x00 || data[1] != 0x14` ist.
- **`xpad_irq_in()` (`case XTYPE_XBOX360`)**: Verwirft zu kurze Pakete (`urb->actual_length < 20`) sauber per `break`, damit der Input-URB weiter eingereicht bleibt.
- **Optionales Debug-Logging (`log_dropped`)**: Kernel-Modulparameter (Standard `0`), um verworfene Pakete rate-limitiert im Kernel-Log sichtbar zu machen.
- **`MODULE_VERSION("0.1.0-kk3")`**: Zur eindeutigen Unterscheidung vom Standard-Kernelmodul via `modinfo xpad`.

## Installation (Arch Linux / CachyOS)

```sh
cd /mnt/Projekt/KK3Max/xpad-kk3-dkms
makepkg -si
```

Alternativ ohne `pacman`-Paket direkt über DKMS:

```sh
sudo install -d /usr/src/xpad-kk3-0.1.0
sudo install -m644 xpad.c Makefile dkms.conf /usr/src/xpad-kk3-0.1.0/
sudo dkms add -m xpad-kk3 -v 0.1.0
sudo dkms autoinstall
```

## Wichtiger Hinweis zu `7.3.8-2-cachyos-custom`

DKMS kann ein Modul nur für Kernel bauen, deren Header-Verzeichnis `/lib/modules/<kernel>/build` installiert ist:
- **Vorhanden:** `7.3.8-1-cachyos` (`linux-cachyos-headers`) und `6.18.67-1-cachyos-lts` (`linux-cachyos-lts-headers`).
- **Fehlt aktuell:** `7.3.8-2-cachyos-custom` hat kein `/lib/modules/7.3.8-2-cachyos-custom/build`.

Um das gepatchte `xpad`-Modul auf `7.3.8-2-cachyos-custom` zu nutzen, gibt es zwei Möglichkeiten:
1. Passendes Custom-Headers-Paket (z. B. über `cachyos-kernel-manager` oder das gebaute `linux-cachyos-custom-headers-*.pkg.tar.zst`) installieren und anschließend `sudo dkms autoinstall` ausführen.
2. Alternativ in den Standard-Kernel `linux-cachyos` (`7.3.8-1-cachyos`) oder `linux-cachyos-lts` (`6.18.67-1-cachyos-lts`) booten.

## Modul neu laden & prüfen

```sh
sudo modprobe -r xpad
sudo modprobe xpad
modinfo xpad | grep -E 'filename|version|parm'
```

Erwartete Ausgabe zeigt den Pfad unter `.../updates/dkms/xpad.ko.zst` und `version: 0.1.0-kk3`.

Zum Prüfen, ob fehlerhafte Pakete im USB-Betrieb gefiltert werden:

```sh
echo 1 | sudo tee /sys/module/xpad/parameters/log_dropped
sudo dmesg -w | grep xpad-kk3
```

Zum Deaktivieren des Loggings wieder `0` schreiben (oder beim Laden `sudo modprobe xpad log_dropped=1` verwenden).

## Deinstallation

```sh
sudo pacman -R xpad-kk3-dkms
```

Danach wird wieder das reguläre `xpad`-Modul des Kernels geladen (`sudo modprobe -r xpad && sudo modprobe xpad`).

## Versionsverwaltung (`jj`)

Dieses Repository verwendet [Jujutsu (`jj`)](https://github.com/jj-vcs/jj). Status und Verlauf können mit `jj --no-pager status` und `jj --no-pager log` eingesehen werden.
