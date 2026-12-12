<script lang="ts">
	import './translation.css'
	import type { PageProps } from './$types'
	import g from '#lib/global-state.svelte.js'
	import Nav from '#lib/components/nav.svelte'
	import BackIcon from '~icons/heroicons/arrow-left-16-solid'
	import type { Attachment } from 'svelte/attachments'

	let { data }: PageProps = $props()

	// The same passage in Greek. The two routes take the same {author}/{work}/{page}
	// tail, so the link is the prefix swap and nothing else.
	let readHref = $derived(`/read/${data.urn}`)

	// The endpoint marks a work with no translation rather than 404ing, since that
	// is the ordinary case for 128 of the 180 works that paginate. Reachable by URL
	// even though the nav hides the link, so it needs saying rather than a blank page.
	let empty = $derived(data.translation.includes('data-empty'))

	// The tab title, taken from the heading the endpoint emits rather than the DOM,
	// so it is right in the server-rendered HTML too — which is what a shared link
	// unfurls and what a search engine indexes.
	//
	// Read with a regex rather than DOMParser: this runs during SSR, where there is
	// no DOM, and it is looking for one known element in markup we generate.
	//
	// The heading names the work but not the page ("The Histories", with the book
	// in the pager below), unlike the read route's, which carries both. So the
	// author comes along to tell two works apart in a row of tabs.
	let title = $derived.by(() => {
		const html = data.translation
		const text = (re: RegExp) => html.match(re)?.[1]?.trim()
		const work = text(/<h1[^>]*>([\s\S]*?)<\/h1>/)
		if (!work) return 'Translation'
		const author = text(/<p class="author"[^>]*>([\s\S]*?)<\/p>/)
		return `${[author, work].filter(Boolean).join(', ')} — translation`
	})

	// Footnotes arrive as markup from the endpoint, so they get one delegated
	// listener rather than a component each — Herodotus book 1 alone carries 67.
	//
	// The note text rides on the button's data-note and is written into a single
	// shared popover on demand. The native popover API handles light dismiss and
	// top-layer stacking; anchor positioning is still not in Firefox, so the
	// position is measured from the button's rect instead.
	//
	// Attached to the scroll container, which is also what takes focus and what the
	// notes must follow as it moves.
	const setUpNotes: Attachment<HTMLElement> = scroller => {
		// This element is the scroll container, so the arrow keys, space and PageDown
		// only move the text once it holds focus — and landing on a page to read it
		// is exactly when you want to page down without clicking first. preventScroll
		// so focusing does not itself scroll it into view.
		scroller.focus({ preventScroll: true })

		const pop = document.createElement('div')
		pop.popover = 'auto'
		pop.className = 'note-popover'
		// The text and the tail are separate children so the tail can be positioned
		// against the popover's own box without the note's text flowing around it.
		const body = document.createElement('div')
		const tail = document.createElement('div')
		tail.className = 'note-tail'
		pop.append(body, tail)
		// Appended inside .translation, not on the scroller: every rule for this
		// popover is scoped under .translation in translation.css, so hanging it off
		// the scroller (that element's parent) leaves it with UA styles alone — no
		// border, no tail, centred in the viewport.
		;(scroller.querySelector('.translation') ?? scroller).append(pop)

		// The marker the open note belongs to, so it can be re-anchored while the
		// page moves under it.
		let anchor: HTMLElement | null = null

		const place = () => {
			if (!anchor) return
			const b = anchor.getBoundingClientRect()
			// The scrollport, not the window: the text scrolls inside this element,
			// which starts below the nav. Measuring against innerHeight would treat a
			// marker hidden behind the nav as visible, and one on the last line as
			// past the fold.
			const view = scroller.getBoundingClientRect()

			// The note travels with its marker: once the marker has scrolled out of
			// the text, a note still pinned to the viewport is annotating nothing.
			//
			// The :popover-open check is not redundant — hidePopover throws on an
			// already-closed popover, and a scroll can arrive after a light dismiss.
			if (b.bottom < view.top || b.top > view.bottom) {
				if (pop.matches(':popover-open')) pop.hidePopover()
				return
			}

			const p = pop.getBoundingClientRect()
			// Centred on the marker, then clamped so a note near either edge stays
			// fully on screen.
			const centre = b.left + b.width / 2 - p.width / 2
			const left = Math.min(Math.max(8, centre), innerWidth - p.width - 8)
			// Above by default, below when there is not room within the scrollport —
			// the note should not cover the line it belongs to.
			const above = b.top - view.top > p.height + 12
			pop.style.left = `${left}px`
			pop.style.top = `${above ? b.top - p.height - 8 : b.bottom + 8}px`

			// The tail points back at the marker, which is what ties the note to its
			// crux once the clamp above has pushed the box off-centre. It sits on
			// whichever edge faces the marker, at the marker's own x — clamped to stay
			// on the rounded corners rather than hanging off an end.
			const tip = b.left + b.width / 2 - left
			pop.classList.toggle('below', !above)
			tail.style.left = `${Math.min(Math.max(10, tip), p.width - 10)}px`
		}

		const onClick = (ev: MouseEvent) => {
			const btn = (ev.target as Element).closest<HTMLButtonElement>('button.note')
			if (!btn || !scroller.contains(btn)) return

			body.textContent = btn.dataset.note ?? ''
			anchor = btn
			// Cleared before measuring: left/top from the previously opened note would
			// otherwise constrain where this one can wrap, so it would be measured at
			// the wrong width.
			pop.style.left = pop.style.top = ''
			pop.showPopover()
			place()
		}

		// A note is anchored to a marker in the text, so it has to follow it. Passive
		// and on the scrolling element rather than the window, since that is what
		// moves here — the article inside it does not scroll.
		const onMove = () => place()
		scroller.addEventListener('click', onClick)
		scroller.addEventListener('scroll', onMove, { passive: true })
		addEventListener('resize', onMove)
		// Dropping the anchor on close stops a stray scroll from re-showing a note
		// the reader has dismissed.
		const onToggle = (ev: Event) => {
			if ((ev as ToggleEvent).newState === 'closed') anchor = null
		}
		pop.addEventListener('toggle', onToggle)

		return () => {
			scroller.removeEventListener('click', onClick)
			scroller.removeEventListener('scroll', onMove)
			removeEventListener('resize', onMove)
			pop.removeEventListener('toggle', onToggle)
			pop.remove()
		}
	}
