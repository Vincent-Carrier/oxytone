<script lang="ts">
	import { navigating } from '$app/state'

	// True from the click that starts a navigation until `navigating` takes over.
	//
	// SvelteKit deliberately awaits a frame (requestAnimationFrame plus a
	// setTimeout, or 100ms if rAF is throttled) between preventing the click's
	// default and setting `navigating`, to keep the click from being charged for
	// the navigation's work. Waiting on `navigating` alone therefore leaves the
	// bar a frame or more behind the click, which is exactly the lag a progress
	// indicator exists to fill.
	let clicked = $state(false)

	// Mirrors the router's own guards, so this only anticipates navigations the
	// router will actually take: a plain left click, not already handled, on a
	// same-origin anchor it owns. A modified click (new tab), a download, an
	// explicit target or rel="external" all stay untouched — flashing the bar for
	// a navigation that never happens is worse than being a frame late.
	function onClick(event: MouseEvent) {
		if (event.button !== 0 || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey)
			return
		if (event.defaultPrevented) return

		const a = (event.composedPath()[0] as Element | null)?.closest?.('a[href]')
		if (!(a instanceof HTMLAnchorElement)) return
		if (a.target || a.hasAttribute('download')) return
		if ((a.getAttribute('rel') ?? '').split(/\s+/).includes('external')) return

		const url = new URL(a.href, document.baseURI)
		if (url.origin !== location.origin) return
		// A same-page hash link replaces the fragment without loading anything.
		if (url.pathname === location.pathname && url.search === location.search) return

		clicked = true
	}

	// `navigating` going null means the navigation finished — or that the click
	// never became one (blocked by a beforeNavigate hook, or a link the guards
	// above let through that the router still declined). Either way the bar has
	// nothing left to report, so this both ends the normal case and keeps a
	// mispredicted click from pinning it on screen forever.
	$effect(() => {
		if (!navigating.to) clicked = false
	})
</script>

<svelte:document onclickcapture={onClick} />

<!-- A page can be several megabytes of treebank — Herodotus Book 1 is 5 MB and
several seconds — and SvelteKit awaits the load before it swaps the page in, so
without this a click leaves the old text sitting there with nothing to say the
app heard it.

Indeterminate rather than a percentage: the wait is a `load` returning a
promise, which reports no progress, and a bar that invents one would be lying
about a number the reader is watching. -->
{#if clicked || navigating.to}
	<div class="loading-bar" role="progressbar" aria-busy="true" aria-label="Loading page"></div>
{/if}

<style>
	/* Pinned across the top of the viewport rather than laid out in the nav, so
	   appearing and disappearing shifts nothing beneath it. z-index clears the
	   nav's own z-50. */
	.loading-bar {
		position: fixed;
		top: 0;
		left: 0;
		right: 0;
		height: 2px;
		z-index: 60;
		background: var(--color-blue-600);
		/* Full width, pulsing in opacity: the same idiom as .skeleton, and it
		   animates opacity alone rather than a travelling background-position.
		   The cycle dips and returns rather than starting from nothing, so the
		   bar is at full strength on its very first frame — a fade-in from 0
		   reads as the app taking even longer to respond. */
		animation: loading-bar-pulse 1.2s ease-in-out infinite;
	}

	@keyframes loading-bar-pulse {
		0%,
		100% {
			opacity: 1;
		}
		50% {
			opacity: 0.4;
		}
	}

	/* Honour a reduced-motion preference: the bar still shows, it just holds
	   still. */
	@media (prefers-reduced-motion: reduce) {
		.loading-bar {
			animation: none;
		}
	}

	@media print {
		.loading-bar {
			display: none;
		}
	}
</style>
