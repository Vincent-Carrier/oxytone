// The Wiktionary dictionary, held in the browser so definitions work offline.
//
// LSJ stays on the server — it is hundreds of megabytes and only BaseX can
// answer a lookup against it. Wiktionary is the opposite case: seed/wiktionary-defs.tsv
// is 1.9 MB of flat TSV (~658 KB gzipped over the wire, ~1.7 MB stored), and it
// covers 20,340 lemmas — 85% of the distinct lemmas on a page of the Iliad. One
// download buys every word in the corpus, permanently, rather than only the ones
// already looked up.
//
// This module is imported by both the page and the service worker, so it holds
// no runes and touches no DOM: IndexedDB and string building only.

// Bumped when the TSV changes, to re-populate a store built from older data.
// Not the file's content hash — the URL is fixed (see the wiktionary plugin in
// vite.config.ts) precisely so the cached copy is invalidated by this instead.
const VERSION = 6
const DB_NAME = 'oxytone'
const STORE = 'wiktionary'
const COGNATES = 'cognates'
const META = 'meta'
const TSV_URL = '/wiktionary-defs.tsv'
const COGNATES_URL = '/wiktionary-cognates.tsv'

export type Sense = { pos: string; def: string }
type Entry = { lemma: string; senses: Sense[] }

// A cognate in one of the two families worth showing a classicist: attested
// Germanic and Romance. `gloss` is often absent upstream.
export type Cognate = { lang: string; form: string; gloss: string }
// `root` is the proto-form the cognates descend from ("PIE *ḱwṓ “dog”"), which
// is what makes them a list rather than a pile of foreign words.
// `formation` is the word's own parts ("ἐμ- (em-) + ποιέω (poiéō)") — the half of
// etymology that pays off without any comparative knowledge, since it resolves a
// strange compound into words the reader may already have.
export type Cognates = { root: string; cognates: Cognate[]; formation: string }
type CognateEntry = { lemma: string } & Cognates

// Both stores live in one database so a single `clear` empties everything the
// offline features own, and one version bump migrates both.
function open(): Promise<IDBDatabase> {
	return new Promise((resolve, reject) => {
		const req = indexedDB.open(DB_NAME, 2)
		req.onupgradeneeded = () => {
			const db = req.result
			if (!db.objectStoreNames.contains(STORE))
				db.createObjectStore(STORE, { keyPath: 'lemma' })
			if (!db.objectStoreNames.contains(COGNATES))
				db.createObjectStore(COGNATES, { keyPath: 'lemma' })
			if (!db.objectStoreNames.contains(META)) db.createObjectStore(META)
		}
		req.onsuccess = () => resolve(req.result)
		req.onerror = () => reject(req.error)
	})
}

function promisify<T>(req: IDBRequest<T>): Promise<T> {
	return new Promise((resolve, reject) => {
		req.onsuccess = () => resolve(req.result)
		req.onerror = () => reject(req.error)
	})
}

// One sense list for a lemma, or undefined if Wiktionary has no entry for it.
// The Wiktionary key is exact — unlike LSJ, which prefix-matches homographs
// (λόγος, λόγος2) — so this is a plain keyed lookup with no normalization.
// See the comment above def:definition-html in webapp/define.xqm.
export async function lookup(lemma: string): Promise<Sense[] | undefined> {
	const db = await open()
	try {
		const store = db.transaction(STORE, 'readonly').objectStore(STORE)
		const entry = await promisify<Entry | undefined>(store.get(lemma))
		return entry?.senses
	} finally {
		db.close()
	}
}

export async function status(): Promise<{
	entries: number
	cognates: number
	version: number | undefined
}> {
	const db = await open()
	try {
		const tx = db.transaction([STORE, COGNATES, META], 'readonly')
		const [entries, cognates, version] = await Promise.all([
			promisify(tx.objectStore(STORE).count()),
			promisify(tx.objectStore(COGNATES).count()),
			promisify<number | undefined>(tx.objectStore(META).get('version'))
		])
		return { entries, cognates, version }
	} finally {
		db.close()
	}
}

