# Changelog

User-facing changes to Oxytone. Internal work — refactors, formatting, lint and
comment passes, dependency bumps — is left out unless it changed what a reader
sees.

Dated by commit; the project has no versioned releases, so entries are grouped
by the day the work landed.

## 2026-12-15

### Added

- Dark mode, following the system unless pinned to light or dark under theme in the settings menu.
- Each case's colour can be changed with a picker beside it in the settings menu, under the colors setting, and reset to the defaults.

### Removed

- The analysis setting, which marked the selected word's head, the bounds of its dependencies and a verb's complements.

### Fixed

- The lsj.gr link under an LSJ definition works again; it was always greyed out.

### Changed

- Verbs in bold and colouring by case start out off.
- The breathings setting is called "smooth breathings", without a description.
- The app downloads 768 KB of fonts for offline use instead of 1.8 MB, leaving out the Cyrillic and Vietnamese subsets and the older woff format.
- The flashcards button opens a menu that stays open while you click words, listing the deck as it grows, with export and clear buttons. Closing it discards the deck, and clearing it now also removes the highlight from the words.
- The display and settings menus are one, named settings, with the offline dictionary below the display settings.

### Removed

- The ask popover and its LLM settings: selecting Greek no longer offers to translate it or answer questions about it. An API key saved in the browser is deleted on the next visit.

## 2026-12-12

### Added

- The display menu has a setting for justified prose and one for the typeface of
  the text, Alegreya serif or sans. Translations have the menu too, with just
  these two settings.

### Changed

- Translations and page lists of more than three entries start out collapsed at
  the top of the read page.

### Fixed

- Translations of works divided into books no longer fail when opened without a
  page, as the links from the read page do.

## 2026-08-20

### Added

- A progress bar across the top of the page while a new one loads. Herodotus
  Book 1 is 5 MB and takes several seconds, and the load is awaited before the
  page swaps, so a click used to leave the old text sitting there with no sign
  the app had heard it.

## 2026-08-19

### Added

- The read page steps to the next and previous page from the text itself, so
  finishing a book no longer means going back to the page list.
- An About footer credits every dataset Oxytone reads from — GLAUx, the LSJ,
  Perseus, Wiktionary — each linked to its own license, since all of them permit
  reuse only with attribution.
- The code is licensed under **AGPL-3.0**, and the footer links the source as
  section 13 requires. The repo previously had no LICENSE, which left it all
  rights reserved by default.

### Fixed

- Page labels compare as strings rather than numbers, fixing navigation for
  works whose labels are not numeric (`praef`, `priora`, `17/18`).
- The hero image reserves its space before it decodes, so the homepage no longer
  shifts down on load. Its bytes were halved.

## 2026-08-18

### Added

- A work with several English translations lists them all, each named
  "Translator (year)", instead of a single unlabelled link. 127 of 634 works
  have between two and five.
- The read header has an explicit structure: author, title, labelled navigation
  lists, and a rule separating them from the text.

### Changed

- The ask popover opens on the Greek text only, not anywhere in the treebank.
- Rendered pages are cached instead of the tree they render from, and words are
  plain `<span class="w">` elements rather than one component each — a smaller,
  faster-parsing response.

### Fixed

- A translation's date no longer carries an uncertainty mark.

## 2026-08-16

### Added

- **English translations.** `/read/` pages link to the matching Perseus English
  translation, which gets its own styling and navigation. 770 editions cover 634
  works; they are fetched separately (`just translations`) rather than shipped in
  `corpus.zip`, being 118 MB against a 5 MB archive.
- Every verb renders bold — participles and infinitives included, where they were
  previously a medium weight that barely separated from body text at reading
  size.
- Editorial notes in the TEI surface as popovers.

### Fixed

- Undivided verse translations no longer cite their own URN.
- Archaic Greek letters fall back to Cardo, so they render instead of showing as
  missing glyphs.

## 2026-08-08

### Changed

- `corpus.zip` ships the treebank, so a fresh clone no longer has to rebuild it.

## 2026-08-05

### Added

- On mobile, the definition panel is a bottom sheet — animated, and scrolled to
  keep the tapped word visible. The translation popover behaves the same way.
- A skeleton placeholder shows while a definition loads or a translation streams,
  delayed 150 ms so brief loads do not flicker.

### Changed

- The morphology bar sits above the definition pane.
- Toolbar buttons are evened out on mobile.

### Fixed

- Display settings persist again, and two more (`verbs`, `colors`) that had never
  been written to `localStorage` now are. A `bits-ui` 2 upgrade had silently
  stopped the writes: the toggles worked, but nothing was saved.
- Pages are no longer empty for labels containing a slash, so
  `/read/tlg0081/tlg001/17/18` resolves.

## 2026-08-04

### Added

- **Pagination for large texts by whatever division they carry.** Only texts
  divided into books used to paginate, so Aesop (by fable), Dio Chrysostom (by
  oration) and the Psalms each rendered as a single document — Aesop's Fables ran
  to 48,460 words and 11.8 MB in one page. This took the unpaginated works over
  25k tokens from 41 down to 2.
- Texts with hundreds of pages get a compressed page list: at 359 fables the nav
  had repeated "Fable" 359 times and pushed the text 2,641px down the page; it is
  now a dense grid of numerals starting 566px down. Lists of two dozen or fewer
  keep the word, so Homer still reads "Book 1 (Α)".

### Changed

- The treebank is server-rendered rather than streamed. The first paint used to
  read "Loading …" while the text arrived in a second round-trip; it now arrives
  readable, for about 75 ms of TTFB.
- Page labels sort naturally, and pagination happens only on structural
  divisions — not on editorial ones (Stephanus, Bekker, Jebb) that only make
  sense for a text with no structure of its own.

### Fixed

- Work URNs are no longer truncated to 14 characters.
- Hash anchors stop clearing themselves on click.
- LSJ definition rendering cleaned up.

## 2026-08-03

### Changed

- The ask popover appears only when an LLM is configured.
- The analysis note is inline, and the caveat appears only on auto-annotated
  texts.

## 2026-08-01

### Added

- **Ask and translate any passage.** Selecting Greek opens a popover that
  translates it or answers questions about it, streaming the response. The
  selection expands to whole sentences so a partial one still yields a
  grammatically complete passage, and the accented form is sent even when the
  breathings toggle has rewritten what is displayed. Only surface Greek reaches
  the model — supplying the parse would bias it toward that reading.
- **Bring-your-own-key LLM support.** Calls go from the browser straight to the
  provider; the key lives in `localStorage` and never touches the server. No
  accounts.
- **Wiktionary as a second definition source**, covering the 5.4k lemmas —
  largely Koine and Biblical proper nouns — that the LSJ glosses not at all.
  Entries render whether or not an LSJ entry exists.

### Changed

- The six inline display toggles are grouped under a display menu, with a
  separate settings menu for LLM configuration.
- Tooltips can wrap interactive triggers.

## 2026-07-19

### Changed

- **Anki export is served by BaseX as CSV**, replacing the FastAPI service that
  existed solely for it. The export is unchanged — Anki's own CSV import
  reproduces what genanki's Basic note type produced — and an entire language
  runtime leaves the stack.
