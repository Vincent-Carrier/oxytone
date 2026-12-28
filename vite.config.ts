import adapter from '@sveltejs/adapter-cloudflare'
import { vitePreprocess } from '@sveltejs/vite-plugin-svelte'
import tailwindcss from '@tailwindcss/vite'
import { sveltekit } from '@sveltejs/kit/vite'
import { sentrySvelteKit } from '@sentry/sveltekit/vite'
import { defineConfig, loadEnv, type Plugin } from 'vite'
import Icons from 'unplugin-icons/vite'
import { readFileSync } from 'node:fs'

// The Wiktionary dictionary, served to the browser so the service worker can
// answer definition lookups offline (src/lib/dictionary.ts). 1.9 MB of TSV that
// Cloudflare's compression takes to ~658 KB on the wire — the whole dictionary for less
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
const DICT_TYPE = 'text/tab-separated-values; charset=utf-8'
// Definitions, and the etymology shown under them. Two files rather than one
// because their coverage differs — a lemma can have a gloss and no etymology,
// or the reverse — and because the definitions are the half worth having if the
// second download fails.
const DICT_FILES = [
	['/wiktionary-defs.tsv', 'seed/wiktionary-defs.tsv'],
	['/wiktionary-cognates.tsv', 'seed/wiktionary-cognates.tsv']
] as const

// Fontsource's stylesheets declare a face for every subset a font has, each with
// a .woff fallback, and the service worker precaches every file the build emits:
// left alone, every reader downloads 114 font files. Only Latin and Greek ever
// appear on a page, and every browser the app supports reads woff2.
const UNUSED_SUBSET = /-(cyrillic|cyrillic-ext|vietnamese)-/

function fontSubsets(): Plugin {
	return {
		name: 'oxytone-font-subsets',
		// Before vite:css, which would otherwise resolve every url() into an asset.
		enforce: 'pre',
		transform(code, id) {
			if (!/\/@fontsource(-variable)?\/.+\.css$/.test(id.split('?')[0])) return
			return code
				.replace(/@font-face\s*{[^}]*}/g, face => (UNUSED_SUBSET.test(face) ? '' : face))
				.replace(/,\s*url\([^)]*\.woff\) format\('woff'\)/g, '')
		}
	}
}

function wiktionary(): Plugin {
	return {
		name: 'oxytone-wiktionary',
		// Dev has no build assets, so the files are read off disk per request. Each
		// browser fetches them once, so the cost does not matter.
		configureServer(server) {
			server.middlewares.use((req, res, next) => {
				const match = DICT_FILES.find(([url]) => url === req.url)
				if (!match) return next()
				res.setHeader('content-type', DICT_TYPE)
				res.end(readFileSync(match[1]))
			})
		},
		// `client` only: the files are for the browser, and SvelteKit builds the
		// client and the server as separate passes.
		generateBundle(_options, _bundle, isWrite) {
			if (!isWrite || this.environment?.name !== 'client') return
			for (const [url, source] of DICT_FILES) {
				this.emitFile({
					type: 'asset',
					fileName: url.slice(1),
					source: readFileSync(source)
				})
			}
		}
	}
}

export default defineConfig(({ mode }) => {
	// Vite does not load .env into process.env for its own config.
	const env = loadEnv(mode, process.cwd(), ['SENTRY_', 'PUBLIC_'])
	// The only cross-origin host the browser talks to. An unset DSN parses to null
	// and adds nothing.
	const connect = [URL.parse(env.PUBLIC_SENTRY_DSN ?? '')?.origin].filter(
		(origin): origin is string => Boolean(origin)
	)

	return {
		plugins: [
			// Before sveltekit(), whose load functions it instruments. Source maps are
			// generated only when there is a token to upload them with, and deleted from
			// build/ afterwards.
			sentrySvelteKit({
				org: env.SENTRY_ORG,
				project: env.SENTRY_PROJECT,
				authToken: env.SENTRY_AUTH_TOKEN,
				telemetry: false,
				// For 'cloudflare', which it would detect, the plugin looks for source maps in
				// .svelte-kit/cloudflare, where adapter-cloudflare 10 no longer writes. 'other'
				// means .svelte-kit/output, whose files the adapter copies, debug IDs and all.
				adapter: 'other'
			}),
			sveltekit({
				preprocess: vitePreprocess(),
				// Required for the <svelte:options customElement> declaration in ref.svelte
				// (ox-ref) to take effect; without it the compiler warns
				// options_missing_custom_element and the element is never registered.
				//
				// Words are deliberately not custom elements: a dictionary entry holds a
				// handful of cross-references, but a page of Herodotus holds 33,000 words, and
				// upgrading that many cost half a second before the text could be read.
				compilerOptions: { customElement: true },
				// Icons are only ever used as components. Compiled as custom elements, each one
				// warns custom_element_props_identifier, because it takes its props whole.
				dynamicCompileOptions: ({ filename }) =>
					filename.startsWith('~icons/') ? { customElement: false } : undefined,
				adapter: adapter(),
				// Here so SvelteKit can nonce its inline hydration script.
				csp: {
					mode: 'auto',
					directives: {
						'default-src': ['self'],
						'img-src': ['self', 'data:'],
						'style-src': ['self', 'unsafe-inline'],
						'font-src': ['self', 'data:'],
						'connect-src': ['self', ...connect],
						'frame-ancestors': ['self'],
						'base-uri': ['self']
					}
				},
				inlineStyleThreshold: 2048,
				// Root-absolute asset paths. Relative ones put `../../service-worker.js` in the
				// inline script that registers the service worker on `load`, which resolves
				// against the URL at that moment: a client-side navigation before then
				// registers it under the new page's directory, with that as its scope.
				paths: { relative: false }
			}),
			Icons({ compiler: 'svelte', scale: 1 }),
			tailwindcss(),
			fontSubsets(),
			wiktionary()
		]
	}
})