// Downloads and stores the dictionary, unless an up-to-date copy is already
// there. Safe to call on every page load.
//
// Parsed as a stream rather than with response.text(): the whole file as one
// string plus the parsed objects is several megabytes held at once, which is
// the difference between fine and an out-of-memory kill on a cheap phone.
// Rows are written in batches, so a dropped connection leaves a partial store
// that the version marker (written only at the end) correctly treats as absent.
export async function populate(signal?: AbortSignal): Promise<number> {
	const state = await status()
	const current = state.version === VERSION
	// Each file is skipped on its own. They are downloaded together but their
	// stores can diverge: a schema bump that adds a store leaves the older one
	// populated and the new one empty, and re-fetching 1.9 MB of definitions
	// already in hand to collect 190 KB of etymology would be pure waste.
	const haveDefs = current && state.entries > 0
	const haveCognates = current && state.cognates > 0
	if (haveDefs && haveCognates) return state.entries

	if (haveDefs) {
		const db = await open()
		try {
			await populateCognates(db, signal)
			await stamp(db)
			return state.entries
		} finally {
			db.close()
		}
	}

	const res = await fetch(TSV_URL, { signal })
	if (!res.ok || !res.body) throw new Error(`dictionary: ${res.status}`)

	const db = await open()
	try {
		await clearStore(db, STORE)
		const { push, flush, written } = batcher<Entry>(db, STORE)
		// Senses for one lemma arrive on consecutive rows, so they accumulate here
		// and flush when the lemma changes.
		let current: Entry | undefined

		let first = true
		for await (const line of lines(res.body, signal)) {
			// The header row: lemma \t pos \t def
			if (first) {
				first = false
				if (line.startsWith('lemma\t')) continue
			}
			const tab = line.indexOf('\t')
			if (tab < 0) continue
			const lemma = line.slice(0, tab)
			const rest = line.slice(tab + 1)
			const tab2 = rest.indexOf('\t')
			if (tab2 < 0) continue
			const sense = { pos: rest.slice(0, tab2), def: rest.slice(tab2 + 1) }

			if (current && current.lemma === lemma) {
				current.senses.push(sense)
			} else {
				if (current) await push(current)
				current = { lemma, senses: [sense] }
			}
		}
		if (current) await push(current)
		await flush()

		// Cognates are a separate, smaller file with its own coverage, but one
		// download step: a reader who has the dictionary should have both, and
		// failing here must not cost them the definitions already written.
		await populateCognates(db, signal).catch(() => {})

		await stamp(db)
		return written()
	} finally {
		db.close()
	}
}

// Written last, so an interrupted download leaves a store the next run treats as
// absent rather than complete.
async function stamp(db: IDBDatabase) {
	const tx = db.transaction(META, 'readwrite')
	tx.objectStore(META).put(VERSION, 'version')
	await new Promise<void>((resolve, reject) => {
		tx.oncomplete = () => resolve()
		tx.onerror = () => reject(tx.error)
	})
}

// Empties a store before it is re-imported. put() overwrites a row whose key is
// still present but leaves behind any lemma the new file has dropped — after a
// filter change those stale rows are exactly the ones meant to disappear.
async function clearStore(db: IDBDatabase, store: string) {
	const tx = db.transaction(store, 'readwrite')
	tx.objectStore(store).clear()
	await new Promise<void>((resolve, reject) => {
		tx.oncomplete = () => resolve()
		tx.onerror = () => reject(tx.error)
	})
}

// Batched writes into one store. A transaction per row would spend the whole
// import in transaction overhead; a single transaction for 20,000 rows holds
// them all in memory before committing.
function batcher<T>(db: IDBDatabase, store: string, size = 1000) {
	let batch: T[] = []
	let count = 0

	const flush = async () => {
		if (!batch.length) return
		const rows = batch
		batch = []
		const tx = db.transaction(store, 'readwrite')
		const os = tx.objectStore(store)
		for (const row of rows) os.put(row)
		await new Promise<void>((resolve, reject) => {
			tx.oncomplete = () => resolve()
			tx.onerror = () => reject(tx.error)
		})
		count += rows.length
	}

	return {
		flush,
		written: () => count,
		push: async (row: T) => {
			batch.push(row)
			if (batch.length >= size) await flush()
		}
	}
}

// The cognate file: one row per lemma, so no accumulation across rows.
async function populateCognates(db: IDBDatabase, signal?: AbortSignal) {
	const res = await fetch(COGNATES_URL, { signal })
	if (!res.ok || !res.body) throw new Error(`cognates: ${res.status}`)

	await clearStore(db, COGNATES)
	const { push, flush } = batcher<CognateEntry>(db, COGNATES)
	let first = true
	for await (const line of lines(res.body, signal)) {
		// The header row: lemma \t root \t cognates \t formation
		if (first) {
			first = false
			if (line.startsWith('lemma\t')) continue
		}
		const [lemma, root, packed, formation] = line.split('\t')
		if (!lemma) continue
		// Each cognate is lang/form/gloss; the fields are always present, though
		// the gloss is often empty upstream.
		const cognates: Cognate[] = (packed ?? '')
			.split(/\s*\|\s*/)
			.filter(Boolean)
			.map(c => {
				const [lang, form, gloss] = c.split('/')
				return { lang: lang ?? '', form: form ?? '', gloss: gloss ?? '' }
			})
			.filter(c => c.lang && c.form)
		if (!root && !cognates.length && !formation) continue
		await push({ lemma, root: root ?? '', cognates, formation: formation ?? '' })
	}
	await flush()
}

