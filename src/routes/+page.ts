import type { PageLoad } from './$types'
import { basex } from '#lib/api.js'

export const load: PageLoad = async () => {
	const res = await basex.get('')
	return {
		body: await res.text()
	}
}
