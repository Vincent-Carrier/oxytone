import * as Sentry from '@sentry/sveltekit'
import { sentryOptions } from '#lib/sentry.js'

// The only cross-origin requests are the ones `#lib/llm/stream.js` makes to the
// reader's own provider. Those are between the two of them, and a custom endpoint
// can be a private host, so not even the URL is reported.
const sameOrigin = (url: string) => URL.parse(url, location.href)?.origin === location.origin

Sentry.init({
	...sentryOptions,
	// SvelteKit's inline script registers the service worker without catching a
	// rejection. Scrapers and in-app browsers that refuse it lose only offline
	// reading. Chromium and WebKit word the failure differently.
	ignoreErrors: ['Failed to register a ServiceWorker', 'service-worker.js load failed'],
	integrations: [Sentry.browserTracingIntegration({ shouldCreateSpanForRequest: sameOrigin })],
	beforeBreadcrumb(breadcrumb) {
		const url = breadcrumb.category === 'fetch' ? breadcrumb.data?.url : undefined
		return url && !sameOrigin(url) ? null : breadcrumb
	}
})

export const handleError = Sentry.handleErrorWithSentry()
