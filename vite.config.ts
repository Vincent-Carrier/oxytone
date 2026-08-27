import tailwindcss from '@tailwindcss/vite'
import { sveltekit } from '@sveltejs/kit/vite'
import { defineConfig, type Plugin } from 'vite'
import Icons from 'unplugin-icons/vite'
import { readFileSync } from 'node:fs'

// The Wiktionary dictionary, served to the browser so the service worker can
// answer definition lookups offline (src/lib/dictionary.ts). 1.9 MB of TSV that
// Caddy's `encode` takes to ~658 KB on the wire — the whole dictionary for less
// than one gzipped page of Herodotus.
//
// A plugin rather than a copy in static/: seed/wiktionary-defs.tsv is the tracked
// source of truth that seeds BaseX, and a second copy on disk is a thing that
// silently goes stale. This serves those exact bytes in dev and emits them as a
// build asset in production, so the two can never disagree.
//
// Deliberately not content-hashed. The service worker fetches this by a fixed
// URL, and re-fetches it when its own version marker changes rather than when
// the filename does.
const DICT_SOURCE = 'seed/wiktionary-defs.tsv'
const DICT_URL = '/wiktionary-defs.tsv'
const DICT_TYPE = 'text/tab-separated-values; charset=utf-8'

function wiktionary(): Plugin {
	return {
		name: 'oxytone-wiktionary',
		// Dev has no build assets, so the file is read off disk per request. Each
		// browser fetches it once, so the cost does not matter.
		configureServer(server) {
			server.middlewares.use((req, res, next) => {
				if (req.url !== DICT_URL) return next()
				res.setHeader('content-type', DICT_TYPE)
				res.end(readFileSync(DICT_SOURCE))
			})
		},
		// `client` only: the file is for the browser, and SvelteKit builds the
		// client and the server as separate passes.
		generateBundle(_options, _bundle, isWrite) {
			if (!isWrite || this.environment?.name !== 'client') return
			this.emitFile({
				type: 'asset',
				fileName: DICT_URL.slice(1),
				source: readFileSync(DICT_SOURCE)
			})
		}
	}
}

export default defineConfig({
	plugins: [sveltekit(), Icons({ compiler: 'svelte', scale: 1 }), tailwindcss(), wiktionary()],
	// Bundle ky into the adapter-node server output so `build/` is fully
	// self-contained and can run with `node build` without node_modules present
	// (see deploy/oxytone.yml — the droplet gets no node_modules).
	ssr: {
		noExternal: ['ky']
	}
})
