import { bindings, defineConfig } from 'cf/config'

// The adapter supplies the Worker's entrypoint and static assets.
export default defineConfig({
	worker: {
		name: 'oxytone',
		domains: ['oxytone.xyz'],
		compatibilityDate: '2026-12-01',
		// AsyncLocalStorage, which Sentry keeps each request's scope in.
		compatibilityFlags: ['nodejs_als'],
		observability: { enabled: true },
		env: {
			// What `just upload` syncs from data/r2: see src/routes/data/[...path]/+server.ts.
			DATA: bindings.r2({ name: 'oxytone-data' })
		}
	}
})
