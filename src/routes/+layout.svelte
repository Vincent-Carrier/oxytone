<script lang="ts">
	import '../app.css'
	import '@fontsource-variable/alegreya/index.css'
	import '@fontsource-variable/alegreya/wght-italic.css'
	// Cardo supplies the archaic letters no Alegreya family has a glyph for — see
	// the font stacks in app.css. Declared by hand rather than imported: Fontsource's
	// per-subset stylesheets carry no unicode-range, so importing them downloads
	// 25 KB on every page for glyphs almost none of them contain. Narrowing it to
	// the Greek block means the browser fetches Cardo only for a page that actually
	// shows one, which in practice is a handful of LSJ entries.
	import '@fontsource/alegreya-sans/index.css'
	// app.css turns font synthesis off, so a weight or italic shows only if its cut is
	// loaded here. Only the ones in use: the service worker precaches them all.
	import '@fontsource/alegreya-sans/400-italic.css'
	import '@fontsource/alegreya-sans/500.css'
	import '@fontsource/alegreya-sans/700.css'

	import '@fontsource/alegreya-sc/index.css'
	import '@fontsource/alegreya-sans-sc/index.css'
	import '@fontsource/alegreya-sans-sc/700.css'
	import { Tooltip } from 'bits-ui'
	import LoadingBar from '#lib/components/loading-bar.svelte'
	import { browser } from '$app/env'
	import { populate } from '#lib/dictionary.js'

	let { children } = $props()

	// Pull the Wiktionary dictionary down once, so the service worker can answer
	// definition lookups with no network (see src/lib/dictionary.ts). 658 KB over
	// the wire, and after it lands every word in the corpus resolves offline.
	//
	// Deferred to an idle callback, and never awaited: a page of Herodotus is
	// 33,000 spans to render, and the dictionary must not compete with that. It
	// re-checks a stored version marker on each load, so this is a no-op once the
	// download has happened.
	$effect(() => {
		if (!browser) return
		// Respect an explicit data-saver preference — this is a megabyte the reader
		// did not ask for, and everything still works online without it.
		const conn = (navigator as { connection?: { saveData?: boolean } }).connection

		if (conn?.saveData) return

		const idle = globalThis.requestIdleCallback ?? ((cb: () => void) => setTimeout(cb, 2000))
		const abort = new AbortController()
		const handle = idle(() => populate(abort.signal).catch(() => {}))

		return () => {
			abort.abort()
			globalThis.cancelIdleCallback?.(handle as number)
		}
	})
</script>

<!-- In the layout so every route gets it: the read page is the slow one, but a
translation is fetched the same way. -->
<LoadingBar />

<Tooltip.Provider>
	{@render children()}
</Tooltip.Provider>
