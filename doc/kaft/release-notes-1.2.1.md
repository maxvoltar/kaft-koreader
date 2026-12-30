A small update for Kindle, Kobo, PocketBook, reMarkable, Cervantes, Bookeen, Android and Linux. It adds side swipes for the light and improves several things the first testers ran into. Do you have a Metalio E-Ink 4 Plus, an Xteink X4 Pro or another reader? [Find your reader here](https://github.com/maxvoltar/kaft#downloads).

**Already on 1.2.0?** Go to Settings > System > Check for updates. On Android and Linux, install the new file over the old one.

### New

- **Side swipes.** In a book, slide a finger up or down along the left side for brightness, or along the right side for warmth. When auto warmth is on, the right side does nothing. To turn it off, go to Side swipes under Advanced settings in the reader menu.
- **Start screens in Kaft's own design** on Kindle and Kobo, also while an update installs. We've only tried them on a Kindle. You see the new install screen from the next update on.
- **USB drive screens on Kobo** in Kaft's own design, in plain words. The one you see while connected reminds you to eject the drive before you unplug the cable. We haven't tried these on a real Kobo yet.

### Better

- While a book opens, Kaft says so at the top, with a percentage when it takes a while. The short bar in the corner is gone.
- On a new install, the sleep screen shows your book's cover, filling the whole screen. If you already use Kaft, nothing changes.
- When you add a catalog server, Kaft says that it is saved after each thing you fill in.
- Messages about downloading from a catalog show the book's title instead of a long file path.
- When a catalog refuses a download, Kaft tells you that your account may not be allowed to download.
- When Kaft needs Wi-Fi only for a moment, it asks "Temporarily turn on Wi-Fi?".
- Descriptions of settings use the full width, under the switch.

### Fixed

- Short messages at the bottom of the screen had two lines above them. Now there is one.

### Good to know

- **Tested on a Kindle Paperwhite (12th generation).** Testers also use Kaft on a Kobo Libra 2. We don't know of anyone who has tried it on the other readers on this page yet, so please tell us how it goes.
- On a Kobo Libra 2, parts of a screen sometimes don't appear. [We're still looking for the cause](https://github.com/maxvoltar/kaft/issues/2). Do you see it too? Please tell us there.
- Do you sync with a small reader, such as the Metalio E-Ink 4 Plus or Xteink X4 Pro? With 1.2.1 on that reader, both recognize a book by its content. If you set Document matching to Filename, put it back on Binary.
- There is no Mac app anymore.
- First time with Kaft? The [README](https://github.com/maxvoltar/kaft-koreader#download) lists the file for every device, and [How to test Kaft](https://github.com/maxvoltar/kaft-koreader/blob/main/doc/kaft/testing.md) has the install steps and the way back to KOReader. [Everything that came with 1.2.0](https://github.com/maxvoltar/kaft-koreader/releases/tag/1.2.0) is on its own page.
- Found a problem? [Open an issue here](https://github.com/maxvoltar/kaft/issues/new/choose). Please don't report Kaft problems to the KOReader project.

For developers: based on KOReader's development version of 18 December 2026. Licensed under the AGPL v3, like KOReader.
