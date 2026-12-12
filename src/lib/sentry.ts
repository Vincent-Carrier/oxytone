import { dev } from '$app/env'
import { PUBLIC_SENTRY_DSN } from '$app/env/public'

// What the browser and the server pass to Sentry.init alike.
export const sentryOptions = {
	dsn: PUBLIC_SENTRY_DSN,
	enabled: !dev && PUBLIC_SENTRY_DSN !== '',
	tracesSampleRate: 0.2,
	// Readers have no accounts, so nothing that would identify one is sent: the SDK
	// collects IP addresses, cookies and bodies unless told otherwise.
	dataCollection: {
		userInfo: false,
		cookies: false,
		httpHeaders: { deny: ['forwarded', '-ip', 'remote-', 'via', '-user'] },
		httpBodies: []
	}
}
