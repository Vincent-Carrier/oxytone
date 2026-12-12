<script lang="ts">
	import './treebank.css'
	import type { PageProps } from './$types'
	import '#lib/word.css'
	import Morphology from '#lib/components/morphology.svelte'
	import Definition from '#lib/components/definition.svelte'
	import Nav from '#lib/components/nav.svelte'
	import AskPopover from '#lib/components/ask-popover.svelte'
	import Button from '#lib/components/button.svelte'
	import CloseIcon from '~icons/heroicons/x-mark-16-solid'
	import g, { analysisChosen } from '#lib/global-state.svelte.js'
	import { clearMarkings, selectWord } from '#lib/select-word.js'
	import { lemma as wordLemma } from '#lib/word.js'
	import type { Attachment } from 'svelte/attachments'
	import { fade, fly } from 'svelte/transition'

	let { data }: PageProps = $props()
	let lemma = $derived(g.selected ? wordLemma(g.selected) : undefined)
	let popover = $state<AskPopover>()
	// See setUpTreebank: the initial focus is a per-page-load thing, but the
	// attachment it lives in re-runs on every display toggle.
	let focused = false

	// `fly` parameters for the aside: below lg it is a bottom sheet that slides in
	// and out, at lg the static sidebar, which must not animate. `transition:`
	// can't be applied conditionally, so desktop gets `duration: 0` instead.
	//
	// `opacity: 1` matters on that branch. fly's opacity is where the fade
	// *starts*, and `fill: forwards` holds the element there for the whole
	// zero-length animation — `opacity: 0` would pin the sidebar invisible.
	//
	// A function, and plain matchMedia rather than Svelte's MediaQuery: transition
	// params are evaluated once per transition, and a lazily-subscribed
	// ReactiveValue returns its fallback on that first read.
	function sheetParams() {
		return matchMedia('(width < 64rem)').matches
			? { y: '100%', duration: 250, opacity: 0 }
			: { y: 0, duration: 0, opacity: 1 }
	}

	// Keeps the tapped word visible on mobile. The sheet is fixed, so it covers the
	// lower half of the text rather than displacing it, and a word down there is
	// hidden by the very panel describing it. Scrolling the article by the overlap
	// brings it back above the sheet's top edge.
	//
	// Measures the sheet instead of assuming 50vh, and waits a tick so the sheet is
	// in the DOM on the selection that opens it.
	$effect(() => {
		let word = g.selected
		if (!word || !matchMedia('(width < 64rem)').matches) return

		setTimeout(() => {
			let article = document.getElementById('treebank')
			let aside = document.querySelector('aside')
			if (!article || !aside) return

			// The sheet slides up, so its rect is mid-animation here. `bottom` minus
			// the height is where it comes to rest, which is what to clear.
			let sheetTop = innerHeight - aside.getBoundingClientRect().height
			let overlap = word.getBoundingClientRect().bottom - sheetTop
			// A little past the edge, so the word doesn't sit flush against it. The
			// article carries `scroll-smooth`, so this animates without asking.
			if (overlap > 0) article.scrollTop += overlap + 16
		})
	})

	// Tapping the selected word again clears it, so the sheet has a natural close.
	// The button gives it an explicit affordance, and a reachable one: on a phone
	// the word that opened the sheet may well be underneath it.
	function closeSheet() {
		clearMarkings()
		g.selected?.removeAttribute('defined')
		g.selected = null
	}

	// `selectionchange` fires continuously while dragging, so act on the gestures
	// that end a selection instead.
	function onSelectionEnd(event: Event) {
		// The listener is on the document, so it also sees clicks inside the
		// popover itself — which would re-run show(), wiping the answer on every
		// button press and reopening the popover the moment it's dismissed.
		//
		// Scoped to the body rather than the whole treebank: the heading, the
		// translations list and the page list are all inside #tb-content, and
		// selecting a title or a translator's name is not a request to translate it.
		const target = event.target as Node | null
		if (target && !g.body?.contains(target)) return

		// Both events fire before the browser finalises the selection, so read it a
		// tick later. A timeout rather than requestAnimationFrame: rAF is throttled
		// to zero in background tabs, which would silently drop the popover.
		setTimeout(() => popover?.show())
	}

	// Wires up the server-rendered treebank once it is in the DOM: publishes its
	// content element to the global state, takes the document title from its
	// heading, honours an incoming hash, and picks the default analysis setting.
	//
	// Re-runs whenever the state in the article's class expression changes, and it
	// writes `g.analysis` itself, so it must stay idempotent and clean up after
	// itself — hence the single delegated listener below rather than one per anchor.
	const setUpTreebank: Attachment<HTMLElement> = tb => {
		const q = (sel: string) => tb.querySelector<HTMLElement>(sel)
		let title = q('h1')?.textContent ?? 'Oxytone'
		document.title = title
		// The article is the scroll container, so the arrow keys, space and PageDown
		// only move the text once it holds focus — and landing on a page to read it
		// is exactly when you want to page down without clicking first. preventScroll
		// because focusing an element scrolls it into view, which would fight the
		// hash anchor handled just below.
		//
		// Guarded, because this attachment re-runs on every display toggle: without
		// it, flipping a switch in the display menu would yank focus off the menu
		// and back onto the text.
		let content = q('#tb-content')
		g.content = content
		let body = q('#tb-content main.body')
		g.body = body

		if (!focused) {
			focused = true
			tb.focus({ preventScroll: true })
		}

		if (!content) return
		let l = location
		// Matched on href rather than #id: the id is a line number ("1.30"), which
		// would need escaping to be a valid CSS identifier.
		if (l.hash) q(`a[href="${l.hash}"]`)?.scrollIntoView({ behavior: 'smooth' })
		g.autoAnnotated = content.dataset.analysis !== 'manual'
		// Machine-annotated texts default to analysis off, since the markings are
		// less trustworthy there — but only until the user states a preference.
		// After that their choice holds across texts, rather than being reset by
		// whichever one they happen to open next.
		if (!analysisChosen.current) g.analysis = !g.autoAnnotated

		// Lets a hash anchor be toggled back off, without pushing every line number
		// onto the history stack.
		const onAnchorClick = (ev: MouseEvent) => {
			let a = (ev.target as Element).closest<HTMLAnchorElement>('a[href^="#"]')
			if (!a || !content.contains(a)) return
			ev.preventDefault()
			l.replace(a.hash === l.hash ? '#' : a.hash)
		}
		// One listener for every word on the page. Binding per element meant 33,000
		// handlers on a long text, and a component apiece to own them.
		const onWordClick = (ev: MouseEvent) => {
			const w = (ev.target as Element).closest<WordElement>('span.w')
			if (!w || !body?.contains(w)) return
			// A drag across words ends with a click on whichever word the pointer was
			// released over. Without this guard every text selection would also select
			// that word, opening the definition aside and repainting the tree.
			const sel = getSelection()
			if (sel && !sel.isCollapsed) return
			selectWord(w)
		}
		content.addEventListener('click', onAnchorClick)
		content.addEventListener('click', onWordClick)

		return () => {
			content.removeEventListener('click', onAnchorClick)
			content.removeEventListener('click', onWordClick)
		}
	}
