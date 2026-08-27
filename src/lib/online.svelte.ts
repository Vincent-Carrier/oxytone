import { browser } from '$app/environment'

// Whether the browser thinks it has a network.
//
// Only ever a hint: navigator.onLine reports that *an* interface is up, not that
// anything is reachable — a captive portal or a downed server both read as
// online. The authoritative signal is a failed fetch, which is what the service
// worker acts on when it falls back to the offline dictionary. This exists so the
// nav can say so before the reader clicks a word and wonders.
//
// $effect.root because a module has no component owner to attach an effect to;
// this lives as long as the tab, so it is never torn down. Same pattern as the
// persisted toggles in global-state.svelte.ts.
export const net = $state({ online: true })

if (browser) {
	net.online = navigator.onLine
	$effect.root(() => {
		const update = () => (net.online = navigator.onLine)
		addEventListener('online', update)
		addEventListener('offline', update)
		return () => {
			removeEventListener('online', update)
			removeEventListener('offline', update)
		}
	})
}
