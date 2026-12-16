<script lang="ts">
	import { DropdownMenu } from 'bits-ui'
	import type { Snippet } from 'svelte'
	import Button from '#lib/components/button.svelte'
	import g, { CASES, DEFAULT_CASE_COLORS } from '#lib/global-state.svelte.js'
	import SettingsIcon from '~icons/heroicons/adjustments-horizontal-16-solid'
	import { clear as clearDictionary, populate, status } from '#lib/dictionary.js'

	// `display` offers the settings for how a text is set, which a page with no
	// text, such as search, has no use for; the offline data is the app's and is
	// always there. `translation` cuts the display settings down to the ones that
	// apply to a page without a treebank: justification and typeface.
	let { display = true, translation = false }: { display?: boolean; translation?: boolean } =
		$props()

	// The offline dictionary. Read when the menu opens rather than on mount, so
	// an IndexedDB round-trip never sits on the read page's critical path.
	let open = $state(false)
	let entries = $state<number>()
	let cognates = $state(0)
	let busy = $state(false)

	async function refresh() {
		const s = await status().catch(() => ({ entries: 0, cognates: 0 }))
		entries = s.entries
		cognates = s.cognates
	}

	async function download() {
		busy = true
		try {
			entries = await populate()
			await refresh()
		} catch {
			// Left as-is: the count stays put and the button remains available to
			// retry. Nothing else in the app depends on this having succeeded.
		} finally {
			busy = false
		}
	}

	// The escape hatch. A service worker cache lives on the reader's device and no
	// deploy can purge it, so there has to be one button that empties everything
	// this app has stored — stale text as well as the dictionary.
	async function clearAll() {
		busy = true
		try {
			await clearDictionary()
			cognates = 0
			for (const key of await caches.keys()) {
				if (key.startsWith('oxytone-')) await caches.delete(key)
			}
			entries = 0
		} finally {
			busy = false
		}
	}

	// These toggles persist across reloads; the write lives next to the state in
	// global-state.svelte.ts, since a value bound with `bind:checked` never
	// reaches an `onCheckedChange` callback here.

	// Memorizing goes line by line, so it is offered only where the text itself is
	// set in lines, drama included. Asked of the layout rather than of `.line`,
	// which prose has too wherever it quotes verse.
	let isVerse = $derived(Boolean(g.content?.matches('.verse, .theater')))

	// Verse ignores justification, so it is not offered there at all.
	let canJustify = $derived(translation || Boolean(g.content?.matches('.prose, .dialogue')))

	// Spelled out for Tailwind, which only generates the classes it can find whole.
	const legend = {
		nom: 'text-nom-700',
		acc: 'text-acc-700',
		dat: 'text-dat-700',
		gen: 'text-gen-700',
		voc: 'text-voc-700'
	}

	const themes = ['system', 'light', 'dark'] as const

	const fonts = [
		{ value: 'serif', label: 'Serif', class: 'font-serif' },
		{ value: 'sans', label: 'Sans', class: 'font-sans' }
	]

	const item = [
		'flex w-full cursor-pointer items-baseline gap-x-2 rounded-sm px-1 py-1 text-left',
		'data-highlighted:bg-blue-50'
	]
</script>

