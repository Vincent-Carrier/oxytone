<script lang="ts">
	import { DropdownMenu } from 'bits-ui'
	import Button from '#lib/components/button.svelte'
	import SettingsIcon from '~icons/heroicons/cog-6-tooth-16-solid'
	import { clear as clearDictionary, populate, status } from '#lib/dictionary.js'

	// The offline dictionary. Read when the menu opens rather than on mount, so
	// an IndexedDB round-trip never sits on the read page's critical path.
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

	const label = 'font-sans-sc block text-xs text-gray-600 lowercase'
</script>

<DropdownMenu.Root onOpenChange={open => open && refresh()}>
	<DropdownMenu.Trigger>
		{#snippet child({ props })}
			<Button {...props}>
				<SettingsIcon />
				<span class="max-sm:sr-only">settings</span>
			</Button>
		{/snippet}
	</DropdownMenu.Trigger>
	<DropdownMenu.Portal>
		<DropdownMenu.Content
			sideOffset={6}
			align="end"
			class={[
				'elevated z-50 flex w-80 flex-col gap-y-2 bg-white p-2',
				'font-sans text-sm text-gray-800'
			]}>
			<div>
				<span class={label}>offline</span>
				<p class="pt-0.5 text-xs text-gray-600">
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