// The etymology for a lemma — its formation, proto-form, and cognates — or
// undefined if it has none of the three. Separate from lookup() because coverage
// differs: a lemma can have a gloss and no etymology, or the reverse. The fields
// are independent too; most lemmas that have a formation have no cognates.
export async function cognatesFor(lemma: string): Promise<Cognates | undefined> {
	const db = await open()
	try {
		if (!db.objectStoreNames.contains(COGNATES)) return undefined
		const store = db.transaction(COGNATES, 'readonly').objectStore(COGNATES)
		const entry = await promisify<CognateEntry | undefined>(store.get(lemma))
		if (!entry) return undefined
		// An older store predates the formation column, so the field can be absent
		// on a row this build otherwise reads fine.
		const formation = entry.formation ?? ''
		return entry.root || entry.cognates.length || formation
			? { root: entry.root, cognates: entry.cognates, formation }
			: undefined
	} finally {
		db.close()
	}
}

// Splits a byte stream into lines without ever holding more than one chunk plus
// the current partial line.
async function* lines(body: ReadableStream<Uint8Array<ArrayBuffer>>, signal?: AbortSignal) {
	const reader = body.pipeThrough(new TextDecoderStream()).getReader()
	let buf = ''
	try {
		for (;;) {
			signal?.throwIfAborted()
			const { done, value } = await reader.read()
			if (done) break
			buf += value
			let nl: number
			while ((nl = buf.indexOf('\n')) >= 0) {
				const line = buf.slice(0, nl)
				buf = buf.slice(nl + 1)
				if (line) yield line
			}
		}
		if (buf) yield buf
	} finally {
		reader.releaseLock()
	}
}

export async function clear(): Promise<void> {
	const db = await open()
	try {
		const tx = db.transaction([STORE, COGNATES, META], 'readwrite')
		tx.objectStore(STORE).clear()
		tx.objectStore(COGNATES).clear()
		tx.objectStore(META).clear()
		await new Promise<void>((resolve, reject) => {
			tx.oncomplete = () => resolve()
			tx.onerror = () => reject(tx.error)
		})
	} finally {
		db.close()
	}
}

const escapes: Record<string, string> = {
	'&': '&amp;',
	'<': '&lt;',
	'>': '&gt;',
	'"': '&quot;'
}

