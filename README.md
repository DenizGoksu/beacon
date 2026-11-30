# Beacon

A free, open-source Dynamic Island for the MacBook notch.
Mac çentiği için ücretsiz ve açık kaynak Dynamic Island.

- **Now playing** — Spotify and Music: artwork, colors, controls, track-change card
- **System indicators** — volume, brightness, charging, low battery, output device,
  AirPods/Beats battery (left · right · case), mic/camera in use
- **AirDrop & downloads** — progress on the notch, then *Shelve · Show in Finder · Open*
- **Tabs** — search (⌥ Space), AI assistant (bring your own key), calendar with Join
  buttons, focus timer, notes, file shelf, clipboard & screenshot history, camera mirror
- **Live activities** — show progress from your own scripts: `beacon://activity?…`
  (see `scripts/beacon-activity`)
- Turkish and English, macOS 14 or later, Apple Silicon and Intel

## Install / Kurulum

Download the DMG from [Releases](../../releases), drag Beacon to Applications and
open it. The welcome screen walks you through the (all optional) permissions.

DMG'yi [Releases](../../releases) sayfasından indir, Beacon'ı Uygulamalar'a sürükle
ve aç. Karşılama ekranı (hepsi isteğe bağlı) izinleri tek tek anlatır.

## Privacy / Gizlilik

Beacon collects nothing. It only goes online for Spotify album art and, if enabled,
the weather. See [SECURITY.md](SECURITY.md) for details.

## Build / Derleme

```sh
swift test                 # tests
./scripts/build.sh         # build/Beacon.app (universal, ad-hoc signed)
./scripts/make-dmg.sh      # build/Beacon-<version>.dmg + SHA-256
```

Requires Xcode 26 / Swift 6.2 or later.

## License

MIT © 2026 Deniz Göksu
