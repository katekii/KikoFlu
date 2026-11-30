<div align="center">
  <img src="assets/icons/app_icon_opaque.png" alt="KikoFlu" width="120" height="120">

  # KikoFlu Edge

  A cross-platform doujin voice client for self-hosted Kikoeru servers and online services.
  Built with Flutter — supports Android, Windows, macOS, Linux, iOS.

  An independent fork of [Rikunss/KikoFlu](https://github.com/Rikunss/KikoFlu) (Edge) with our own listening interface, sources, local subtitles and content filter.

  [![Flutter](https://img.shields.io/badge/Flutter-3.0+-02569B?logo=flutter)](https://flutter.dev)
  [![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20iOS%20%7C%20Windows%20%7C%20macOS%20%7C%20Linux-lightgrey)](#)
  [![License](https://img.shields.io/badge/License-GPLv3-blue.svg)](LICENSE)

</div>

<div align="center">
  <img src="screenshots/1.jpg" width="950" alt="KikoFlu Screenshot">
</div>

## Features

- 🎵 **Media Playback** — Background play, queue management, fullscreen player, speed control, loop/shuffle
- 🔊 **Hi-Res & USB DAC** — Bit-perfect audio output via AAudio exclusive mode & libusb (decent-player)
- 🎛️ **Equalizer & Replay Gain** — Built-in EQ with presets, automatic volume normalization
- 🤖 **AI Transcription** — On-device Whisper.cpp, batch transcription, auto LRC generation
- 📝 **Subtitle System** — Import, edit, sync, real-time translation with LLM support
- 📥 **Downloads** — Full/selective download, offline browsing, filter by circle/VA/tag
- 📋 **Smart Playlists** — Auto-generated playlists by tag, VA, rating, release date, subtitle presence
- 📊 **Listening Stats** — Comprehensive dashboard with trends and history breakdown
- 🔍 **Advanced Search** — Multi-tag/exclude-tag filtering with multi-dimensional sorting
- 📁 **Custom File Picker** — Built-in file manager with breadcrumb nav, search, hidden files toggle
- 🌐 **i18n** — 简体中文 / 繁體中文 / English / 日本語 / Русский / Indonesian
- 📱 **Android** — Floating lyrics, home screen widget, keep-screen-on, progress sync
- 🎧 **Listening Interface** — Responsive home / search / library shell with a docked player
- 🌍 **Multiple Sources** — Browse and download from Kikoeru plus public web sources, with HLS streams and chapters
- 💬 **Local Subtitles** — Generate subtitles on-device (whisper.cpp) before or while you listen
- 🛡️ **Content Filter** — General mode hides unrated and mature works across browsing, history, downloads and playback

## Download

Get the latest build from [Releases](https://github.com/katekii/KikoFlu/releases/latest).

## Build from Source

### Requirements
- Flutter SDK 3.0+ & Dart SDK 3.0+

```bash
git clone https://github.com/katekii/KikoFlu.git
cd KikoFlu
flutter pub get
```

### Build Commands

| Platform | Command |
|----------|---------|
| Android  | `flutter build apk --release --split-per-abi` |
| Windows  | `flutter build windows --release` |
| macOS    | `flutter build macos --release` |
| Linux    | `flutter build linux --release` |
| iOS      | `./build_ios_xcode.sh` |

## Credits

- **[decent-player](https://github.com/Ma145/decent-player)** — Bit-perfect USB DAC audio output via libusb (open source)
- **[Kikoeru](https://github.com/Number178/kikoeru-express)** — Self-hosted backend server
- **[asmr.one](https://www.asmr.one)** — Online service
- **[whisper.cpp](https://github.com/ggml-org/whisper.cpp)** & **[OpenAI Whisper](https://github.com/openai/whisper)** — On-device speech recognition for local subtitles (MIT)
- **[KikoFlu Edge](https://github.com/Rikunss/KikoFlu)** — Upstream this fork is built on

### Contributors

- **Meteor-Sage** — Original author & lead developer
- **Rikunss** — KikoFlu Edge maintainer
- **pa-jesusf** — Earlier fork this work started from
- **katekii** — Maintainer of this fork (listening interface, sources, local subtitles, content filter)
- Plus everyone in the [contributors graph](https://github.com/katekii/KikoFlu/graphs/contributors)

## License

[GPL-3.0 License](LICENSE)

## Contact

- **Issues**: [GitHub Issues](https://github.com/katekii/KikoFlu/issues)
- **Upstream community**: [KikoFlu Edge Telegram](https://t.me/+_hM6nLD2VPM2NTRl)
