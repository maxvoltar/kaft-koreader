# Kaft 1.2.3

For Kindle, Kobo, PocketBook, reMarkable, Cervantes, Bookeen, Android and Linux. Copy books to a Kindle without leaving Kaft, and no more missing screen parts on Kobo. There was no 1.2.2 for these readers, so this is everything since 1.2.1. Do you have a Metalio E-Ink 4 Plus, an Xteink X4 Pro or another reader? [Find your reader here](https://github.com/maxvoltar/kaft#downloads).

**Already on 1.2.0 or 1.2.1?** Go to Settings > System > Check for updates. On Android and Linux, install the new file over the old one.

### New

- **USB drive on Kindle.** Tap + in the Library, then USB drive, and connect the cable. A drive called "Kaft" shows up on your computer. Copy your books to it and eject it, and they're in your Library. You can also copy a Kaft update to it, as the .zip file, and Kaft offers to install it.

### Better

- **Settings are in a new order.** Your books come first, then connections, then the reader itself. It's the same order on every reader.
- **Texts are clearer** across Kaft. Some settings have a new name, such as "Match books by" for Document matching.
- Check for updates turns Wi-Fi on without asking first. If Wi-Fi was off, it goes off again afterwards.
- While an update downloads, you see its size in megabytes, such as "1.25 / 28.42 MB".
- The list of Scale sizes shows which one is the default.
- On Kobo, the menus say "USB drive", like the screens.

### Fixed

- On Kobo, parts of a screen no longer stay empty.
- On Kobo, the screen is no longer drawn sideways after you turn the reader.
- When you select a word near the side of the page, the handles point at the word again.
- The book covers in Unread and Finished no longer have extra space above them.

### Good to know

- **Tested on a Kindle Paperwhite (12th generation).** USB drive on Kindle has only been tried on that one. Testers also use Kaft on a Kobo Libra 2, where the two Kobo fixes were tried. We don't know of anyone who has tried it on the other readers on this page yet, so please tell us how it goes.
- Do you sync with a small reader, such as the Metalio E-Ink 4 Plus or Xteink X4 Pro? With 1.2.1 or newer on that reader, both recognize a book by its content. If you changed Match books by, set it back to File contents.
- First time with Kaft? The [README](https://github.com/maxvoltar/kaft-koreader#download) lists the file for every device, and [How to test Kaft](https://github.com/maxvoltar/kaft-koreader/blob/main/doc/kaft/testing.md) has the install steps and the way back to KOReader. Coming from 1.2.0? Read [what changed in 1.2.1](https://github.com/maxvoltar/kaft-koreader/releases/tag/1.2.1) too.
- Found a problem? [Open an issue here](https://github.com/maxvoltar/kaft/issues/new/choose). Please don't report Kaft problems to the KOReader project.

For developers: based on KOReader's development version of 18 December 2026. Licensed under the AGPL v3, like KOReader.
