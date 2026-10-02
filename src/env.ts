import { defineEnvVars } from '@sveltejs/kit/env'

export const variables = defineEnvVars({ PUBLIC_BASEX_URL: { public: true, static: true } })
