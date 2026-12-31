# Try Kaft on a Kindle, Kobo or another reader

On these readers, Kaft is a new interface on top of KOReader, a free reading app. You install Kaft over KOReader, and you can go back at any time.

Tested on a Kindle Paperwhite (12th generation). Testers also use it on a Kindle Paperwhite (11th generation) and a Kobo Libra 2. We don't know of anyone who has tried the other readers on this page yet, so please tell us how it goes.

Do you have a Metalio E-Ink 4 Plus, an Xteink X4 Pro or another small reader? [Find your reader here](https://github.com/maxvoltar/kaft#downloads).

## Before you start

- **You need KOReader on your device already, and it has to open.** If you don't have it, follow [KOReader's guide for your device](https://github.com/koreader/koreader/wiki) first. On a Kindle that includes a jailbreak. Start with Kaft only once KOReader works.
- **You need a touchscreen.**
- **Make a copy to go back to.** Quit KOReader, connect the device to a computer and copy the `koreader` folder to your computer. It holds your settings. On a Kindle it is at the top level of the drive. On a Kobo it is in the hidden folder `.adds`. On a Mac, press Cmd + Shift + . (period) to see hidden folders.

## Which file

**Kindle.** Look up the firmware version in Settings > Device Options > Device Info.

| Your Kindle | File name starts with |
|---|---|
| Firmware 5.16.3 or newer | `kaft-kindlehf` |
| Older firmware, Paperwhite 2 or newer | `kaft-kindlepw2` |
| Kindle Touch, first Paperwhite | `kaft-kindle` |

**Kobo.** Look up the software version in Settings > Device information.

| Your Kobo | File name starts with |
|---|---|
| Software version starting with 4 | `kaft-kobo` |
| Software version starting with 5 | `kaft-kobov5` |

Not sure? The wrong file doesn't harm your device, but Kaft won't start. Everything else is in the [table in the README](https://github.com/maxvoltar/kaft-koreader#download).

## Install on a Kindle

1. Quit KOReader and connect the Kindle to your computer.
2. Unzip the Kaft file on your computer. Inside are the folders `koreader` and `extensions`.
3. Copy both to the top level of the Kindle, over the ones that are there. Choose to **merge**, and to replace files that exist.
   **On a Mac:** hold Option while you drag, and choose Merge. If you choose Replace, your KOReader settings are removed.
4. Eject the Kindle, unplug it, and start KOReader the way you always do. Kaft opens instead.

## Install on a Kobo

1. Quit KOReader and connect the Kobo to your computer.
2. Unzip the Kaft file on your computer. Inside is the folder `koreader`.
3. Copy it into `.adds`, over the one that is there. Choose to **merge**, and to replace files that exist. On a Mac, see the note above.
4. Eject the Kobo, unplug it, and start KOReader the way you always do. Kaft opens instead.

## Go back to KOReader

1. Quit Kaft (Settings > Exit Kaft) and connect the device to your computer.
2. Delete the `koreader` folder from the device.
3. Copy your saved `koreader` folder back to the same place.
4. Eject, unplug and start KOReader.

Your books and reading positions stay where they are, because they are stored next to the books.

On Android, PocketBook and reMarkable, install Kaft the way KOReader's guide describes. On Android, uninstall KOReader first, and uninstall Kaft before you go back.

## What helps us most

Use it to read for a few days. If you have half an hour, try these:

- Start Kaft, open a book, turn some pages, and put the reader to sleep and wake it up.
- Swipe down from the top for the control panel, and up from the bottom to go back to the library.
- Tap the top of a page for the reader menu. Change the font, the size and the spacing.
- Hold a word to look it up or save a clipping.
- Turn the screen to landscape.
- Turn Wi-Fi on and off.
- With page buttons: try Settings > Controls > Button mapping. Do the names match your buttons?
- Try the Clock sleep screen overnight, and see how much battery it used.
- Tell us if anything looks too small, too large or cut off. We have not seen it on your screen.

## If progress sync doesn't work

Progress sync uses KOReader's own server unless you choose another, and that server has been down on and off since August 2026. If signing in fails, go to Settings > Progress sync, set Server to CrossPoint Sync, and create an account there. Kaft on small readers uses that server too.

## Report a problem

[Open an issue](https://github.com/maxvoltar/kaft/issues/new/choose) and mention:

- your device and its firmware version;
- the Kaft version, next to System in Settings;
- what you did and what you saw. A photo of the screen helps a lot.

If Kaft closed by itself or didn't start, add the file `crash.log` from the `koreader` folder. It can contain book titles and folder names, so have a look first. Issues are public.

Please don't report Kaft problems to the KOReader project. They didn't make this version. "It works fine on my device" is useful to us too.
