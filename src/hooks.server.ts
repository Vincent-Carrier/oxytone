import * as Sentry from '@sentry/sveltekit'
import { sequence } from '@sveltejs/kit/hooks'
import { sentryOptions } from '#lib/sentry.js'

export const handle = sequence(
	Sentry.initCloudflareSentryHandle({
		...sentryOptions,
		integrations: [Sentry.consoleLoggingIntegration({ levels: ['warn', 'error'] })]
	}),
	Sentry.sentryHandle()
)
export const handleError = Sentry.handleErrorWithSentry()
