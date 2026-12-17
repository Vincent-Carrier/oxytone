# Architecture

A SvelteKit app on a Cloudflare Worker (`@sveltejs/adapter-cloudflare`, `cloudflare.config.ts`), which reads its data from an R2 bucket. BaseX is not deployed: it builds that data offline, and serves it in development.

| Path            | Answered by                                                                       |
| --------------- | --------------------------------------------------------------------------------- |
| `/data/*`       | `src/routes/data/[...path]/+server.ts`: the R2 bucket in production, BaseX in dev |
| everything else | SvelteKit: UI, static assets                                                      |

`/data/` holds the corpus index, the pages of the treebank, their translations and the dictionary entries, each a fragment of HTML. `just export` writes them all to `data/r2/` from BaseX (`seed/export.xq`, which documents the keys) and `just upload` syncs that to the bucket, so the data changes independently of the app: a deploy sends neither. `src/lib/api.ts` builds `/data/` URLs and fetches them with the caller's `fetch`.

## Request flow (reading a text)

1. User navigates to `/read/<author>/<work>/<page>` (a rest param, `[...urn]`).
2. `src/routes/read/[...urn]/+page.ts` fetches `/data/read/<urn>` as text.
3. In production that is the file `read/<urn>.html` in R2. In development it is BaseX `webapp/read.xqm` (`r:get-page`), which resolves the normalized treebank (from the `normalized` DB cache, or builds it on demand via `normalize.xqm`) and runs an XSLT transform producing HTML. The R2 file is a copy of that output.
4. The page injects that HTML; each word is a `<span class="w">` carrying its
   analysis as attributes. Deliberately not a custom element — see below.

The XSLT lives in `read.xqm` as `$r:xslt`, built with the `xsm` helper module
(`repo/xsm.xqm`). It maps `<w>` → `<span class="w">` (copying all attributes),
lines to `.line` divs, chapters/sections/speakers to their containers, etc.

## Treebank markup

A rendered word carries its full morphology and dependency info as attributes:

```html
<span
	class="w"
	id="100004224"
	head="100004219"
	relation="ATR"
	sentence="1"
	lemma="ὄλλυμι"
	pos="adj."
	number="sg."
	gender="fem."
	case="acc."
	>οὐλομένην</span
>
```

`id`/`head` encode the dependency tree; `sentence` groups words; the rest is
expanded morphology (see `repo/postag.xqm` for postag → attribute expansion).

Words were `<ox-w>` custom elements until a page of 33,000 of them — a book of
Herodotus — made registering a Svelte component apiece cost about half a second
of upgrade before the text could be read. They are plain spans now: nothing
turns those attributes into properties, so `$lib/word` reads them, `$lib/treebank`
indexes them, and one delegated listener handles every click.

## Frontend components (`src/lib/`)

- `word.ts` — reads a word's attributes (lemma, morphology).
- `treebank.ts` — gathers a page's words once, for the settings that rewrite them.
- `select-word.ts` — selecting a word for the definition panel and the flashcard deck.
- `definition.svelte` — LSJ definition lookup (via `webapp/define.xqm`).
- `morphology.svelte` — displays a word's parsed morphology.
- `flashcards-menu.svelte` — a pinned menu that, while open, collects clicked words into a deck and exports it as an Anki-importable CSV.
- `settings-menu.svelte` — display settings for the text, and the offline dictionary and caches.
- `nav.svelte`, `ref.svelte`, `tooltip.svelte`, `toggle.svelte`, `button.svelte` — UI.
- `global-state.svelte.ts`, `local-storage.svelte.ts` — rune-based shared state.

`WordElement` (typed in `src/app.d.ts`) documents the attributes and methods a
word element exposes.

## Flashcards (`flashcards-menu.svelte`)

The deck is built in the browser: for each selected lemma, a row whose Front is the lemma and Back is its definition from `/data/define/`, the same HTML the sidebar shows. The rows are tab-separated, prefixed with Anki's `#`-directives (`#notetype:Basic`, `#deck:Greek Vocabulary`, `#tags column`, …) and downloaded as `greek-flashcards.csv`. Imports into Anki as Basic notes tagged `author-… work-…`. Since the definitions go through the service worker, a deck can be exported offline, with Wiktionary-only backs for lemmas not fetched before.

## Search (`webapp/search.xqm`)

Development only: production has no BaseX to query the `syntax` DB, so the route 404s there and the links to it render only under `dev`.

`/search` (`src/routes/search/`) finds a head word, optionally with one direct
dependant, by lemma, relation and morphology, over the nested trees of the
`syntax` DB (see [data-pipeline.md](data-pipeline.md)). The form submits by
navigating, so a search is its URL: `h.{field}` constrains the head, `d.{field}`
the dependant, and a bare `d` asks for a dependant with no constraints. `scope`
narrows to an author (`tlg0012`) or a work (`tlg0012/tlg001`); `from` and `to`
narrow to works dated in a range of centuries, signed like GLAUx's years (`-5` is
the fifth century BC), counting a work for every century its date range overlaps;
`manual=true` keeps manually annotated sentences only. `GET /search/vocabulary` supplies the fields,
their values and the works, so the form's options come from `repo/postag.xqm`
rather than a copy of it. `GET /search/lemmas?q=` autocompletes the lemma boxes
from the `lemmas` DB, matching an accent-free prefix (`syn:key`), most frequent
first. Latin letters are matched as transliteration (`syn:lat`): "logos" offers
λόγος, and a Latin lemma submitted without picking one searches every lemma that
reduces to it — so "eros" takes ἔρως, ἔρος and ἥρως alike. Author and work are picked in two autocompleting boxes filtered in the
browser from the vocabulary, and submitted as the one `scope`.

Every parameter is checked against that vocabulary, and the comparisons are written
out in XQuery: nothing typed is evaluated. Lemmas are NFC-normalized on the way in,
as `repo/syntax.xqm` stores them. A relation matches its suffixed variants (`OBJ`
finds `OBJ_CO`).

Unscoped searches read candidates from the attribute index on the one constraint
whose value the index counts least often, and check the rest per candidate. They
stop at 10,000 hits, reported as "10,000+", which keeps a common search under a
second — but only while every step stays lazy. The comment on `s:candidates` lists
the five constructs that silently read every match instead; any one of them turned
0.5 s into 4–13 s. A period whose works hold fewer words than the best constraint
matches is scanned instead, as a scope is: searching the archaic works for OBJ
would otherwise read through most of 2.2 million OBJs to find theirs. A rare combination of common values (an article with an
indicative dependant) still reads the whole candidate list: 3–7 s.

Each hit is its sentence in reading order with the head and dependants marked, and
links to `/read` at the page the work's pager puts the sentence on (`p:book-list`,
else the division `seed/divisions.xq` chose), anchored on its finest citation.

## Deploy

`just build` pulls, runs `pnpm build`, and restarts `paroxytone.target`
(systemd). Note: some changes need the Cloudflare cache purged or the
`normalized` DB reset (it caches rendered pages and definitions).
