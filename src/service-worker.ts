/// <reference types="@sveltejs/kit" />
/// <reference lib="webworker" />

// The offline layer. Three jobs, in order of how much they matter:
//
// 1. Answer definition lookups from the Wiktionary dictionary in IndexedDB when
//    the network is gone. Reading Greek without glosses is not reading, so a
//    cached page of unglossed text would be close to useless on its own.
// 2. Cache the texts, so a page already read stays readable offline.
// 3. Precache the app shell, so a launch from the home screen is instant.
//
// Written by hand rather than generated: the interesting parts here — the
// definition fallback above all — are app-specific either way, and a generated
// worker is the one file in src/ nobody could read.

import { build, files, version } from '$service-worker'
import { lookup, offlineMissHtml, wiktionaryHtml } from '$lib/dictionary'

// `self` is a ServiceWorkerGlobalScope here, but TypeScript types it as Window
// from the ambient DOM lib. The cast is the standard SvelteKit incantation.
const sw = self as unknown as ServiceWorkerGlobalScope

// Keyed to the build, so a deploy drops the previous shell wholesale.
const SHELL = `oxytone-shell-${version}`
// Deliberately NOT version-keyed: re-downloading 5 MB of Herodotus because a JS
// chunk changed would defeat the point of having cached it.
const TEXTS = 'oxytone-texts'
// Definitions already fetched, which keep their real LSJ section — better than
// the Wiktionary-only fallback, so they are consulted first when offline.
const DEFS = 'oxytone-defs'

// One page of a long text is 5.2 MB decompressed (the Cache API stores bodies
// decompressed, so gzip does not help here). A cap keeps idle browsing from
// filling the disk, and refusing outsized single responses keeps one pathological
// page from evicting everything else.
const TEXTS_MAX_BYTES = 150 * 1024 * 1024
const MAX_ENTRY_BYTES = 8 * 1024 * 1024
const DEFS_MAX_ENTRIES = 200

// `addAll` is atomic — one 404 and the whole install fails — so the list is
// trimmed to what the shell actually needs:
//
// - .woff duplicates every .woff2 Fontsource ships, and any browser with a
//   service worker reads woff2. Precaching both doubles the font cost for a
//   file that is never requested.
// - greek_heroes.webp is 330 KB of home-page decoration, and both sizes of it
//   are listed. It is not worth failing an install over, and the runtime cache
//   picks it up on first visit anyway.
const precache = [...build, ...files].filter(
	path => !path.endsWith('.woff') && !path.includes('greek_heroes')
)

sw.addEventListener('install', event => {
	event.waitUntil(
		caches
			.open(SHELL)
			.then(cache => cache.addAll(precache))
			.then(() => sw.skipWaiting())
	)
})

sw.addEventListener('activate', event => {
	event.waitUntil(
		(async () => {
			// Only the shell is versioned; the text and definition caches are meant to
			// outlive deploys, so they are named explicitly here rather than swept.
			for (const key of await caches.keys()) {
				if (key.startsWith('oxytone-shell-') && key !== SHELL) await caches.delete(key)
			}
			await sw.clients.claim()
		})()
	)
})

sw.addEventListener('fetch', event => {
	const { request } = event

	// GET only. src/lib/llm/stream.ts POSTs a streaming request to the user's LLM
	// provider; responding to it here would buffer the body and break the
	// streaming that is the whole point of that module.
	if (request.method !== 'GET') return

	const url = new URL(request.url)

	// Same-origin only — the other half of the guard above, since the LLM
	// providers are cross-origin. It also makes this worker a no-op under a bare
	// `pnpm dev` on :5173, where PUBLIC_BASEX_URL is the cross-origin :8080 rather
	// than the same-origin /basex/ that `just dev` and production use.
	if (url.origin !== sw.location.origin) return

	// The Anki export. A GET, so it needs excluding by path: its URL varies with
	// every selected word, and a cache hit would hand back a deck built from a
	// different selection.
	if (url.pathname.startsWith('/basex/flashcards')) return

	// The link checker (src/routes/validate/+server.ts). Needs the Node server, and
	// definition.svelte already greys the link out when it fails, so offline it
	// degrades correctly on its own.
	if (url.pathname.startsWith('/validate')) return

	if (url.pathname.startsWith('/basex/define/lsj/')) {
		event.respondWith(definition(request, url))
		return
	}

	if (isText(url)) {
		event.respondWith(text(request))
		return
	}

	// Precached shell assets are content-hashed and immutable, so a hit needs no
	// revalidation.
	if (precache.includes(url.pathname)) {
		event.respondWith(
			caches.match(request, { cacheName: SHELL }).then(hit => hit ?? fetch(request))
		)
	}
})

