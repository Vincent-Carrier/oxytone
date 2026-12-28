import { error } from '@sveltejs/kit'
import { dev } from '$app/env'
import { env } from 'cloudflare:workers'
import type { RequestHandler } from './$types'

// The reading app's data, as src/lib/api.ts asks for it:
//
//   /data/index                                the corpus index
//   /data/read/{author}/{work}[/{page}]        a page of the treebank
//   /data/translate/{author}/{work}[/{page}]   its translation, ?ed= for an edition
//   /data/define/{lemma}                       a dictionary entry
//
// In production each is a file in the R2 bucket, written by `just export` (see
// seed/export.xq for the keys) and synced by `just upload`. In development they
// come from BaseX, so an edit to the XQuery shows on the next request instead of
// after an export.

const HTML = { 'content-type': 'text/html; charset=utf-8' }

// What BaseX answers for the two things the bucket leaves out: a page that has no
// translation, which is most of them, and a lemma neither dictionary has.
const NO_TRANSLATION = '<div data-empty="yes"></div>'
const NO_DEFINITION = '<div></div>'

// R2 throws on a longer key, rather than reporting that it holds no such object.
const MAX_KEY_BYTES = 1024

export const GET: RequestHandler = async ({ params, url }) => {
	if (dev) return await basex(params.path, url.searchParams)

	const html = await fromBucket(params.path, url.searchParams.get('ed'))
	if (html === null) error(404, 'Not found')
	return new Response(html, {
		// The bucket changes only on `just upload`. The service worker keeps its own
		// copy of the texts and revalidates it in the background either way.
		headers: { ...HTML, 'cache-control': 'public, max-age=3600' }
	})
}

async function fromBucket(path: string, ed: string | null): Promise<string | null> {
	const [kind, ...rest] = path.split('/')
	const key = rest.join('/')
	switch (kind) {
		case 'index':
			return key ? null : await get('index')
		case 'read':
			return await get(`read/${key}`)
		case 'translate':
			return (
				(ed ? await get(`translate/${key}@${ed}`) : null) ??
				// An unknown edition reads the oldest, as BaseX did: the id travels in a
				// query string, so a stale bookmark should still find the work.
				(await get(`translate/${key}`)) ??
				// No translation of a page that exists is the ordinary case, and the
				// reader says so in its own words. A page that does not exist is a 404.
				((await exists(`read/${key}`)) ? NO_TRANSLATION : null)
			)
		case 'define':
			return (await get(`define/${key}`)) ?? NO_DEFINITION
		default:
			return null
	}
}

async function get(key: string): Promise<string | null> {
	const name = objectName(key)
	const object = name && (await env.DATA.get(name))
	return object ? await object.text() : null
}

async function exists(key: string): Promise<boolean> {
	const name = objectName(key)
	return name !== null && (await env.DATA.head(name)) !== null
}

function objectName(key: string): string | null {
	const name = `${key}.html`
	return new TextEncoder().encode(name).length <= MAX_KEY_BYTES ? name : null
}

// The same paths on the BaseX HTTP server (`just basex`), plus corpus search,
// which only development has: it queries the 3.6 GB `syntax` database live, and
// there is no BaseX in production to ask.
async function basex(path: string, params: URLSearchParams): Promise<Response> {
	const [kind, ...rest] = path.split('/').map(encodeURIComponent)
	const target =
		kind === 'index' ? '' : [kind === 'define' ? 'define/lsj' : kind, ...rest].join('/')
	const query = params.size ? `?${params}` : ''
	const res = await fetch(`http://localhost:8080/${target}${query}`)
	return new Response(res.body, {
		status: res.status,
		headers: { 'content-type': res.headers.get('content-type') ?? HTML['content-type'] }
	})
}
