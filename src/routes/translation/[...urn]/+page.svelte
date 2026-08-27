<script lang="ts">
	import './translation.css'
	import type { PageProps } from './$types'
	import Nav from '$lib/components/nav.svelte'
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
	// Attached to the scroll container rather than the article, so `contains` still
	// covers every note while the popover it appends is positioned against the
	// element that actually scrolls.
	const setUpNotes: Attachment<HTMLElement> = article => {
		// This element is the scroll container, so the arrow keys, space and PageDown
		// only move the text once it holds focus — and landing on a page to read it
		// is exactly when you want to page down without clicking first. preventScroll
		// so focusing does not itself scroll it into view.
		article.focus({ preventScroll: true })

		const pop = document.createElement('div')
		pop.popover = 'auto'
		pop.className = 'note-popover'
		article.append(pop)

		const onClick = (ev: MouseEvent) => {
			const btn = (ev.target as Element).closest<HTMLButtonElement>('button.note')
			if (!btn || !article.contains(btn)) return

			pop.textContent = btn.dataset.note ?? ''
			pop.showPopover()

			// Measured after showing, so the popover has its final size. Anchored on the
			// marker's own centre and clamped to the viewport, so a note near either
			// edge stays fully on screen without drifting away from what it annotates.
			const b = btn.getBoundingClientRect()
			const p = pop.getBoundingClientRect()
			const centre = b.left + b.width / 2 - p.width / 2
			const left = Math.min(Math.max(8, centre), innerWidth - p.width - 8)
			// Above by default, below when there is not room — the note should not
			// cover the line it belongs to.
			const above = b.top > p.height + 12
			pop.style.left = `${left}px`
			pop.style.top = `${above ? b.top - p.height - 8 : b.bottom + 8}px`
		}

		article.addEventListener('click', onClick)
		return () => {
			article.removeEventListener('click', onClick)
			pop.remove()
		}
	}
</script>

<svelte:head>
	<title>{title}</title>
</svelte:head>

<div class="flex h-screen flex-col print:h-auto">
	<!-- No reading tools: they all act on treebank words this page does not have. -->
	<Nav tools={false} />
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
		<article class="translation flow-root h-max w-full pt-4 pr-4">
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
