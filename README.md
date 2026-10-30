# Oxytone

A web application for studying Ancient Greek texts with integrated lexical, syntactic, and morphological analysis tools.

## Project Description

Oxytone provides an interactive reading environment for Ancient Greek texts with:

- Integration with LSJ dictionary (taken from [Giuseppe Celano's Unicode version](https://github.com/gcelano/LSJ_GreekUnicode))
- Morphological analysis and highlighting of verb complements
- Flashcard generation for vocabulary learning via [Anki](https://ankiweb.net/)

Oxytone includes the full [GLAUx corpus](https://github.com/alekkeersmaekers/glaux), which contains most Ancient Greek texts. However, most of these texts have been annotated automatically through machine learning. See [Keersmaekers, Alek (2021)](https://aclanthology.org/2021.lchange-1.6/) for more details and a breakdown of annotation accuracy. GLAUx itself is based on the hard work of the people behind the Perseus and Perseids Projects, along many others.

## Project Structure

```
oxytone/
  webapp/           # BaseX RESTXQ endpoints
  repo/             # XQuery modules
  seed/             # XQuery seeding scripts
  src/              # SvelteKit frontend
  static/           # Static assets for SvelteKit
  glaux/            # GLAUx corpus files
  tei/              # TEI corpus files
  lsj/              # LSJ dictionary resources
```

## Architecture

Two services run side by side in development, tied together by a reverse proxy in production:

- **SvelteKit frontend** (port 5173 in dev, 3000 in prod) — the reading UI.
- **BaseX** (port 8080) — serves normalized treebank HTML and LSJ definitions from
  RESTXQ endpoints, and generates the Anki flashcard CSV.

See [docs/architecture.md](docs/architecture.md) and [docs/data-pipeline.md](docs/data-pipeline.md) for details.

## Requirements

Follow the installation instructions on their respective websites:

- [`basex`](https://basex.org/download/): XML database (13 or later, which needs Java 21)
- [`pnpm`](https://pnpm.io/installation): JavaScript package manager
- [`just`](https://just.systems/man/en/packages.html): Task runner
- [Saxon-HE](https://github.com/Saxonica/Saxon-HE/): XSLT processor for BaseX (this can be installed automatically with `just saxon`)

## Getting Started

### 1. Install dependencies

```bash
just install                  # pnpm install
just saxon                    # install Saxon-HE into BaseX (one time)
```

### 2. Fetch the corpus

```bash
just corpus                   # download and unzip corpus.zip (glaux/, tei/, lsj/)
```

That is everything the app reads — no separate GLAUx clone is needed.

### 3. Seed the databases

```bash
just seed                     # builds lsj, glaux, tei, index, and normalized DBs
```

The `seed` recipe runs its steps in order, and that order matters: `index` reads
the store the `lsj` step (shortdefs) leaves behind and appends the work metadata to
it. BaseX keeps a single on-disk key/value store, so both the LSJ shortdefs (keyed
by Greek lemma) and the work metadata (keyed by `tlg…` path) live together in it —
their keys never collide. Re-run the whole `seed` (or at least `lsj` then `index`)
if the store ever looks wrong; running `index` alone on an empty store drops the
shortdefs.

### 4. Configure environment variables

The frontend reads the BaseX URL from a `.env` file (gitignored). Create one for
local development:

```bash
echo 'PUBLIC_BASEX_URL=http://localhost:8080/' > .env
```

The **trailing slash is required** — the frontend's `ky` client uses this as a
`prefixUrl`, so it must join cleanly with the relative RESTXQ paths it requests.

### 5. Run the dev servers

In separate terminals:

```bash
just basex                    # BaseX HTTP server on :8080
just svelte                   # SvelteKit dev server on :5173
```

Then open http://localhost:5173.

> **Port 8080 already in use?** BaseX binds to `0.0.0.0:8080`. If another service
> (e.g. a system Apache Tomcat) holds that port, `just basex` fails with
> `Address already in use`. Stop the other service first, or change BaseX's port.

## Production

The `build` recipe pulls, builds, and restarts the systemd target. In production a
[Caddy](Caddyfile) reverse proxy routes `/basex/*` → BaseX and everything else →
SvelteKit — so the production `.env` uses that proxy prefix
(e.g. `PUBLIC_BASEX_URL=/basex/`) rather than a direct port.

## Troubleshooting

- **`pnpm dev` crashes with `Failed to parse URL` / `Invalid URL`.** The `.env`
  file is missing, so `PUBLIC_BASEX_URL` is empty. See step 4 above. Remember the
  trailing slashes.

- **Every BaseX route returns `503 Service Unavailable`** (bare Jetty error page).
  The RESTXQ web context failed to start. Check the `just basex` output for a
  `ClassNotFoundException` — an outdated `webapp/WEB-INF/web.xml` can reference
  servlet/filter classes that no longer exist in the bundled Jetty (e.g.
  `CrossOriginFilter`, the WebDAV servlet). Remove the offending entries.

- **`read`/`define` return 500 with `xslt:error … TransformerFactoryImpl could not
be instantiated`.** Saxon can't start because its `xmlresolver` dependency is
  missing from `~/.basex/lib/custom/`. Re-run `just saxon` — it installs
  `saxon-he`, `xmlresolver`, and `xmlresolver-…-data` (the resolver jars live under
  `lib/` inside the Saxon zip and are easy to miss).

- **`index` returns 500 with `Input of lookup must be map or array`**, or the index
  page is empty. The shared store is missing the work metadata (or was overwritten
  with only shortdefs). Re-seed — see the note under step 3.

See [CLAUDE.md](./CLAUDE.md) for more detailed development guidelines.

## License

The Oxytone source code is licensed under the [GNU Affero General Public License
v3.0](./LICENSE). Oxytone is a web application, and AGPL section 13 is the reason
for that choice: anyone who runs a modified version as a network service has to
offer its users the source.

The corpora are **not** covered by that license, and most are not in this
repository — `just corpus` downloads them at build time into the gitignored
`glaux/`, `tei/`, and `lsj/`. Each carries its own terms:

| Data                                           | Source                                                                  | License                                                                                                            |
| ---------------------------------------------- | ----------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------ |
| Treebank corpus                                | [GLAUx](https://github.com/alekkeersmaekers/glaux)                      | Mixed: mostly CC BY-SA, some CC BY-NC-SA, at 3.0 and 4.0. The corpus metadata records the license per source text. |
| LSJ lexicon                                    | [Celano's Unicode edition](https://github.com/gcelano/LSJ_GreekUnicode) | CC BY-NC-SA                                                                                                        |
| Greek texts and translations                   | [Perseus Digital Library](https://www.perseus.tufts.edu/)               | CC BY-SA 4.0                                                                                                       |
| Short definitions (`seed/wiktionary-defs.tsv`) | [Kaikki.org](https://kaikki.org/) extract of English Wiktionary         | CC BY-SA 4.0                                                                                                       |

`seed/wiktionary-defs.tsv` is the one dataset tracked here; it stays under CC
BY-SA 4.0 rather than the AGPL.

Because several GLAUx components and the LSJ edition are NonCommercial, a
deployment serving that data cannot be commercial. That restriction comes from
the data, not from the code license.
