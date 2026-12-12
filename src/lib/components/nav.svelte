<script lang="ts">
	import DisplayMenu from './display-menu.svelte'
	import FlashcardsButton from './flashcards-button.svelte'
	import SettingsMenu from './settings-menu.svelte'
	import Tooltip from './tooltip.svelte'
	import Button from './button.svelte'
	import SearchIcon from '~icons/heroicons/magnifying-glass-16-solid'
	import g from '#lib/global-state.svelte.js'
	import { net } from '#lib/online.svelte.js'
	import OfflineIcon from '~icons/heroicons/signal-slash-16-solid'
	import { treebankFor } from '#lib/treebank.js'
	import { toggleSmoothBreathing } from '#lib/word.js'
	import type { Attachment } from 'svelte/attachments'
	import { dev } from '$app/env'

	// `tools` turns off the reading aids, for a page that has no treebank to apply
	// them to: flashcards builds a deck out of selected words, and the
	// display menu toggles verb marking, syntax colouring and breathings on them.
	// Settings stays — it holds the LLM API key, which is the app's, not the text's.
	//
	// `translation` is for a page of English prose: no reading aids, but a display
	// menu cut down to how the text is set.
	//
	// `centered` lines the bar's contents up with a page laid out as a centred
	// `max-w-4xl px-4 sm:px-8` column, such as search, instead of with the reading
	// margin, by laying them out in the same box.
	//
	// `column` names the reading column the bar's contents start in line with.
	// At xl that column is centred in whatever width the sidebar leaves it, which
	// CSS in the bar cannot see, so its offset is measured instead.
	let {
		tools = true,
		translation = false,
		centered = false,
		column
	}: { tools?: boolean; translation?: boolean; centered?: boolean; column?: string } = $props()

	let columnX = $state(0)

	const alignToColumn: Attachment<HTMLElement> = bar => {
		if (!column) return
		const measure = () => {
			let col = document.querySelector(column)
			columnX = col ? col.getBoundingClientRect().left - bar.getBoundingClientRect().left : 0
		}
		measure()
		// The column is prose-width in a serif, so it moves once the font arrives.
		document.fonts.ready.then(measure)
		const ro = new ResizeObserver(measure)
		ro.observe(bar)
		return () => ro.disconnect()
	}

	function toggleSmoothBreathings(val: boolean) {
		// From the index, so a long text is not re-queried on every toggle. The
		// effect also runs before the treebank is mounted, hence the guard.
		if (!g.body) return
		for (let w of treebankFor(g.body).words) toggleSmoothBreathing(w, val)
	}

	$effect(() => toggleSmoothBreathings(g.smoothBreathings))
</script>

<!-- The bar spans the window; its contents are laid out in the div inside, so a
centred page can confine them to its own column. -->
<nav
	class="font-sans-sc sticky top-0 z-50 border-b border-gray-300 bg-gray-50 text-sm print:hidden">
	<div
		{@attach alignToColumn}
		style:--column-x="{columnX}px"
		class={[
			'flex items-baseline gap-x-2 py-1',
			centered
				? 'mx-auto max-w-4xl px-4 sm:px-8'
				: 'pr-4 pl-[calc(var(--column-x)+var(--padded-margin-w))]',
			// On mobile the button labels go sr-only, which breaks both axes of the
			// desktop layout: baseline alignment centres the icons on a text baseline
			// that is no longer there (leaving them riding high in the bar), and gap-x-2
			// between bare icons reads as half the edge padding, bunching them together.
			// Centre them and match the gap to the padding so the spacing is even.
			'max-sm:items-center max-sm:gap-x-4'
		]}>
		<a href="/" class="text-gray-800">oxytone</a>
		<div class="grow"></div>
		{#if !net.online}
			<!-- Says why definitions may be thinner than usual, before the reader clicks
		a word and wonders. Text-free at every width: it is a status, not a control,
		and it should not push the actual tools around. -->
			<Tooltip>
				{#snippet child({ props })}
					<span {...props} class="self-center text-gray-500">
						<OfflineIcon />
						<span class="sr-only">offline</span>
					</span>
				{/snippet}
				{#snippet tooltip()}
					<p class="w-64">
						You are offline. Pages you have already opened stay readable, and
						definitions come from the stored Wiktionary dictionary. LSJ entries need a
						connection.
					</p>
				{/snippet}
			</Tooltip>
		{/if}
		{#if dev}
			<Button href="/search">
				<SearchIcon />
				<span class="max-sm:sr-only">search</span>
			</Button>
		{/if}
		{#if tools}
			<Tooltip>
				<!-- FlashcardsButton renders buttons of its own, so the tooltip anchors to a
			wrapping element rather than its default <button>. -->
				{#snippet child({ props })}
					<div {...props}>
						<FlashcardsButton />
					</div>
				{/snippet}
				{#snippet tooltip()}
					<p class="w-64">
						Create a deck of flashcards from the words you select. Each card will have
						the lemma on the front side and a full LSJ definition on its back side. The
						deck can be imported into Anki or any other software compatible with the
						Anki format.
					</p>
				{/snippet}
			</Tooltip>
		{/if}
		{#if tools || translation}
			<DisplayMenu {translation} />
		{/if}
		<SettingsMenu />
	</div>
</nav>