<DropdownMenu.Root bind:open onOpenChange={open => open && refresh()}>
	<DropdownMenu.Trigger>
		{#snippet child({ props })}
			<Button {...props} class={[open && 'bg-blue-100 hover:bg-blue-100']}>
				<SettingsIcon />
				<span class="max-sm:sr-only">settings</span>
			</Button>
		{/snippet}
	</DropdownMenu.Trigger>
	<DropdownMenu.Portal>
		<DropdownMenu.Content
			sideOffset={6}
			align="end"
			collisionPadding={8}
			class={[
				'elevated z-50 w-72 bg-white p-1 font-sans text-xs text-gray-800',
				// What is left of the viewport beside the trigger, as bits-ui measures it.
				'max-h-(--bits-dropdown-menu-content-available-height) overflow-y-auto overscroll-contain'
			]}>
			{#if display}
				<DropdownMenu.RadioGroup bind:value={g.font} aria-label="font">
					{#each fonts as font (font.value)}
						<DropdownMenu.RadioItem
							value={font.value}
							closeOnSelect={false}
							class={item}>
							{#snippet children({ checked })}
								<span class={[font.class, 'grow text-sm']}
									>Alegreya {font.label}</span>
								{@render check(checked)}
							{/snippet}
						</DropdownMenu.RadioItem>
					{/each}
				</DropdownMenu.RadioGroup>

				<DropdownMenu.Separator class="my-1 border-t border-gray-200" />

				{#if canJustify}
					<DropdownMenu.CheckboxItem
						bind:checked={
							() => (translation ? g.justifyTranslation : g.justify),
							val => {
								if (translation) g.justifyTranslation = val
								else g.justify = val
							}
						}
						closeOnSelect={false}
						class={item}>
						{#snippet children({ checked })}
							{@render row('justify', checked, 'Aligns prose to both margins.')}
						{/snippet}
					</DropdownMenu.CheckboxItem>
				{/if}

				{#if !translation}
					<DropdownMenu.CheckboxItem
						bind:checked={g.colors}
						closeOnSelect={false}
						class={item}>
						{#snippet children({ checked })}
							{@render row(
								'colors',
								checked,
								'Colours each word according to its case.'
							)}
						{/snippet}
					</DropdownMenu.CheckboxItem>
					{@render caseColors()}

					<DropdownMenu.CheckboxItem
						bind:checked={g.verbs}
						closeOnSelect={false}
						class={item}>
						{#snippet children({ checked })}
							{@render row(
								'verbs',
								checked,
								'Shows each verb in bold, including infinitives and participles.'
							)}
						{/snippet}
					</DropdownMenu.CheckboxItem>

					<DropdownMenu.CheckboxItem
						bind:checked={g.smoothBreathings}
						closeOnSelect={false}
						class={item}>
						{#snippet children({ checked })}
							{@render row('smooth breathings', checked)}
						{/snippet}
					</DropdownMenu.CheckboxItem>

					{#if isVerse}
						<DropdownMenu.CheckboxItem
							bind:checked={g.memMode}
							closeOnSelect={false}
							class={item}>
							{#snippet children({ checked })}
								{@render row(
									'memorize',
									checked,
									'Hides everything but the first letter of each line.'
								)}
							{/snippet}
						</DropdownMenu.CheckboxItem>
					{/if}
				{/if}

				<DropdownMenu.Separator class="my-1 border-t border-gray-200" />
			{/if}

			<div class="px-1 py-1">
				<span class="font-sans-sc block lowercase">theme</span>
			</div>
			<DropdownMenu.RadioGroup bind:value={g.theme} aria-label="theme">
				{#each themes as theme (theme)}
					<DropdownMenu.RadioItem value={theme} closeOnSelect={false} class={item}>
						{#snippet children({ checked })}
							<span class="grow">{theme}</span>
							{@render check(checked)}
						{/snippet}
					</DropdownMenu.RadioItem>
				{/each}
			</DropdownMenu.RadioGroup>

			<DropdownMenu.Separator class="my-1 border-t border-gray-200" />

			<div class="px-1 py-1">
				<span class="font-sans-sc block lowercase">offline</span>
				<p class="text-[0.65rem] text-gray-600">
					{#if entries === undefined}
						Checking the dictionary…
					{:else if entries > 0}
						{entries.toLocaleString()} Wiktionary entries stored{cognates
							? `, ${cognates.toLocaleString()} with cognates`
							: ''}. These work without a connection; LSJ always needs one.
					{:else}
						Store the Wiktionary dictionary (about 650 KB) so definitions work without a
						connection.
					{/if}
				</p>
				<div class="flex flex-wrap gap-x-1 pt-1">
					{#if entries === 0}
						<!-- inert rather than disabled: it is what button.svelte greys out. -->
						<Button onclick={download} inert={busy}>
							{busy ? 'downloading…' : 'download dictionary'}
						</Button>
					{/if}
					<Button onclick={clearAll} inert={busy} danger>clear offline data</Button>
				</div>
			</div>
		</DropdownMenu.Content>
	</DropdownMenu.Portal>
</DropdownMenu.Root>

{#snippet row(label: string, checked: boolean, help?: string, below?: Snippet)}
	<div class="flex w-full items-baseline gap-x-2">
		<div class="grow">
			<div class="font-sans-sc lowercase">{label}</div>
			{#if help}
				<p class="text-[0.65rem] text-gray-600">{help}</p>
			{/if}
			{@render below?.()}
		</div>
		{@render check(checked)}
	</div>
{/snippet}

{#snippet check(checked: boolean)}
	<span class="w-4 shrink-0 self-center text-right text-blue-700">{checked ? '✓' : ''}</span>
{/snippet}

<!-- The key to what the colors toggle does, so it sits right under it, with a
picker beside each case. Outside the checkbox item rather than inside it: a click
on a picker would otherwise toggle colouring too. The names are abbreviated to
the forms a reader already knows from a grammar, which is what lets all five fit
on one line. -->
{#snippet caseColors()}
	<div class="flex items-center gap-x-1 px-1 pt-1 pb-1">
		<div
			class="font-sans-sc flex grow justify-between text-[0.65rem] font-bold whitespace-nowrap lowercase">
			{#each CASES as c (c)}
				<label class={['flex cursor-pointer items-center gap-x-1', legend[c]]}>
					{c}.
					<input
						type="color"
						value={g.caseColors[c] ?? DEFAULT_CASE_COLORS[c]}
						oninput={e => (g.caseColors[c] = e.currentTarget.value)}
						aria-label="{c}. colour"
						class={[
							'size-3.5 cursor-pointer rounded-xs border-0 bg-transparent p-0',
							'[&::-webkit-color-swatch-wrapper]:p-0',
							'[&::-webkit-color-swatch]:rounded-xs [&::-webkit-color-swatch]:border-none',
							'[&::-moz-color-swatch]:rounded-xs [&::-moz-color-swatch]:border-none'
						]} />
				</label>
			{/each}
		</div>
		<!-- Hidden rather than left out while nothing is customised, so the legend
		keeps its width when the button appears. -->
		<Button
			onclick={() => (g.caseColors = {})}
			class={['text-[0.65rem]', Object.keys(g.caseColors).length === 0 && 'invisible']}>
			reset
		</Button>
	</div>
{/snippet}
