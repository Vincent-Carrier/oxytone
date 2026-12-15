import * as Sentry from '@sentry/sveltekit'
import { sentryOptions } from '#lib/sentry.js'

Sentry.init({
	...sentryOptions,
	integrations: [Sentry.browserTracingIntegration()]
})

export const handleError = Sentry.handleErrorWithSentry()
