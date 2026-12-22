<script lang="ts">
	import type { PageProps } from './$types'
	import type { Field, Hit, Work } from './+page.js'
	import { goto } from '$app/navigation'
	import { SvelteURLSearchParams } from 'svelte/reactivity'
	import Nav from '#lib/components/nav.svelte'
	import Button from '#lib/components/button.svelte'
	import Autocomplete, { type Suggestion } from '#lib/components/autocomplete.svelte'
	import { dataUrl, json } from '#lib/api.js'
	import Tooltip from '#lib/components/tooltip.svelte'
	import InfoIcon from '~icons/heroicons/information-circle-16-solid'
	import SearchIcon from '~icons/heroicons/magnifying-glass-16-solid'
	import SpinnerIcon from '~icons/heroicons/arrow-path-16-solid'
	import { navigating } from '$app/state'

	let { data }: PageProps = $props()

	// What the form calls each field; the endpoint's names are the attributes'.
	const labels: Record<string, string> = {
		lemma: 'lemma',
		relation: 'relation',
		pos: 'part of speech'
	}

	// Follows the URL, so stepping back to a search without a dependant disables
	// the row again. Writable, for the checkbox.
	let withDependant = $derived(
		Object.keys(data.params).some(k => k === 'd' || k.startsWith('d.'))
	)

	// Grouped by author id rather than name: a handful of names are shared by
	// distinct authors in the TLG.
	let authors = $derived(
		Object.entries(Object.groupBy(data.vocabulary.works, w => w.work.split('/')[0])).map(
			([id, works]) => ({ id, name: works![0].author, works: works as Work[] })
		)
	)

	// Matched as syn:key matches lemmas on the server, without accents or case, so
	// "thucydides" finds Thucydides and "anabasis" finds Anabasis.
	const fold = (s: string) =>
		s.normalize('NFD').replace(/\p{M}/gu, '').toLowerCase().replaceAll('ς', 'σ')

	const lemmas = async (q: string): Promise<Suggestion[]> => {
		if (!q.trim()) return []
		let found = await fetch(dataUrl('search/lemmas', { q })).then(res =>
			json<{ lemma: string; count: number }[]>(res)
		)
		return found.map(l => ({
			value: l.lemma,
			label: l.lemma,
			detail: l.count.toLocaleString()
		}))
	}

	// The scope is one parameter, an author id or a work id, but it is picked in two
	// boxes: the author narrows the works on offer, and picking a work fills in its
	// author. Picking a different author drops a work that is not theirs.
	let author = $derived(data.params.scope?.split('/')[0] ?? '')
	let work = $derived(data.params.scope?.includes('/') ? data.params.scope : '')
	let scope = $derived(work || author)

	const authorName = (id: string) => authors.find(a => a.id === id)?.name ?? ''
	const workTitle = (id: string) => data.vocabulary.works.find(w => w.work === id)?.title ?? ''

	const authorSuggestions = (q: string): Suggestion[] =>
		authors
			.filter(a => fold(a.name).includes(fold(q)))
			.slice(0, 50)
			.map(a => ({
				value: a.id,
				label: a.name,
				detail: a.works.length > 1 ? `${a.works.length} works` : undefined
			}))

	const workSuggestions = (q: string): Suggestion[] =>
		(authors.find(a => a.id === author)?.works ?? data.vocabulary.works)
			.filter(w => fold(`${w.title} ${author ? '' : w.author}`).includes(fold(q)))
			.slice(0, 50)
			.map(w => ({ value: w.work, label: w.title, detail: author ? undefined : w.author }))

	// Empty fields are left out of the URL: every select defaults to "any", and a
	// search with a dozen `h.case=` in it is unreadable when shared.
	function submit(ev: SubmitEvent) {
		ev.preventDefault()
		let form = new FormData(ev.currentTarget as HTMLFormElement)
		let params = new SvelteURLSearchParams()
		for (let [k, v] of form)
			if (typeof v === 'string' && (v.trim() || k === 'd')) params.set(k, v)
		goto(`?${params}`)
	}

	function pageHref(n: number) {
		let params = new SvelteURLSearchParams(data.params)
		params.set('page', String(n))
		return `?${params}`
	}

	function readHref(h: Hit) {
		let path = h.page ? `${h.work}/${h.page}` : h.work
		return `/read/${path}${h.cite ? `#${h.cite}` : ''}`
	}

	// A search or a page of results being loaded: either is a navigation to this
	// route, and the results it replaces would otherwise sit there looking current.
	let searching = $derived(navigating.to?.url.pathname === '/search')

	let page = $derived(Number(data.params.page ?? 1))
	let pages = $derived(data.results ? Math.ceil(data.results.total / data.results.pageSize) : 0)
	let first = $derived(data.results ? (page - 1) * data.results.pageSize + 1 : 0)
