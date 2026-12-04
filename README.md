<p align="center">
  🇬🇧 <b>English</b> &nbsp;·&nbsp; 🇹🇷 <a href="README.tr.md"><b>Türkçe için tıklayın</b></a>
</p>

<p align="center">
  <img src="docs/media/beacon-en.gif" alt="Beacon: music, AirPods battery, AirDrop and an AI assistant in the MacBook notch" width="720">
</p>

<h1 align="center">Beacon</h1>

<p align="center">
  <b>A free, open-source Dynamic Island for your MacBook's notch.</b><br>
  <a href="../../releases/latest"><b>Download</b></a> ·
  <a href="#install">Install</a> ·
  <a href="#privacy">Privacy</a>
</p>

<p align="center">
  macOS 14 or later · Apple Silicon and Intel · Signed and notarized by Apple · MIT license
</p>

---

Your MacBook has a notch. Beacon turns it into a small, living island: it shows what's playing, your AirPods
battery and AirDrop progress, and when you move the pointer to it, it opens into a panel with search, an AI
assistant, your calendar, a focus timer and more. No account, no subscription, no tracking.

▶️ **Watch the 40-second video:** [English](../../releases/latest/download/beacon-en.mp4) ·
[Türkçe](../../releases/latest/download/beacon-tr.mp4)

## Features

- **Now playing:** Spotify and Apple Music. Album art, colors that follow the artwork, progress, controls,
  and a small card when the track changes.
- **System indicators:** volume, brightness, charging and low battery, audio output switching,
  and a dot when the microphone or camera is in use.
- **Headphones:** AirPods and Beats battery for left, right and case, and the name and battery of other
  Bluetooth headphones.
- **AirDrop and downloads:** progress right on the notch, then *Shelve · Show in Finder · Open*.
- **Tabs** (open the island to see them):
  - **Search** (⌥ Space): apps, quick math, system commands, or the web
  - **AI assistant:** Claude, ChatGPT, Gemini or Grok, typed or spoken, with your own API key
  - **Calendar:** your next meetings, with a *Join* button for Zoom, Meet, Teams, Webex and FaceTime
  - **Focus timer**, **notes**, **file shelf** (drag files onto the notch), **clipboard and screenshot history**,
    and a **camera mirror**
- **Live activities from your own scripts:** `beacon://activity?…` (see [`scripts/beacon-activity`](scripts/beacon-activity))
- **Made to fit in:** black, glass or tinted themes; reorder or hide tabs; English and Turkish.

## Install

1. Download **`Beacon-x.y.z.dmg`** from the [latest release](../../releases/latest).
2. Open the DMG and drag **Beacon** onto **Applications**.
3. Open Beacon from Applications or Spotlight (⌘ Space, type *Beacon*).
   It's signed and notarized by Apple, so it opens without security warnings.
4. A short welcome screen explains each permission. **All of them are optional**: skip any you don't want.
5. Move the pointer to the notch. That's it.

Beacon lives in the menu bar (the capsule icon). Settings, *Check for Updates* and *Report a Problem* are there.

### Permissions

| Permission | What it's for | If you skip it |
|---|---|---|
| **Automation** (Spotify / Music) | Reading the current track and controlling playback. macOS asks the first time music plays. | No now-playing info |
| **Accessibility** | Showing the island instead of the system volume and brightness overlay. Beacon only looks at those keys. | The system overlay appears as usual |
| **Calendar** | Your next meeting and the *Join* button. Read-only. | Calendar tab stays empty |
| **Bluetooth** | Headphone name and battery | No headphone battery |
| **Microphone and Speech Recognition** | Talking to the AI assistant, only when you tap the mic | Typing still works |
| **Camera** | The mirror tab, only after you press *Open mirror* | No mirror |

You can change any of these later in **System Settings › Privacy & Security**.

### Updating

Beacon checks for updates once a day and asks before installing. You can also choose
*Check for Updates…* from the menu bar icon. Updates are signed; Beacon refuses any update that isn't.

### Uninstalling

Quit Beacon from the menu bar, then move **Beacon** from Applications to the Trash.
To also remove its settings, delete `~/Library/Containers/dev.denizgoksu.Beacon`.

## Privacy

Beacon collects nothing and has no analytics. It only goes online for:

- **Spotify album art** (HTTPS, from Spotify's servers)
- **Weather**, if you turn it on ([Open-Meteo](https://open-meteo.com); only the city name is sent)
- **The AI assistant**, if you set it up: what you type goes directly to the provider you chose, using your own
  API key, which is stored in your Keychain
- **Update checks** on GitHub

Clipboard history is **off by default**, kept only in memory, and skips password managers and any app you exclude.
The app runs in the macOS App Sandbox. Details: [SECURITY.md](SECURITY.md).

## FAQ

**Does it work on a Mac without a notch, or on an external display?**
Beacon is made for MacBooks with a notch. On other displays you can turn on
*Settings › Show on displays without a notch*, and the island appears at the top center of the screen.

**Is it really free?** Yes, free and open source under the MIT license. No ads, no paid tier.

**Something's wrong. How do I tell you?**
Menu bar icon › **Report a Problem…** opens a GitHub form with your Beacon and macOS versions already filled in.
You can also [open an issue](../../issues/new/choose) yourself, in English or Turkish.
For security problems, please use [private reporting](../../security/advisories/new) instead.

## Building from source

```sh
swift test                 # tests
./scripts/build.sh         # build/Beacon.app (universal, ad-hoc signed)
./scripts/make-dmg.sh      # build/Beacon-<version>.dmg + SHA-256
```

Requires Xcode 26 / Swift 6.2 or later. Releases are built, signed and notarized with
[`scripts/release.sh`](scripts/release.sh). Each published DMG is then checked by a
[public workflow](.github/workflows/verify-release.yml) that verifies its checksum, signature and notarization.

## Contact

Made by **Murat Deniz Demir** · [muratdenizdemir.dev@gmail.com](mailto:muratdenizdemir.dev@gmail.com) ·
[GitHub](https://github.com/DenizGoksu)

For bugs and ideas, please [open an issue](../../issues/new/choose) so others can follow along too.

## License

[MIT](LICENSE) © 2026 Murat Deniz Demir