// The treebank, the translations, and the index — everything that is a page of
// reading. Stale-while-revalidate: the corpus barely changes, so serving the
// cached copy first makes even a 5 MB page instant, and the background refresh
// picks up re-normalized text on the next visit.
function isText(url: URL) {
	return (
		url.pathname.startsWith('/basex/read/') ||
		url.pathname.startsWith('/basex/translate/') ||
		url.pathname === '/basex/' ||
		url.pathname === '/basex'
	)
}

async function text(request: Request) {
	const cache = await caches.open(TEXTS)
	const hit = await cache.match(request)

	const network = fetch(request)
		.then(async res => {
			if (res.ok) await store(cache, request, res.clone())
			return res
		})
		.catch(err => {
			if (hit) return hit
			throw err
		})

	// A hit serves immediately and the refresh continues in the background. No
	// waitUntil is needed: respondWith keeps the worker alive for the response,
	// and a dropped refresh only means the next visit revalidates instead.
	return hit ?? network
}

async function store(cache: Cache, request: Request, res: Response) {
	const size = Number(res.headers.get('content-length')) || 0
	// Unknown length is treated as acceptable rather than measured — reading the
	// body to size it would mean buffering the very megabytes being guarded against.
	if (size > MAX_ENTRY_BYTES) return
	try {
		await cache.put(request, res)
		await evict(cache, size)
	} catch (err) {
		// Quota exhaustion is expected, not exceptional: drop the oldest entries and
		// leave this one uncached rather than rejecting into nothing.
		if (err instanceof DOMException && err.name === 'QuotaExceededError') await evict(cache, 0)
	}
}

// Trims the text cache back under its cap, oldest first. Insertion order is
// cache.keys() order, which is the closest thing the Cache API gives to an LRU
// without a side index — and since re-reading a page rewrites its entry, it
// tracks recency of *fetch* closely enough for this.
async function evict(cache: Cache, incoming: number) {
	let total = incoming
	const keys = await cache.keys()
	const sizes: number[] = []
	for (const key of keys) {
		const res = await cache.match(key)
		const size = Number(res?.headers.get('content-length')) || 0
		sizes.push(size)
		total += size
	}
	for (let i = 0; i < keys.length && total > TEXTS_MAX_BYTES; i++) {
		await cache.delete(keys[i])
		total -= sizes[i]
	}
}

// A definition lookup. Online this is the server's answer, with both Wiktionary
// and LSJ. Offline it falls back to a previously fetched copy, and failing that
// to the Wiktionary dictionary in IndexedDB — which is why the dictionary is
// downloaded at all.
async function definition(request: Request, url: URL) {
	const cache = await caches.open(DEFS)

	try {
		const res = await fetch(request)
		if (res.ok) {
			await cache.put(request, res.clone())
			// Cheap to rebuild, so this cache is capped by count rather than bytes.
			const keys = await cache.keys()
			for (let i = 0; i < keys.length - DEFS_MAX_ENTRIES; i++) await cache.delete(keys[i])
		}
		return res
	} catch {
		const hit = await cache.match(request)
		if (hit) return hit

		// The path is /basex/define/lsj/{lemma}, percent-encoded.
		const lemma = decodeURIComponent(url.pathname.split('/').pop() ?? '')
		const senses = lemma ? await lookup(lemma).catch(() => undefined) : undefined
		const html = senses?.length ? wiktionaryHtml(lemma, senses) : offlineMissHtml()

		// 200 rather than an error status: definition.svelte reads the body as the
		// entry, and this *is* the entry — the best one available without a network.
		return new Response(html, {
			headers: { 'content-type': 'text/html; charset=utf-8', 'x-oxytone-offline': '1' }
		})
	}
}
