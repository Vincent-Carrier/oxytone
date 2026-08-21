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

Rendered whenever a navigation is in flight and held invisible for the first
150ms in CSS (see .loading-bar), matching the definition skeleton: stepping
between short pages is quick enough that a bar would only flash. -->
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
		/* The travelling segment: a band of colour over a transparent track, so
		   the nav's border still reads as the edge of the bar. */
		background: linear-gradient(
			90deg,
			transparent 0%,
			var(--color-acc-500) 50%,
			transparent 100%
		);
		background-size: 40% 100%;
		background-repeat: no-repeat;
		/* Same two-stage pattern as .skeleton: fade in only after the wait has
		   proven slow, then slide, with the slide starting where the fade ends so
		   the two never fight over one property. Keep the delays in step. */
		animation:
			loading-bar-fade-in 150ms ease-out 150ms both,
			loading-bar-slide 1.2s ease-in-out 300ms infinite;
	}

	@keyframes loading-bar-fade-in {
		from {
			opacity: 0;
		}
		to {
			opacity: 1;
		}
	}

	@keyframes loading-bar-slide {
		from {
			background-position: -40% 0;
		}
		to {
			background-position: 140% 0;
		}
	}

	/* Honour a reduced-motion preference: a still bar, no travelling segment. It
	   still has to be visible, so the gradient gives way to a flat fill. */
	@media (prefers-reduced-motion: reduce) {
		.loading-bar {
			background: var(--color-acc-500);
			animation: loading-bar-fade-in 150ms ease-out 300ms both;
		}
	}

	@media print {
		.loading-bar {
			display: none;
		}
	}
</style>
