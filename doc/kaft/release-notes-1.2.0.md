The first official version of Kaft for Kindle, Kobo, PocketBook, reMarkable, Cervantes, Bookeen, Android and Linux. The Mac apps follow a little later. Do you have a Metalio E-Ink 4 Plus, an Xteink X4 Pro or another reader? [Find your reader here](https://github.com/maxvoltar/kaft#downloads).

**Of the devices on this page, we use Kaft every day on one: a Kindle Paperwhite (12th generation).** Nobody has tried it on the others yet, so if you do, you're the first. **[Please help us test it](https://github.com/maxvoltar/kaft-koreader/blob/main/doc/kaft/testing.md)**: that page has the install steps, how to go back to KOReader, and what to look for.

### New since alpha 2

**Library**

- Books of the same series stand together as a stack of covers. Tap it to see the whole series in order. Kaft reads the series from the book, or from titles like "Dawn (Stars Book 2)".
- Hold a book to add it to a series or take it out. Inside a series, each title starts with its number.
- Change a book's title or its number in the series under Book details. Kaft only changes what it shows, not the file.

**Reading**

- When you finish a book, a new screen shows the next books in the same folder. The finished book moves to Finished by itself.
- Looking up a word opens a calm full-screen page, set in the font, size, spacing and margins of your book. Dictionaries have a simpler download list.
- Tap a clipping to add a note, edit it or delete it.
- The reader menu now has the same parts on every reader: spacing and layout, page turning, status bar, bookmarks and clippings.
- Choose what turns the page: taps, swipes, both or neither. Pages can also turn by themselves.
- Font size is in real points, so a number is the same size on every Kaft reader. Open books keep their size.
- The status bar shows your progress as page numbers or as a percentage, for the chapter or the whole book. Its title can be the book, the chapter, or both.
- Focus reading shows the first part of each word in bold to guide your eyes. Turn it on under Font.
- You can take a screenshot or show the page as a QR code from the reader menu. Screenshots go to the screenshots folder next to your books.
- Holding a word shows three choices: Look up, Add clipping and Add bookmark.
- Go to % uses the number keys in landscape too.
- A folded page corner marks a bookmarked page.

**Sleep screen**

- A clock can fill the sleep screen, plain or cut out of your book's cover. It updates every minute and uses a little more battery. Kindle and Kobo only, and not tried on a Kobo yet.
- Book covers can be tiled: the whole cover stays visible, and mirrored copies fill the space at the edges. Fill and Fit are still there.

**Faster and calmer on Kindle**

- Newer Kindles, such as the Paperwhite 12, no longer flash when you turn pages, open menus or go back to the library.
- Menus open faster, and Kaft starts and exits faster.

**The interface**

- The newest version of Allo, Kaft's typeface, for the interface and for books.
- Pick another font for the interface, or make its text heavier, under Settings > Display > UI font.
- Settings > System > Check for updates now downloads and installs the newest Kaft, on Kindle, Kobo, PocketBook, reMarkable, Cervantes and Bookeen. On alpha 1 or 2, install 1.2.0 by hand once; after that, updates come through Settings.
- Pick your time zone under Settings > System > Clock, and the time stays right.
- Use up to four keyboard layouts.
- Settings > System has new choices for hidden files and file extensions, and an About page with your version.
- Wi-Fi, progress sync, online book catalogs (OPDS), choosing a folder and typing a name have their own Kaft screens.
- Progress sync can send your place in the book when the reader goes to sleep. Turn on Sync on sleep in Settings > Progress sync.
- New defaults for a fresh install: tap or swipe to turn the page, a new status bar, and text alignment that follows the book. If you already chose something else, it stays.
- The last old pop-ups now look like the rest of Kaft, and settings work the same way on every reader.
- Sheets dim the page behind them with fine dots instead of gray. With inverted colors, the page behind gets darker instead of lighter.
- Swipe down from the top of any screen for the control panel, and up from the bottom to go back to the library.
- Waiting messages are shorter and clearer.
- The Wi-Fi icon shows how strong the signal is, and the network list has a lock on networks that need a password.
- If Wi-Fi was off, Kaft turns it off again after an update check, a sync or a download.
- The battery icon shows charging as soon as you plug in the cable.
- Gone, because they didn't help anyone read: Settings > Search, Search in book, the Highlights settings, "Always refresh pages with images", Collections and Bookmark browser in the Library settings, and Translate, QR code, Add note and Search when you hold a word. You can still add a note by tapping a clipping.

### Which file do I need?

The [README](https://github.com/maxvoltar/kaft-koreader#download) lists every device with its file, and has the install steps.

### Good to know

- You need a touchscreen. There is no file for Kindles with only buttons.
- Kaft is built on KOReader and is installed over it. Your settings and reading positions are kept, and some defaults change to Kaft's. Copy your `koreader` folder somewhere safe first, so you can go back.
- Progress sync uses KOReader's own server unless you choose another. That server has been down on and off since August. If signing in fails, set Sync server URL in Settings > Progress sync to `https://sync.crosspointreader.com` and sign up there.
- On Android, remove KOReader before you install Kaft. An earlier Kaft alpha can stay: 1.2.0 installs over it.
- The app is still called KOReader in your list of apps on Android, Mac and Linux. Inside, it is Kaft.
- Kaft's own screens are in English only.
- Found a problem? [Open an issue here](https://github.com/maxvoltar/kaft/issues/new/choose). Please don't report Kaft problems to the KOReader project.

For developers: based on KOReader's development version of 18 December 2026. Licensed under the AGPL v3, like KOReader.
