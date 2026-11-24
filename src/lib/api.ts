import { error } from '@sveltejs/kit'
import ky, { HTTPError, type Options } from 'ky'
import { browser } from '$app/env'
import { PUBLIC_BASEX_URL } from '$app/env/public'

// Universal `load` functions run in both the browser and the server, so this base
// URL has to work in both places.
//
// In the browser the production `/basex/` prefix resolves against the page origin,
// where Caddy proxies it to BaseX and strips the prefix. On the server there is no
// origin to resolve a relative URL against (ky/undici reject it outright), so SSR
// goes straight to BaseX on localhost — bypassing Caddy, and with it the
// proxy-only prefix.
//
// An absolute PUBLIC_BASEX_URL (the dev default) is valid in both and passes
// through untouched.
const SSR_BASEX_URL = 'http://localhost:8080/'

const prefixUrl =
	browser || /^https?:\/\//.test(PUBLIC_BASEX_URL) ? PUBLIC_BASEX_URL : SSR_BASEX_URL

// A page missing from the render cache can take a minute to render, and only a
// render that finishes gets cached. Retrying a 500 just starts the render over.
export const basex = ky.create({ prefixUrl, fetch, timeout: 60_000, retry: 0 })

// A page of text from BaseX, which answers 404 for a work or page that does not
// exist. That is passed on as SvelteKit's own 404: left as ky's HTTPError it would
// be reported as a 500.
export async function getText(path: string, options?: Options): Promise<string> {
	try {
		return await basex.get(path, options).text()
	} catch (e) {
		if (e instanceof HTTPError && e.response.status === 404) error(404, 'Not found')
		throw e
	}
}
