<script lang="ts">
	import type { PageProps } from './$types'
	import type { Field, Hit, Work } from './+page.js'
	import { goto } from '$app/navigation'
	import { SvelteURLSearchParams } from 'svelte/reactivity'
	import Nav from '#lib/components/nav.svelte'
	import Button from '#lib/components/button.svelte'

	let { data }: PageProps = $props()

	// What the form calls each field; the endpoint's names are the attributes'.
	const labels: Record<string, string> = {
		lemma: 'lemma',
		relation: 'relation',
		pos: 'part of speech'
	}

	// Follows the URL, so stepping back to a search without a dependant hides the
	// row again. Writable, for the checkbox.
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

	let page = $derived(Number(data.params.page ?? 1))
	let pages = $derived(data.results ? Math.ceil(data.results.total / data.results.pageSize) : 0)
	let first = $derived(data.results ? (page - 1) * data.results.pageSize + 1 : 0)
</script>

{#snippet word(side: 'h' | 'd', heading: string)}
	<fieldset class="card grid grid-cols-[auto_1fr] items-baseline gap-x-3 gap-y-1 p-3">
		<legend class="font-sans-sc px-1 lowercase">{heading}</legend>
		{#each data.vocabulary.fields as f (f.name)}
			{@render field(side, f)}
		{/each}
	</fieldset>
{/snippet}

{#snippet field(side: 'h' | 'd', f: Field)}
	{@const name = `${side}.${f.name}`}
	<label for={name} class="font-sans-sc text-right text-sm text-gray-600 lowercase">
		{labels[f.name] ?? f.name}
	</label>
	{#if f.values.length}
		<select id={name} {name} value={data.params[name] ?? ''} class="w-max">
			<option value="">any</option>
			{#each f.values as v (v)}
				<option value={v}>{v}</option>
			{/each}
		</select>
	{:else}
		<input
			id={name}
			{name}
			value={data.params[name] ?? ''}
			lang="grc"
			autocomplete="off"
			spellcheck="false"
			class="w-48 border-b border-gray-400 bg-transparent" />
	{/if}
{/snippet}

<svelte:head>
	<title>Search — Oxytone</title>
</svelte:head>

<Nav tools={false} />

<main class="mx-auto mt-6 mb-12 max-w-4xl px-4 sm:px-8">
	<h1 class="font-sc mb-2 text-3xl">Search</h1>
	<p class="mb-4 max-w-prose text-gray-700">
		Find words by lemma, syntactic relation and morphology, and optionally by one of their
		direct dependants. A relation also matches its coordinated and appositive variants:
		<em>obj</em> finds <em>obj_co</em> too. Lemmas must be written with their accents.
	</p>

	<form onsubmit={submit} class="flex flex-col gap-4">
		<div class="flex flex-wrap items-start gap-4">
			{@render word('h', 'word')}
			{#if withDependant}
				<input type="hidden" name="d" value="" />
				{@render word('d', 'with a dependant')}
			{/if}
		</div>

		<div class="flex flex-wrap items-baseline gap-x-6 gap-y-2">
			<label class="flex items-baseline gap-x-2">
				<input type="checkbox" bind:checked={withDependant} />
				with a dependant
			</label>
			<label class="flex items-baseline gap-x-2">
				<input
					type="checkbox"
					name="manual"
					value="true"
					checked={data.params.manual === 'true'} />
				manually annotated only
			</label>
			<label class="flex items-baseline gap-x-2">
				in
				<select name="scope" value={data.params.scope ?? ''} class="max-w-72">
					<option value="">the whole corpus</option>
					{#each authors as a (a.id)}
						<optgroup label={a.name}>
							{#if a.works.length > 1}
								<option value={a.id}>{a.name}: all works</option>
							{/if}
							{#each a.works as w (w.work)}
								<option value={w.work}>{w.title}</option>
							{/each}
						</optgroup>
					{/each}
				</select>
			</label>
			<Button type="submit" class="ml-auto">search</Button>
		</div>
	</form>

	{#if data.error}
		<p class="mt-8 text-red-700">{data.error}</p>
	{:else if data.results}
		{@const r = data.results}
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
									w.mark === 'head' && 'font-bold text-blue-800',
									w.mark === 'dep' && 'text-blue-700 underline decoration-2'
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
