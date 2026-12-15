<script lang="ts">
	import { Popover } from 'bits-ui'
	import { lemma } from '#lib/word.js'
	import { page } from '$app/state'
	import { PUBLIC_BASEX_URL } from '$app/env/public'
	import Button from '#lib/components/button.svelte'
	import g from '#lib/global-state.svelte.js'
	import { SvelteURLSearchParams } from 'svelte/reactivity'
	import StudentIcon from '~icons/heroicons/academic-cap-16-solid'
	import DownloadIcon from '~icons/heroicons/arrow-down-16-solid'
	import CloseIcon from '~icons/heroicons/x-mark-16-solid'

	let segments = page.url.pathname.split('/')
	let count = $derived(g.selection.size)
	let lemmas = $derived([...g.selection].map(w => lemma(w)).filter(Boolean))
	let searchParams = $derived(
		new SvelteURLSearchParams([
			['author', segments[2]],
			['work', segments[3]],
			...lemmas.map(l => ['w', l])
		])
	)

	// The menu being open is flashcard mode: clicking words adds them to the deck
	// only while the reader can see the deck they are building.
	function setOpen(open: boolean) {
		g.selecting = open
		if (!open) clear()
	}

	function clear() {
		for (const w of g.selection) w.removeAttribute('selected')
		g.selection.clear()
	}
</script>

<div class="max-md:hidden">
	<Popover.Root bind:open={() => g.selecting, setOpen}>
		<Popover.Trigger>
			{#snippet child({ props })}
				<Button {...props} class={[g.selecting && 'bg-blue-100 hover:bg-blue-100']}>
					<StudentIcon />
					flashcards
				</Button>
			{/snippet}
		</Popover.Trigger>
		<Popover.Portal>
			<!-- Pinned: the reader builds the deck by clicking words in the text, so a
			click outside, or Escape, must not close it and throw the deck away. Focus
			stays on the text for the same reason, which keeps the arrow keys
			scrolling it. -->
			<Popover.Content
				sideOffset={6}
				align="end"
				collisionPadding={8}
				interactOutsideBehavior="ignore"
				escapeKeydownBehavior="ignore"
				trapFocus={false}
				onOpenAutoFocus={e => e.preventDefault()}
				class={[
					'elevated z-50 flex w-72 flex-col gap-y-2 bg-white p-2',
					'font-sans text-xs text-gray-800'
				]}>
				<div class="flex items-baseline gap-x-2">
					<span class="font-sans-sc grow text-gray-600 lowercase">flashcards</span>
					<Button
						onclick={() => setOpen(false)}
						class="shrink-0 text-gray-600 hover:bg-gray-100"
						aria-label="close">
						<CloseIcon />
					</Button>
				</div>

				<p class="text-gray-600">
					Click words in the text to add them to a deck. Each card has the lemma on its
					front and the full LSJ definition on its back. The deck imports into Anki or any
					software that reads the Anki format.
				</p>

				{#if count > 0}
					<p class="font-serif text-sm">{lemmas.join(', ')}</p>
				{/if}

				<div class="flex flex-wrap items-baseline gap-x-1">
					<Button
						inert={count === 0}
						href={`${PUBLIC_BASEX_URL}flashcards?${searchParams}`}
						download="greek-flashcards.csv"
						onclick={() => setOpen(false)}>
						<DownloadIcon />
						{`export ${count} word${count === 1 ? '' : 's'}`}
					</Button>
					<div class="grow"></div>
					<Button onclick={clear} inert={count === 0} danger>clear</Button>
				</div>
			</Popover.Content>
		</Popover.Portal>
	</Popover.Root>
</div>
