# Kaft

Kaft is a calm interface for e-readers, designed from scratch. Your books are the home screen, and what doesn't help you read is left out.

This page is for Kindle, Kobo, PocketBook, reMarkable, Android and the other devices in the table below. Do you have a Metalio E-Ink 4 Plus, an Xteink X4 Pro or another small reader? [Find your reader and its download here](https://github.com/maxvoltar/kaft#downloads). It's the same Kaft.

Curious why Kaft looks and works the way it does? Read [the thinking behind it](https://github.com/maxvoltar/kaft-crosspoint#the-thinking-behind-it).

![The library, the reading menu, the spacing settings and the control panel](doc/kaft/screenshots.png)

## Before you start

Back up your device first.

- Of the devices on this page, we use Kaft every day on one: a Kindle Paperwhite (12th generation).
- The files for the other devices are made the same way, but nobody has tried them on those devices yet.
  You can help: [how to test Kaft](doc/kaft/testing.md) has the steps for Kindle and Kobo, and the way back to KOReader.
- Kaft needs a touchscreen. Readers with only buttons, such as the Kindle 4 and older, will not work.
- Kaft's own screens are in English only.

## Download

Get the file for your device from the [releases page](https://github.com/maxvoltar/kaft-koreader/releases). Its name starts with `kaft-` and the word in this table.

| Device | File |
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
| Linux | `linux`, as `.AppImage`, `.deb` or `.tar.xz` |
| Mac | `macos-11.0-arm64` for Apple silicon, `macos-10.15-x86_64` for Intel. The Mac apps of 1.2.0 follow a little later |

## Install

On these devices, Kaft is built on [KOReader](https://github.com/koreader/koreader) and is installed in the same way, in the same place. On a Kindle or Kobo, [follow our steps](doc/kaft/testing.md). On other devices, follow KOReader's guide, but use the Kaft file:
[Kindle](https://github.com/koreader/koreader/wiki/Installation-on-Kindle-devices) •
[Kobo](https://github.com/koreader/koreader/wiki/Installation-on-Kobo-devices) •
[PocketBook](https://github.com/koreader/koreader/wiki/Installation-on-PocketBook-devices) •
[reMarkable](https://github.com/koreader/koreader/wiki/Installation-on-reMarkable) •
[Cervantes](https://github.com/koreader/koreader/wiki/Installation-on-BQ-devices) •
[Android](https://github.com/koreader/koreader/wiki/Installation-on-Android-devices) •
[Linux](https://github.com/koreader/koreader/wiki/Installation-on-desktop-Linux) •
[Mac](https://github.com/koreader/koreader/wiki/Installation-on-MacOS)

**If you already have KOReader**, Kaft replaces it. Your settings and reading positions are kept, and some defaults change to Kaft's. Copy your `koreader` folder somewhere safe first, so you can go back. On a Mac, hold Option while you drag the new folder over the old one and choose Merge. Replace removes your settings.

**On Android**, remove KOReader before you install Kaft. Android sees them as the same app from two different makers, and doesn't accept that.

**On a Mac**, the app hasn't been checked by Apple, so it is blocked the first time. You can allow it under System Settings → Privacy & Security.

Settings > System > Check for updates downloads and installs the newest version on Kindle, Kobo, PocketBook, reMarkable, Cervantes and Bookeen (from Kaft 1.2.0 on). On other devices, install the newer file over the old one. Don't use KOReader's own updates: they would replace Kaft.

## Problems

Found a bug, or have an idea? [Open an issue](https://github.com/maxvoltar/kaft/issues/new/choose) and mention your device. A photo of the screen helps a lot.

Please don't report Kaft problems to the KOReader project. They didn't make this version.

## Credits and license

This version of Kaft is a fork of KOReader: Kaft is what you see and touch, and everything underneath, from opening books to syncing, is still KOReader. It is independent, not made or endorsed by the KOReader team. All the hard parts are the work of [KOReader and its contributors](https://github.com/koreader/koreader/graphs/contributors).

The code is licensed under the [AGPL v3](COPYING), like KOReader. [Allo](https://github.com/joshpuckett/allo), the font of the interface and the built-in font for books, is licensed under the [SIL Open Font License](resources/kaft/fonts/OFL.txt).

For building and developing, see KOReader's [build guide](doc/Building.md).
