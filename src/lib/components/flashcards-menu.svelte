<script lang="ts">
	import { Popover } from 'bits-ui'
	import { lemma } from '#lib/word.js'
	import { page } from '$app/state'
	import { dataUrl } from '#lib/api.js'
	import Button from '#lib/components/button.svelte'
	import g from '#lib/global-state.svelte.js'
	import StudentIcon from '~icons/heroicons/academic-cap-16-solid'
	import DownloadIcon from '~icons/heroicons/arrow-down-16-solid'
	import CloseIcon from '~icons/heroicons/x-mark-16-solid'
	import DragIcon from '~icons/heroicons/bars-2-16-solid'
	import CollapseIcon from '~icons/heroicons/chevron-up-16-solid'
	import ExpandIcon from '~icons/heroicons/chevron-down-16-solid'

	let segments = page.url.pathname.split('/')
	let count = $derived(g.selection.size)
	let lemmas = $derived([...g.selection].map(w => lemma(w)).filter(Boolean))

	// An Anki-importable deck of the selected lemmas. Each row is a Basic note:
	// Front = lemma, Back = the definition the sidebar shows, tagged with the
	// work. The leading #-directives tell Anki how to read the file:
	// tab-separated, HTML enabled, Basic note type, target deck, and which column
	// holds the tags. Built here from the definitions the reader can already
	// fetch, which the service worker also answers offline.
	let exporting = $state(false)

	async function exportDeck() {
		exporting = true
		try {
			const tags = `author-${segments[2]} work-${segments[3]}`
			const rows = await Promise.all(
				lemmas.map(async lemma => {
					const res = await fetch(dataUrl(`define/${encodeURIComponent(lemma)}`))
					if (!res.ok) throw new Error(`${res.status} ${res.statusText} for ${res.url}`)
					return [lemma, await res.text(), tags].map(field).join('\t')
				})
			)
			const directives = [
				'#separator:Tab',
				'#html:true',
				'#notetype:Basic',
				'#deck:Greek Vocabulary',
				'#tags column:3'
			]
			const csv = [...directives, ...rows].join('\n') + '\n'
			const a = document.createElement('a')
			a.href = URL.createObjectURL(new Blob([csv], { type: 'text/csv;charset=utf-8' }))
			a.download = 'greek-flashcards.csv'
			a.click()
			URL.revokeObjectURL(a.href)
			setOpen(false)
		} finally {
			exporting = false
		}
	}

	// A field holding the separator, a quote or a line break is quoted, with its
	// quotes doubled, as Anki reads CSV.
	function field(value: string) {
		return /[\t"\r\n]/.test(value) ? `"${value.replaceAll('"', '""')}"` : value
	}

	// The menu being open is flashcard mode: clicking words adds them to the deck
	// only while the reader can see the deck they are building.
	function setOpen(open: boolean) {
		g.selecting = open
		if (!open) {
			clear()
			moved = null
		}
	}

	function clear() {
		for (const w of g.selection) w.removeAttribute('selected')
		g.selection.clear()
	}

	function remove(w: WordElement) {
		w.removeAttribute('selected')
		g.selection.delete(w)
	}

	// The help text and the word list fold away, leaving the header and the
	// export: the menu hangs over the definition sidebar while it is open.
	let collapsed = $state(false)

	// Set once the menu is dragged, which takes it from anchored under its button
	// to fixed at these coordinates. floating-ui would otherwise re-position it on
	// every resize, snapping it back as the list grows.
	let moved = $state<{ x: number; y: number } | null>(null)

	function startDrag(event: PointerEvent) {
		if ((event.target as HTMLElement).closest('button')) return
		event.preventDefault()

		const box = (event.currentTarget as HTMLElement).closest('[data-flashcards]')!
		const start = box.getBoundingClientRect()
		const origin = { x: event.clientX, y: event.clientY }
		const from = moved ?? { x: start.x, y: start.y }

		// Clamped so the header, and with it the handle, can never leave the screen.
		const move = (e: PointerEvent) => {
			moved = {
				x: Math.min(
					Math.max(from.x + e.clientX - origin.x, 8),
					innerWidth - start.width - 8
				),
				y: Math.min(Math.max(from.y + e.clientY - origin.y, 8), innerHeight - 40)
			}
		}
		const up = () => {
			removeEventListener('pointermove', move)
			removeEventListener('pointerup', up)
		}
		addEventListener('pointermove', move)
		addEventListener('pointerup', up)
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
				<!-- Through `child` because Popover.Content drops a `style` prop, and a
				dragged menu needs its own coordinates. The wrapper's transform goes
				too: a transformed ancestor becomes the containing block of
				`position: fixed`. -->
				{#snippet child({ props, wrapperProps })}
					{const wrapStyle = $derived((wrapperProps as { style?: string }).style ?? '')}
					{const style = $derived((props as { style?: string }).style ?? '')}
					<div
						{...wrapperProps}
						style={moved ? 'position:static;transform:none;min-width:0' : wrapStyle}>
						<div
							{...props}
							data-flashcards
							style={moved
								? `${style};position:fixed;left:${moved.x}px;top:${moved.y}px;margin:0`
								: style}>
							<!-- svelte-ignore a11y_no_static_element_interactions -->
							<div
								onpointerdown={startDrag}
								class="flex cursor-grab items-center gap-x-1 active:cursor-grabbing">
								<DragIcon class="text-gray-400" />
								<span class="font-sans-sc grow text-gray-600 lowercase"
									>flashcards</span>
								<Button
									onclick={() => (collapsed = !collapsed)}
									class="shrink-0 text-gray-600 hover:bg-gray-100"
									aria-expanded={!collapsed}
									aria-label={collapsed ? 'expand' : 'collapse'}>
									{#if collapsed}<ExpandIcon />{:else}<CollapseIcon />{/if}
								</Button>
								<Button
									onclick={() => setOpen(false)}
									class="shrink-0 text-gray-600 hover:bg-gray-100"
									aria-label="close">
									<CloseIcon />
								</Button>
							</div>

							{#if !collapsed}
								<p class="text-gray-600">
									Click words in the text to add them to a deck. Each card has the
									lemma on its front and the full LSJ definition on its back. The
									deck imports into Anki or any software that reads the Anki
									format.
								</p>

								{#if count > 0}
									<ul
										class="max-h-48 overflow-y-auto overscroll-contain border-y border-gray-200 py-1">
										{#each g.selection as w (w)}
											<li class="flex items-center gap-x-1">
												<span class="grow font-sans text-sm"
													>{lemma(w) ?? w.textContent}</span>
												<Button
													onclick={() => remove(w)}
													class="shrink-0 text-gray-500 hover:bg-gray-100"
													aria-label="remove {lemma(w) ?? w.textContent}">
													<CloseIcon />
												</Button>
											</li>
										{/each}
									</ul>
								{/if}
							{/if}

							<div class="flex flex-wrap items-baseline gap-x-1">
								<Button inert={count === 0 || exporting} onclick={exportDeck}>
									<DownloadIcon />
									{`export ${count} word${count === 1 ? '' : 's'}`}
								</Button>
								<div class="grow"></div>
								<Button onclick={clear} inert={count === 0} danger>clear</Button>
							</div>
						</div>
					</div>
				{/snippet}
			</Popover.Content>
		</Popover.Portal>
	</Popover.Root>
</div>
