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
const VERSION = 1
const DB_NAME = 'oxytone'
const STORE = 'wiktionary'
const META = 'meta'
const TSV_URL = '/wiktionary-defs.tsv'

export type Sense = { pos: string; def: string }
type Entry = { lemma: string; senses: Sense[] }

// Both stores live in one database so a single `clear` empties everything the
// offline features own, and one version bump migrates both.
function open(): Promise<IDBDatabase> {
	return new Promise((resolve, reject) => {
		const req = indexedDB.open(DB_NAME, 1)
		req.onupgradeneeded = () => {
			const db = req.result
			if (!db.objectStoreNames.contains(STORE))
				db.createObjectStore(STORE, { keyPath: 'lemma' })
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

export async function status(): Promise<{ entries: number; version: number | undefined }> {
	const db = await open()
	try {
		const tx = db.transaction([STORE, META], 'readonly')
		const [entries, version] = await Promise.all([
			promisify(tx.objectStore(STORE).count()),
			promisify<number | undefined>(tx.objectStore(META).get('version'))
		])
		return { entries, version }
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
	const { entries, version } = await status()
	if (version === VERSION && entries > 0) return entries

	const res = await fetch(TSV_URL, { signal })
	if (!res.ok || !res.body) throw new Error(`dictionary: ${res.status}`)

	const db = await open()
	try {
		let batch: Entry[] = []
		let count = 0
		// Senses for one lemma arrive on consecutive rows, so they accumulate here
		// and flush when the lemma changes.
		let current: Entry | undefined

		const write = async () => {
			if (!batch.length) return
			const rows = batch
			batch = []
			const tx = db.transaction(STORE, 'readwrite')
			const store = tx.objectStore(STORE)
			for (const row of rows) store.put(row)
			await new Promise<void>((resolve, reject) => {
				tx.oncomplete = () => resolve()
				tx.onerror = () => reject(tx.error)
			})
			count += rows.length
		}

		const push = async (entry: Entry) => {
			batch.push(entry)
			if (batch.length >= 1000) await write()
		}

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
		await write()

		const tx = db.transaction(META, 'readwrite')
		tx.objectStore(META).put(VERSION, 'version')
		await new Promise<void>((resolve, reject) => {
			tx.oncomplete = () => resolve()
			tx.onerror = () => reject(tx.error)
		})
		return count
	} finally {
		db.close()
	}
}

// Splits a byte stream into lines without ever holding more than one chunk plus
// the current partial line.
async function* lines(body: ReadableStream<Uint8Array>, signal?: AbortSignal) {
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
		const tx = db.transaction([STORE, META], 'readwrite')
		tx.objectStore(STORE).clear()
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
