<script lang="ts">
	import { browser } from '$app/env'
	import { dataUrl } from '#lib/api.js'
	import '#lib/components/ref.svelte'
	import ky from 'ky'
	import ExternalIcon from '~icons/heroicons/arrow-top-right-on-square-16-solid'
	import { cognatesFor, cognatesHtml } from '#lib/dictionary.js'
	import './definition.css'

	type Props = { lemma: string }

	let { lemma }: Props = $props()

	// Cognates come from the offline dictionary rather than the server, so this is
	// a local lookup that resolves whether or not there is a network. Undefined
	// for the ~half of lemmas with no etymology worth showing.
	let cognates = $derived(cognatesFor(lemma).catch(() => undefined))

	type Source = { source: string; html: string }

	async function fetchDefinition(lemma: string): Promise<string> {
		const res = await fetch(dataUrl(`define/${encodeURIComponent(lemma)}`))
		if (!res.ok) throw new Error(`${res.status} ${res.statusText} for ${res.url}`)
		return await res.text()
	}

	// The endpoint returns one <section data-source> per dictionary; split them so
	// each can be followed by its own external link. DOMParser is browser-only, so
	// during SSR (and if the markup ever arrives without sections) fall back to
	// emitting the fragment as a single block.
	function parseSources(definition: string): Source[] {
		if (!definition.trim()) return []
		if (!browser) return [{ source: 'lsj', html: definition }]
		const doc = new DOMParser().parseFromString(definition, 'text/html')
		const sections = [...doc.querySelectorAll('section.source')]
		// A lemma neither dictionary has comes back as a bare `<div/>`.
		if (sections.length === 0)
			return doc.body.textContent.trim() ? [{ source: 'lsj', html: definition }] : []
		return sections.map(el => ({
			source: el.getAttribute('data-source') ?? 'lsj',
			html: el.outerHTML
		}))
	}
</script>

{#if lemma && /\p{L}+/u.test(lemma)}
	{#await fetchDefinition(lemma)}
		<!-- Held invisible for the first 150ms (see .skeleton in definition.css), so
		     it only appears when a lookup is actually slow. The usual 30-60ms answer
		     would otherwise flicker a placeholder in and out on nearly every word.

		     Enough lines to fill a panel, at an even rhythm, leaving the remainder as
		     a gap at the bottom; stretched to full height they read as a grid rather
		     than text. The ragged widths read as prose, the short ones landing where
		     a sense ends. -->
		<div class="skeleton" aria-busy="true" aria-label="Loading definition">
			<div class="skeleton-label"></div>
			<div class="skeleton-lines">
				<div class="skeleton-line w-11/12"></div>
				<div class="skeleton-line w-4/5"></div>
				<div class="skeleton-line w-9/12"></div>
				<div class="skeleton-line w-full"></div>
				<div class="skeleton-line w-5/6"></div>
				<div class="skeleton-line w-2/3"></div>
				<div class="skeleton-line w-11/12"></div>
				<div class="skeleton-line w-3/4"></div>
			</div>
		</div>
	{:then definition}
		{const sources = $derived(parseSources(definition))}
		<div>
			<!-- Neither dictionary has the word, so the panel would otherwise be blank:
			     the lemma at least tells the reader what the word is a form of. -->
			{#if sources.length === 0}
				<div class="font-bold text-gray-800">{lemma}</div>
			{/if}
			{#each sources as { source, html } (source)}
				<!-- Each source section renders with its own external link at the bottom,
				     rather than one shared row of links for the whole panel. -->
				{@html html}
				<div class="mb-2">
					{#if source === 'wiktionary'}
						<!-- Under the Wiktionary senses, since that is where the etymology
						     comes from. Awaited separately from the definition: the cognates
						     live in IndexedDB, so they resolve in a millisecond or not at
						     all, and a lemma can have one without the other. -->
						{#await cognates then found}
							{#if found}
								{@html cognatesHtml(found)}
							{/if}
						{/await}
						{@render validatedLink('wiktionary.org', 'https://en.wiktionary.org/wiki/')}
					{:else}
						<!-- Unchecked: lsj.gr answers any server-side request with a 403,
						     and this section only exists because LSJ has the entry. -->
						{@render externalLink('lsj.gr', 'https://lsj.gr/wiki/')}
					{/if}
				</div>
			{/each}
		</div>
	{:catch}
		<!-- Distinguishes a failed lookup from a lemma that genuinely has no entry,
		     which is what an empty panel would read as. -->
		<p class="definition-error">Could not load this definition.</p>
	{/await}
{/if}

{#snippet externalLink(text: string, baseUrl: string, disabled = false)}
	<a
		target="_blank"
		href={disabled ? undefined : `${baseUrl}${lemma}`}
		class={['source-link', disabled ? 'text-gray-600' : 'text-blue-600']}>
		<span class="underline">{text}</span>
		<ExternalIcon />
	</a>
{/snippet}

<!-- An external link greyed out unless the target actually exists. A link built
     by string concatenation can land on a Wiktionary 404, often enough to be
     worth checking. The HEAD goes through /validate because the site allows no
     cross-origin request. -->
{#snippet validatedLink(text: string, baseUrl: string)}
	{const searchParams = $derived(new URLSearchParams({ url: `${baseUrl}${lemma}` }))}
	{#await ky.head(`/validate?${searchParams}`, { fetch, retry: 0 })}
		{@render externalLink(text, baseUrl)}
	{:then}
		{@render externalLink(text, baseUrl)}
	{:catch}
		{@render externalLink(text, baseUrl, true)}
	{/await}
{/snippet}