function escape(s: string) {
	return s.replace(/[&<>"]/g, c => escapes[c])
}

// Rebuilds the markup that webapp/define.xqm serves for the Wiktionary source,
// so the service worker can answer a definition offline and definition.svelte
// can parse the result without knowing where it came from.
//
// This is the second implementation of that markup — the first is the
// "wiktionary" and "wsense" templates of $def:xslt in webapp/define.xqm, and
// the two must agree. src/lib/components/definition.css styles both, so a
// divergence shows up as an unstyled entry rather than silently.
export function wiktionaryHtml(lemma: string, senses: Sense[]): string {
	const items = (def: string) =>
		def
			.split(/\s*\|\s*/)
			.filter(Boolean)
			.map(s => `<li>${escape(s)}</li>`)
			.join('')
	const dd = senses
		.map(
			s =>
				`<dd class="wsense"><span class="pos">${escape(s.pos)}</span>` +
				`<ul class="senses">${items(s.def)}</ul></dd>`
		)
		.join('')
	return (
		'<section class="source" data-source="wiktionary">' +
		'<h3 class="source-label">Wiktionary</h3>' +
		`<dl class="wiktionary"><dt>${escape(lemma)}</dt>${dd}</dl>` +
		'</section>'
	)
}

// Wiktionary marks vowel length on its headwords (δῐδᾰ́σκᾰλος), which the corpus
// does not: 28% of formation parts carry a macron or breve, and leaving them on
// drops the share that finds an entry from 91% to 65%. Stripped from the text
// itself rather than only from the lookup, since <ox-ref> looks up what it
// displays — and the corpus spelling is the one the reader is here to read.
function unmark(word: string): string {
	return word
		.normalize('NFD')
		.replace(/[\u0304\u0306]/gu, '')
		.normalize('NFC')
}

// One formation, as its parts: 'ἐμ- (em-) + ποιέω (poiéō)'. Each part is a
// headword followed by an optional parenthesis holding its transliteration and
// gloss, so the headword is everything up to the first '('.
//
// Only the headword becomes a link. The transliteration is the same word again
// for readers who cannot yet read the script, and the gloss is English — neither
// is a lemma anything could be looked up by.
function formationHtml(formation: string): string {
	return formation
		.split(' + ')
		.map(part => {
			const open = part.indexOf('(')
			const head = (open < 0 ? part : part.slice(0, open)).trim()
			const rest = open < 0 ? '' : part.slice(open)
			// A part that is only a parenthetical has no headword to link. A starred
			// one is a reconstruction, which by definition has no entry to open.
			if (!head || head.startsWith('*')) return escape(part)
			const link = `<ox-ref>${escape(unmark(head))}</ox-ref>`
			return rest ? `${link} <span class="gloss">${escape(rest)}</span>` : link
		})
		.join('<span class="plus"> + </span>')
}

// The etymology for a lemma, appended under its definition: how the word is
// built, then its proto-form and cognates as a table.
//
// Built here rather than in a component because the offline path in the service
// worker needs the same markup, and because the online path has no server to
// build it: this data lives only in the browser. definition.svelte renders it
// alongside whichever definition it received.
export function cognatesHtml({ root, cognates, formation }: Cognates): string {
	const row = (lang: string, form: string, gloss: string, cls = '') =>
		`<tr${cls ? ` class="${cls}"` : ''}>` +
		`<td class="cog-lang">${escape(lang)}</td>` +
		`<td class="cog-form">${escape(form)}</td>` +
		`<td class="cog-gloss">${gloss ? escape(gloss) : ''}</td>` +
		'</tr>'

	// The root is the first row rather than a caption, so its language and form
	// land in the same two columns as everything below it and take the same
	// styling — the proto-form and its reflexes read as one list, which is the
	// point. The class is a hook only; giving the row its own colour or rule is
	// what made it look like a different kind of thing.
	//
	// Stored as one string ('PIE *ḱwṓ “dog”'), so it is split back into columns here.
	const head = root ? [row(...splitRoot(root), 'cog-root')] : []
	// An <hr> rather than a border on the table: this separates the cognates from
	// the senses above them, which is what a thematic break is for, and it keeps
	// the rule out of the table's own box so the spacing either side of it can be
	// set independently.
	const body = [...head, ...cognates.map(c => row(c.lang, c.form, c.gloss))].join('')
	// The formation leads, because it is the part a reader can use without
	// knowing any other language: it names the Greek words this Greek word is
	// made of. Most lemmas that have one have no cognates at all, so the table is
	// omitted entirely rather than left as an empty box under it.
	const parts = formation ? `<p class="formation">${formationHtml(formation)}</p>` : ''
	const table = body ? `<table class="cognates"><tbody>${body}</tbody></table>` : ''
	return `<hr class="cognates-rule">${parts}${table}`
}

// 'PIE *ḱwṓ “dog”' -> ['PIE', 'ḱwṓ', 'dog']. The label is one or two words and
// the form always starts with the asterisk that marks it reconstructed, so the
// asterisk is the split point.
//
// It is then dropped from the form itself: .cog-root .cog-form draws it back in
// with a ::before that hangs in the column's padding, so the reconstructed form
// starts on the same vertical line as the attested ones rather than a character
// to the right of them.
function splitRoot(root: string): [string, string, string] {
	const star = root.indexOf('*')
	if (star < 0) return [root, '', '']
	const lang = root.slice(0, star).trim()
	const rest = root.slice(star + 1)
	const quote = rest.indexOf('“')
	return quote < 0
		? [lang, rest.trim(), '']
		: [
				lang,
				rest.slice(0, quote).trim(),
				rest
					.slice(quote + 1)
					.replace(/”$/, '')
					.trim()
			]
}

// Shown when the network is gone and Wiktionary has no entry for this lemma —
// about 15% of them. A stated answer rather than the generic fetch error, which
// would otherwise read as a bug.
export function offlineMissHtml(): string {
	return (
		'<section class="source" data-source="offline">' +
		'<p class="offline-note">No offline definition for this word. ' +
		'LSJ entries need a connection.</p>' +
		'</section>'
	)
}
