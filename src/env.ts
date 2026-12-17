import { defineEnvVars } from '@sveltejs/kit/env'

export const variables = defineEnvVars({
	PUBLIC_SENTRY_DSN: {
		public: true,
		static: true,
		description: 'Where errors, traces and logs are reported. Unset, Sentry stays off.',
		schema: value => value ?? ''
	}
})
