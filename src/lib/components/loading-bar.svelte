<script lang="ts">
	import { navigating } from '$app/state'
</script>

<!-- A page can be several megabytes of treebank — Herodotus Book 1 is 5 MB and
several seconds — and SvelteKit awaits the load before it swaps the page in, so
without this a click leaves the old text sitting there with nothing to say the
app heard it.

Indeterminate rather than a percentage: the wait is a `load` returning a
promise, which reports no progress, and a bar that invents one would be lying
about a number the reader is watching.

Rendered whenever a navigation is in flight, with no delay before it shows: at
2px it is quiet enough that a brief appearance on a short page reads as
acknowledgement rather than a flash. -->
{#if navigating.to}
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
		   animates opacity alone rather than a travelling background-position. */
		animation: loading-bar-pulse 1.5s ease-in-out infinite;
	}

	@keyframes loading-bar-pulse {
		0%,
		100% {
			opacity: 1;
		}
		50% {
			opacity: 0.25;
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
