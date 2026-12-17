import type { PageLoad } from './$types'
import { getText } from '#lib/api.js'

export const load: PageLoad = async ({ fetch }) => {
	return {
		body: await getText(fetch, 'index')
	}
}