</script>

{#snippet word(side: 'h' | 'd')}
	<!-- A disabled fieldset disables every control in it, and disabled controls
	are not submitted: an unticked dependant drops out of the search whole. Except
	in its legend, which is why the checkbox that enables it can live there. -->
	<fieldset
		disabled={side === 'd' && !withDependant}
		class="card flex min-w-0 flex-col gap-y-1 p-3">
		<legend class="font-sans-sc px-1 lowercase">
			{#if side === 'd'}
				<label class="flex items-baseline gap-x-2">
					<input type="checkbox" class="translate-y-[2px]" bind:checked={withDependant} />
					with a dependant
				</label>
			{:else}
				word
			{/if}
		</legend>
		{#if side === 'd'}
			<input type="hidden" name="d" value="" />
		{/if}
		{#each data.vocabulary.fields as f (f.name)}
			{@render field(side, f)}
		{/each}
	</fieldset>
{/snippet}

{#snippet field(side: 'h' | 'd', f: Field)}
	{const name = $derived(`${side}.${f.name}`)}
	<!-- A fixed label width, wide enough for "part of speech", lines the fields
	up in a column across the rows. -->
	<div class="flex items-baseline gap-x-3">
		<label
			for={name}
			class="font-sans-sc w-32 shrink-0 text-right text-sm text-gray-600 lowercase">
			{labels[f.name] ?? f.name}
		</label>
		{#if f.values.length}
			<select
				id={name}
				{name}
				value={data.params[name] ?? ''}
				class="w-full min-w-0 disabled:text-gray-400">
				<option value=""></option>
				{#each f.values as v (v.value)}
					<option value={v.value}>{v.label}</option>
				{/each}
			</select>
		{:else}
			<Autocomplete
				id={name}
				{name}
				text={data.params[name] ?? ''}
				lang="grc"
				suggest={lemmas}
				class="w-full min-w-0" />
		{/if}
	</div>
{/snippet}

<svelte:head>
	<title>Corpus Search — Oxytone</title>
</svelte:head>

<Nav tools={false} centered />

<main class="mx-auto mt-6 mb-12 max-w-4xl px-4 sm:px-8">
	<h1 class="font-sc mb-4 text-3xl">Corpus Search</h1>

	<form onsubmit={submit} class="flex flex-col gap-4">
		<div class="grid items-start gap-4 sm:grid-cols-2">
			{@render word('h')}
			{@render word('d')}
		</div>

		<div class="flex flex-wrap items-baseline gap-x-6 gap-y-2">
			<input type="hidden" name="scope" value={scope} />
			<label class="flex items-baseline gap-x-2">
				<span class="font-sans-sc lowercase">author</span>
				<Autocomplete
					text={authorName(author)}
					suggest={authorSuggestions}
					bind:value={
						() => author,
						v => {
							author = v
							if (v && work && !work.startsWith(`${v}/`)) work = ''
						}
					} />
			</label>
			<label class="flex items-baseline gap-x-2">
				<span class="font-sans-sc lowercase">work</span>
				<Autocomplete
					text={workTitle(work)}
					suggest={workSuggestions}
					bind:value={
						() => work,
						v => {
							work = v
							if (v) author = v.split('/')[0]
						}
					} />
			</label>
		</div>
		<div class="flex flex-wrap items-baseline gap-x-6 gap-y-2">
			<!-- A work dated across two centuries counts for both, so "from" and "to"
			can name the same century. -->
			{#each ['from', 'to'] as bound (bound)}
				<label class="flex items-baseline gap-x-2">
					<span class="font-sans-sc lowercase">{bound}</span>
					<select name={bound} value={data.params[bound] ?? ''}>
						<option value=""></option>
						{#each data.vocabulary.centuries as c (c.value)}
							<option value={c.value}>{c.label}</option>
						{/each}
					</select>
				</label>
			{/each}
		</div>
		<div class="flex flex-wrap items-center gap-x-6 gap-y-2">
			<!-- Centred rather than baseline-aligned: the tooltip's trigger holds only an
			icon, so its baseline is the icon's bottom edge, which lifts it above the text. -->
			<div class="flex items-center gap-x-1">
				<label class="font-sans-sc flex items-baseline gap-x-2 lowercase">
					<input
						type="checkbox"
						class="translate-y-[2px]"
						name="manual"
						value="true"
						checked={data.params.manual === 'true'} />
					manually annotated only
				</label>
				<!-- Beside the label rather than in it: the trigger is a button, and a click
				on it would otherwise also toggle the checkbox. -->
				<Tooltip class="w-72">
					<InfoIcon class="text-gray-500" />
					<span class="sr-only">about manual annotation</span>
					{#snippet tooltip()}
						<p>
							Only search sentences whose syntax and morphology were annotated by
							hand: about 78,000 sentences, or 7% of the corpus. The rest was parsed
							automatically, which is far less reliable — especially in long, complex
							sentences.
						</p>
					{/snippet}
				</Tooltip>
			</div>
			<Button type="submit" class="ml-auto border border-blue-700 px-2">
				<SearchIcon />
				search
			</Button>
		</div>
	</form>

	{#if searching}
		<p class="font-sans-sc mt-8 flex items-center gap-x-2 text-sm text-gray-600 lowercase">
			<SpinnerIcon class="animate-spin" />
			searching
		</p>
	{:else if data.error}
		<p class="mt-8 text-red-700">{data.error}</p>
	{:else if data.results}
		{const r = $derived(data.results)}
		<p class="font-sans-sc mt-8 mb-2 text-sm text-gray-600 lowercase">
			{#if r.total === 0}
				no matches
			{:else}
				{first.toLocaleString()}–{(first + r.hits.length - 1).toLocaleString()} of
				{r.total.toLocaleString()}{r.more ? '+' : ''} matches
			{/if}
		</p>
		<ol class="flex flex-col gap-3">
			{#each r.hits as h, i (first + i)}
				<li class="card px-3 py-2">
					<a href={readHref(h)} class="font-sans-sc text-sm text-blue-700 lowercase">
						{h.author}, {h.title}
						{h.cite}
					</a>
					{#if !h.manual}
						<span class="font-sans-sc text-xs text-gray-500 lowercase"
							>· machine-parsed</span>
					{/if}
					<p lang="grc" class="mt-1">
						{#each h.words as w, j (j)}<span
								class={[
									w.mark === 'head' && 'font-bold',
									w.mark === 'dep' && 'underline decoration-2'
								]}>{w.form}</span
							>{w.space ? ' ' : ''}{/each}
					</p>
				</li>
			{/each}
		</ol>
		{#if pages > 1}
			<nav class="font-sans-sc mt-4 flex gap-x-4 lowercase">
				{#if page > 1}<a href={pageHref(page - 1)} class="text-blue-700">previous</a>{/if}
				<span class="text-gray-600">page {page} of {pages}{r.more ? '+' : ''}</span>
				{#if page < pages}<a href={pageHref(page + 1)} class="text-blue-700">next</a>{/if}
			</nav>
		{/if}
	{/if}
</main>
