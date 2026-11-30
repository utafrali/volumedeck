# VolumeDeck

English · [Türkçe](README.tr.md) · [简体中文](README.zh-Hans.md) · [Español](README.es.md) · [हिन्दी](README.hi.md) · [العربية](README.ar.md) · [Français](README.fr.md)

A small macOS menu bar app that lists the apps currently playing sound and lets you lower or mute each one separately.

## Requirements

- macOS 14.2 or later
- Xcode command line tools (Swift toolchain)

## Build and install

```sh
./build.sh            # builds and signs build/VolumeDeck.app
./build.sh --install  # also installs it to ~/Applications and opens it
```

The signing identity is the first "Apple Development" identity in your keychain, or the one named in `VOLUMEDECK_SIGN_ID`. If none is found, an ad-hoc signature is used and permissions may reset on every build.

To use a different bundle ID, set `VOLUMEDECK_BUNDLE_ID` (default `app.volumedeck.VolumeDeck`).

## Permission

On first use macOS asks for the "System Audio Recording" permission. Without it, apps cannot be adjusted. If an adjusted app goes silent, allow VolumeDeck under System Settings > Privacy & Security > Screen & System Audio Recording.

## Usage

- **Playing now**: apps making sound right now. **Recent**: apps that stopped in the last 10 minutes. **Adjusted**: other apps whose setting was changed.
- The slider lowers the volume, the speaker button mutes, and "Mute all" silences everything.
- The menu bar icon shows the system volume in ten steps. The speaker is filled while an app plays and crossed out when the system is muted.
- Volume keys: app levels follow the system volume up and back down, and the mute key and "Mute all" are one state. At full system volume, keep pressing volume up to open turned-down and muted apps.
- The ⋯ menu holds the language (English, Türkçe, 简体中文, Español, हिन्दी, العربية, Français or the system language), "Launch at login" and quit.
- Settings are kept after the app quits.

## Limits

- Sound is controlled per app, not per browser tab.
- Per-app volume works only while VolumeDeck is running; quitting it restores normal sound.
- Volume can only be lowered, not raised above 100%.
- An adjusted app plays on the default output device, about 22 ms later than usual.

## How it works

VolumeDeck watches Core Audio for processes that output sound. For each adjusted app it creates a Core Audio process tap that mutes the original output, applies the chosen gain, and plays the result on the default output device. Apps at 100% are not touched. No audio is recorded or stored.

## Development

```sh
swift test                                      # tests
swift run VolumeDeck --dump                     # lists audio processes (no UI)
open -n build/VolumeDeck.app --args --popover   # opens the real menu bar window
```

## License

[MIT](LICENSE)
