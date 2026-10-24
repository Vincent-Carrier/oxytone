import type { PageLoad } from './$types'
import { dev } from '$app/env'
import { error as httpError } from '@sveltejs/kit'
import { HTTPError } from 'ky'
import { basex } from '#lib/api.js'

export type Field = { name: string; values: { value: string; label: string }[] }
export type Work = { work: string; author: string; title: string }
// Signed like GLAUx's years: -5 is the fifth century BC.
export type Century = { value: string; label: string }
export type Vocabulary = { fields: Field[]; works: Work[]; centuries: Century[] }

export type HitWord = { form: string; space: boolean; mark: '' | 'head' | 'dep' }
export type Hit = {
	work: string
	author: string
	title: string
	page: string
	cite: string
	manual: boolean
	words: HitWord[]
}
export type Results = { total: number; more: boolean; pageSize: number; hits: Hit[] }

// The form's options never change between searches, so they are fetched once per
// session rather than on every navigation the form makes.
let vocabulary: Promise<Vocabulary> | undefined

// A search is the URL: the form submits by navigating, so a search can be linked,
// bookmarked and stepped back through. Only the h.* and d.* fields describe one —
// a scope or page alone is not a search, and the endpoint would refuse it.
export const load: PageLoad = async ({ url }) => {
	// The droplet's page cache can't hold the syntax DB, so a search that runs past
	// the hit cap takes over 30 s there. Caddy refuses /basex/search* as well.
	if (!dev) httpError(404, 'Not found')
	// Forgotten on failure, or one dropped request would break the form until reload.
	vocabulary ??= basex
		.get('search/vocabulary')
		.json<Vocabulary>()
		.catch(e => {
			vocabulary = undefined
			throw e
		})
	const params = url.searchParams
	const searching = [...params.keys()].some(k => /^[hd]\./.test(k) || k === 'd')

	let results: Results | undefined
	let error: string | undefined
	if (searching) {
		try {
			results = await basex.get('search', { searchParams: params }).json<Results>()
		} catch (e) {
			// A 400 carries a message meant for the reader ("Unknown value for h.case"),
			// which is what a hand-edited URL needs to hear.
			if (!(e instanceof HTTPError)) throw e
			error = await e.response.text()
		}
	}

	return {
		vocabulary: await vocabulary,
		params: Object.fromEntries(params) as Record<string, string>,
		results,
		error
	}
}