</script>

<svelte:document onpointerup={onSelectionEnd} onkeyup={onSelectionEnd} />

<AskPopover bind:this={popover} />

<div class="flex h-screen flex-col print:h-auto" onlemma={ev => (lemma = ev.detail.lemma)}>
	<Nav column="#tb-content" />
	<div class="flex overflow-y-auto">
		<article
			id="treebank"
			class={[
				// outline-none because the focus in setUpTreebank is programmatic and this
				// is a scroll container rather than a control: it is not reachable by Tab,
				// so the ring would only ever appear on load, marking something the reader
				// did not do.
				'flow-root h-full grow-1 overflow-y-auto scroll-smooth pt-4 pr-4 leading-relaxed outline-none',
				{
					verbs: g.verbs,
					syntax: g.colors,
					justified: g.justify,
					'sans-text': g.font === 'sans',
					'mem-mode': g.memMode
				}
			]}
			tabindex="-1"
			{@attach setUpTreebank}>
			{@html data.treebank}
		</article>
		<!-- The word's morphology and its definition describe the same thing, so they
		read as one panel: the morphology bar sits at the top of this column rather
		than in a strip of its own, and stays pinned while the definition scrolls —
		the lemma and parse are the fixed reference you read the entry against.

		At lg and up this element is the static right-hand sidebar, present whether or
		not a word is selected: it is part of the page's layout, so mounting it with
		the first selection would shift the text sideways mid-read. Below lg it is a
		bottom sheet, fixed rather than absolute so the text scrolls behind it, and
		half the viewport tall so there is always readable context above — and there it
		is only present while a word is selected, since a permanent one would eat half
		the screen.

		Its height is fixed rather than capped, so that switching lemmas only swaps
		the contents; a content-sized sheet would resize on every selection, which
		reads as a flicker under the slide. Long entries scroll in the definition
		area, short ones leave space. It hangs below the viewport by its own bottom
		padding, tucking the bottom border and rounded corners out of sight so it
		reads as attached to the edge rather than floating near it, while that
		padding keeps the last line clear of the iOS home indicator. -->
		<!-- max-lg:hidden rather than an {#if}: the desktop sidebar must stay mounted
		at all times, so the mobile sheet's presence is a matter of CSS, and its slide
		lives on the inner {#if g.selected} below. -->
		<aside
			class={[
				'sheet z-30 ml-auto flex flex-col overflow-hidden bg-gray-50',
				// --sheet-pad is both the interior bottom padding and the distance the
				// sheet hangs below the viewport, so the two can't drift apart. Sinking
				// it by exactly its own padding tucks the bottom border and its rounded
				// corners out of sight, leaving the sheet reading as attached to the
				// bottom edge while the padding still keeps the last line clear of it.
				'max-lg:[--sheet-pad:max(0.5rem,env(safe-area-inset-bottom))]',
				// Height grows by the same amount it sinks, so the part still on screen
				// stays a clean 50vh.
				'max-lg:elevated max-lg:fixed max-lg:inset-x-2 max-lg:h-[calc(50vh+var(--sheet-pad))]',
				'max-lg:bottom-[calc(var(--sheet-pad)*-1)] max-lg:pb-[var(--sheet-pad)]',
				'max-lg:rounded-t-lg',
				{ 'max-lg:hidden': !g.selected },
				'lg:max-w-96 lg:min-w-40 lg:grow lg:basis-60 lg:border-l-1 lg:border-l-gray-300'
			]}>
			<!-- Keyed on the selection alone, not on `lemma`. The onlemma handler
			overwrites `lemma` for cross-reference clicks, and an overwritten $derived
			keeps its value rather than following g.selected back to undefined — so
			including it here would hold the sheet open after a deselect. -->
			{#if g.selected}
				<!-- The slide belongs to this {#if}: the panel appearing and disappearing
				is what it animates. The lemma-change fade lives on the {#key} inside, so
				the two never compete for one element's transition.

				A wrapper inside the aside rather than the aside itself: the aside is now
				permanent at lg, so the thing that mounts and unmounts — and therefore the
				thing that can slide — is its contents. It carries the flex column so the
				header stays pinned and the definition scrolls, exactly as before. -->
				<div class="flex h-full flex-col" transition:fly={sheetParams()}>
					<div
						class="flex shrink-0 items-baseline gap-x-2 border-b-1 border-gray-300 bg-gray-100 px-2 py-1 text-xs lg:px-4">
						<Morphology word={g.selected} />
						<!-- Dismissal on mobile: the sheet may well be covering the word
						that opened it, so tapping that word again isn't reachable. -->
						<div class="grow"></div>
						<!-- Neutral rather than the Button default blue: this dismisses the
						sheet, it isn't one of the actions in it. Matches the popover's close. -->
						<Button
							onclick={closeSheet}
							class="shrink-0 text-gray-600 hover:bg-gray-100 active:bg-gray-200 lg:hidden"
							aria-label="close">
							<CloseIcon />
						</Button>
					</div>
					<!-- Keyed so picking another word while the panel is already open fades
					the entry in rather than swapping it instantly.

					The {#key} must stay outside the {#if}, with the transitioning element as
					its direct child: nested the other way round the fade silently never
					fires (sveltejs/svelte#11935 — a transition inside a {#key} wrapping
					another block is skipped). |global because the enclosing {#if g.selected}
					owns the mount, so a local intro would not run here either.

					min-h-0 lets this shrink below its content inside the flex column, so a
					long entry scrolls here instead of pushing the sheet taller. -->
					{#key lemma}
						<div
							in:fade|global={{ duration: 200 }}
							class="min-h-0 grow overflow-y-auto p-2 lg:p-4">
							{#if lemma}
								<Definition {lemma} />
							{/if}
						</div>
					{/key}
				</div>
			{:else}
				<!-- Desktop only, since the mobile sheet is hidden entirely when nothing is
				selected. Says what the empty column is for rather than leaving a bare
				panel the reader has to guess at. -->
				<p class="m-auto max-w-56 p-4 text-center text-sm text-balance text-gray-500">
					Click a word to see its definition and morphology.
				</p>
			{/if}
		</aside>
	</div>
</div>