</script>

<svelte:head>
	<title>{title}</title>
</svelte:head>

<div class="flex h-screen flex-col print:h-auto">
	<!-- No reading tools: they all act on treebank words this page does not have. -->
	<Nav tools={false} translation column=".translation" />
	<!-- The scroll container, rather than the article inside it. The article is a
	centred prose-width column (max-w-prose, xl:mx-auto), so when it scrolled
	itself the scrollbar was drawn at the right edge of that column — floating in
	the middle of a wide window instead of against its edge. Scrolling the
	full-width wrapper puts the bar where the window ends.

	It carries the focus and the note listener for the same reason: both belong to
	whatever actually scrolls and is keyed into. outline-none because that focus is
	programmatic and this is a scroll container rather than a control: it is not
	reachable by Tab, so the ring would only ever appear on load, marking something
	the reader did not do. -->
	<div
		class="flex flex-1 overflow-y-auto scroll-smooth outline-none"
		tabindex="-1"
		{@attach setUpNotes}>
		<!-- `.translation` is a direct child so its `& > hgroup` rule reaches the
		heading the endpoint emits; the endpoint returns <hgroup> and <main> as
		siblings for the same reason.

		The gutter lives here rather than on the scroll container above, so it sits
		between the text and the scrollbar instead of between the scrollbar and the
		window. -->
		<article
			class={[
				'translation flow-root h-max w-full pt-4 pr-4',
				{ justified: g.justifyTranslation, 'sans-text': g.font === 'sans' }
			]}>
			<p class="mb-4 ml-[var(--padded-margin-w)]">
				<!-- items-center, not items-baseline: an SVG icon has no text baseline of
				its own, so aligning on one leaves the arrow sitting low. -->
				<a
					href={readHref}
					class="font-sans-sc inline-flex items-center gap-x-1 text-blue-600">
					<BackIcon />
					back to the Greek
				</a>
			</p>
			{#if empty}
				<p class="ml-[var(--padded-margin-w)] text-gray-600">
					No English translation is available for this work.
				</p>
			{:else}
				{@html data.translation}
			{/if}
		</article>
	</div>
</div>
