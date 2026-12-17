// The R2 binding declared in cloudflare.config.ts, typed by hand for the two calls
// src/routes/data/[...path]/+server.ts makes. The types `cf workers types`
// generates are global, and redefine DOM types such as Element.append, which the
// browser code relies on.
declare module 'cloudflare:workers' {
	export const env: {
		DATA: {
			get(key: string): Promise<{ text(): Promise<string> } | null>
			head(key: string): Promise<object | null>
		}
	}
}
