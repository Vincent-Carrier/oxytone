<script lang="ts" module>
	export type Suggestion = { value: string; label: string; detail?: string }
</script>

<script lang="ts">
	import { Combobox } from 'bits-ui'
	import type { ClassValue } from 'svelte/elements'

	// A text input that offers suggestions as it is typed in. Two ways to use it:
	//
	// - `name` submits whatever is in the box, picked or typed, as a lemma is: a
	//   suggestion is only a shortcut to spelling one.
	// - `value` holds the picked suggestion's value, for a choice that only makes
	//   sense from the list, such as a work. Emptying the box clears it.
	//
	// `suggest` is called on every keystroke and may be async; a slow answer to an
	// earlier keystroke never replaces a newer one.
	type Props = {
		suggest: (text: string) => Suggestion[] | Promise<Suggestion[]>
		value?: string
		text?: string
		name?: string
		id?: string
		placeholder?: string
		lang?: string
		class?: ClassValue
	}
	let {
		suggest,
		value = $bindable(''),
		text = '',
		name,
		id,
		placeholder,
		lang,
		class: klass
	}: Props = $props()

	let items = $state<Suggestion[]>([])
	let open = $state(false)
	let latest = 0

	async function update(q: string) {
		let n = ++latest
		let found = await suggest(q)
		if (n !== latest) return
		items = found
		open = found.length > 0
	}

	function onInput(ev: Event) {
		let q = (ev.currentTarget as HTMLInputElement).value
		if (!q.trim()) value = ''
		update(q)
	}
</script>

<!-- allowDeselect off: picking the current choice again would otherwise clear the
value while leaving its label in the box, so a box reading "Thucydides" would
search the whole corpus. -->
<Combobox.Root type="single" bind:value bind:open {items} inputValue={text} allowDeselect={false}>
	<Combobox.Input
		{id}
		{name}
		{placeholder}
		{lang}
		autocomplete="off"
		spellcheck="false"
		oninput={onInput}
		onfocus={(ev: FocusEvent) => update((ev.currentTarget as HTMLInputElement).value)}
		class={[
			'border-b border-gray-400 bg-transparent px-1 disabled:border-gray-200 disabled:text-gray-400',
			// A width of its own only when the caller gives none: two width classes
			// would leave the winner to the order Tailwind emits them in.
			klass ?? 'w-48'
		]} />
	<Combobox.Portal>
		<Combobox.Content
			sideOffset={2}
			align="start"
			class="z-50 max-h-72 min-w-48 overflow-y-auto rounded-sm border border-gray-300 bg-white py-1 shadow-md">
			{#each items as item (item.value)}
				<Combobox.Item
					value={item.value}
					label={item.label}
					class="flex cursor-pointer items-baseline justify-between gap-x-4 px-2 py-0.5 data-highlighted:bg-blue-50">
					<span {lang}>{item.label}</span>
					{#if item.detail}
						<span class="font-sans text-xs text-gray-500">{item.detail}</span>
					{/if}
				</Combobox.Item>
			{/each}
		</Combobox.Content>
	</Combobox.Portal>
</Combobox.Root>
