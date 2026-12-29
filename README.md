# Kaft for KOReader

Kaft is an e-reader interface designed from scratch. It is one project in two parts:

- **[Kaft for CrossPoint](https://github.com/maxvoltar/kaft-crosspoint)** is firmware for small e-ink readers. This is where Kaft started, and where you can read [the thinking behind it](https://github.com/maxvoltar/kaft-crosspoint#the-thinking-behind-it).
- **Kaft for KOReader**, this repo, brings the same library, reading menu and settings to Kindle, Kobo, PocketBook and the other devices [KOReader](https://github.com/koreader/koreader) runs on. Everything underneath, from opening books to syncing, is still KOReader.

![The library, the reading menu, the spacing settings and the control panel](doc/kaft/screenshots.png)

## This is an early alpha

Expect rough edges, and back up your device first.

- It has been used on one real device: a Kindle Paperwhite (12th generation).
- The packages for other devices are built the same way, but nobody has tried them on those devices yet.
  You can help: [how to test Kaft](doc/kaft/testing.md) has the steps for Kindle and Kobo, and the way back to KOReader.
- Kaft needs a touchscreen. Readers with only buttons, such as the Kindle 4 and older, will not work.
- Kaft's own screens are in English only.

## Download

Get the package for your device from the [releases page](https://github.com/maxvoltar/kaft-koreader/releases).

| Device | Package |
|---|---|
| Kindle with firmware 5.16.3 or newer | `kindlehf` |
| Kindle Paperwhite 2 and newer, with older firmware | `kindlepw2` |
| Kindle Touch and the first Paperwhite | `kindle` |
| Kobo | `kobo`, or `kobov5` for readers on Kobo firmware 5 |
| PocketBook | `pocketbook`, or `pocketbookhf` for the Verta, Verta Color and InkPad One |
| reMarkable 1 and 2 | `remarkable` |
| reMarkable Paper Pro, Paper Pro Move and Pure | `remarkable-aarch64` |
| Cervantes | `cervantes` |
| Bookeen | `bookeen` |
| Android | `android-arm64` for most devices, `android-arm` for older ones |
| Linux | `.AppImage`, `.deb` or `.tar.xz` |
| Mac | `macos-11.0-arm64` for Apple silicon, `macos-10.15-x86_64` for Intel |

## Install

Kaft installs exactly like KOReader and goes in the same place. Follow KOReader's guide for your device, but use the Kaft package:
[Kindle](https://github.com/koreader/koreader/wiki/Installation-on-Kindle-devices) •
[Kobo](https://github.com/koreader/koreader/wiki/Installation-on-Kobo-devices) •
[PocketBook](https://github.com/koreader/koreader/wiki/Installation-on-PocketBook-devices) •
[reMarkable](https://github.com/koreader/koreader/wiki/Installation-on-reMarkable) •
[Cervantes](https://github.com/koreader/koreader/wiki/Installation-on-BQ-devices) •
[Android](https://github.com/koreader/koreader/wiki/Installation-on-Android-devices) •
[Linux](https://github.com/koreader/koreader/wiki/Installation-on-desktop-Linux) •
[Mac](https://github.com/koreader/koreader/wiki/Installation-on-MacOS)

**If you already have KOReader**, Kaft replaces it. Your settings and reading positions are kept, and some defaults change to Kaft's. Copy your `koreader` folder somewhere safe first, so you can go back. On a Mac, hold Option while you drag the new folder over the old one and choose Merge. Replace removes your settings.

**On Android**, remove KOReader before you install Kaft. Android does not accept two apps with the same id from different makers.

**On a Mac**, the app is not notarized by Apple, so macOS blocks it the first time. You can allow it under System Settings → Privacy & Security.

Settings > System > Check for updates downloads and installs the newest version on Kindle, Kobo, PocketBook, reMarkable, Cervantes and Bookeen (from Kaft 1.2.0 on). Elsewhere, install a newer package over the old one. Don't use KOReader's own updates: they would replace Kaft.

## Problems

Found a bug, or have an idea? [Open an issue](https://github.com/maxvoltar/kaft/issues/new/choose) and mention your device. A photo of the screen helps a lot.

Please don't report Kaft problems to the KOReader project. They didn't make this version.

## Credits and license

Kaft is an independent fork, not made or endorsed by the KOReader team. All the hard parts are the work of [KOReader and its contributors](https://github.com/koreader/koreader/graphs/contributors).

The code is licensed under the [AGPL v3](COPYING), like KOReader. [Allo](https://github.com/joshpuckett/allo), the font of the interface and the built-in font for books, is licensed under the [SIL Open Font License](resources/kaft/fonts/OFL.txt).

For building and developing, see KOReader's [build guide](doc/Building.md).
