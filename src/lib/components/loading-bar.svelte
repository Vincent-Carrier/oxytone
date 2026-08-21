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
		/* A solid segment travelling over a transparent track, so the nav's border
		   still reads as the edge of the bar. A gradient with two hard stops rather
		   than a plain colour: `background-size` is what the slide animates, and a
		   bare colour keyword fills the element regardless of it, leaving the bar
		   sitting still. */
		background: linear-gradient(90deg, var(--color-blue-600) 0%, var(--color-blue-600) 100%);
		background-size: 25% 100%;
		background-repeat: no-repeat;
		animation: loading-bar-slide 1.2s ease-in-out infinite;
	}

	@keyframes loading-bar-slide {
		from {
			background-position: -25% 0;
		}
		to {
			background-position: 125% 0;
		}
	}

	/* Honour a reduced-motion preference: a still bar rather than a travelling
	   segment. It still has to be visible, so it spans the full width. */
	@media (prefers-reduced-motion: reduce) {
		.loading-bar {
			background: var(--color-blue-600);
			animation: none;
		}
	}

	@media print {
		.loading-bar {
			display: none;
		}
	}
</style>
