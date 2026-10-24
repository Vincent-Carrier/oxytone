<script lang="ts">
	import Button from '$/lib/components/button.svelte'
	import SearchIcon from '~icons/heroicons/magnifying-glass-16-solid'
	import type { PageProps } from './$types'
	import { dev } from '$app/env'
	import './styles.css'

	let { data }: PageProps = $props()

	let expanded = $state(true)
	let hideFragments = $state(true)
	let hideShort = $state(true)

	const link = 'text-blue-700 underline decoration-2'
	const ccbysa = 'https://creativecommons.org/licenses/by-sa/4.0/'
	const ccbyncsa = 'https://creativecommons.org/licenses/by-nc-sa/4.0/'

	function expandAll() {
		for (let details of document.querySelectorAll<HTMLDetailsElement>('details')) {
			details.open = !expanded
		}
		expanded = !expanded
	}
</script>

<svelte:head>
	<title>Oxytone</title>
</svelte:head>

<img
	class="mx-auto w-full max-w-4xl px-4 grayscale"
	srcset="/greek_heroes@0.5x.webp 864w, /greek_heroes.webp 1728w"
	sizes="(min-width: 896px) 864px, 100vw"
	src="/greek_heroes@0.5x.webp"
	width="864"
	height="434"
	fetchpriority="high"
	decoding="async"
	alt="" />
<hgroup class="font-sc -mt-16 text-center">
	<h1
		class="relative mx-auto bg-linear-to-t from-white from-50% to-transparent text-6xl text-gray-900">
		oxy<span class="tracking-tighter">tone</span>
	</h1>
</hgroup>
<main
	class={[
		'mx-auto mt-4 mb-12 max-w-4xl px-8 text-gray-800',
		hideFragments && 'hide-fragments',
		hideShort && 'hide-short'
	]}>
	<div
		class="card pointer-events-auto mt-8 mb-8 bg-gray-50 p-4 pt-2 text-gray-800 md:ml-24 lg:mx-auto lg:max-w-[60ch]">
		<h2 class="font-sans-sc font-bold lowercase">About</h2>
		<p>
			Oxytone is a web application that aims to provide a comprehensive reading environment
			for Ancient Greek literature. It offers a wide range of features and tools to help users
			improve their language skills and gain a deeper understanding of Ancient Greek. Source
			code and more details can be found over on <a
				href="https://github.com/Vincent-Carrier/oxytone"
				target="_blank"
				class={link}>GitHub</a
			>. The project is currently
			<a
				href="https://github.com/sponsors/Vincent-Carrier"
				target="_blank"
				class="text-blue-700 underline decoration-2">looking for sponsors</a
			>. Sponsorships would enable new features, such as semantic corpus search.
		</p>
	</div>
	{#if dev}
		<div class="mb-12 flex justify-center md:ml-24 lg:mx-auto lg:max-w-[60ch]">
			<Button href="/search" class="pointer-events-auto border border-blue-700 px-2">
				<SearchIcon />
				corpus search
			</Button>
		</div>
	{/if}

	<p class="mb-2 ml-24 text-sm text-gray-500 max-md:hidden">
		<strong>Pro Tip: </strong> Use ⌘F / Ctrl-F to find a particular author or work.
	</p>
	<div class="mb-2 flex flex-wrap items-baseline gap-x-4 gap-y-1 sm:ml-24">
		<label
			class="font-sans-sc pointer-events-auto flex items-baseline gap-x-2 whitespace-nowrap lowercase">
			<input type="checkbox" class="translate-y-[2px]" bind:checked={hideFragments} />
			hide fragments
		</label>
		<label
			class="font-sans-sc pointer-events-auto flex items-baseline gap-x-2 whitespace-nowrap lowercase">
			<input type="checkbox" class="translate-y-[2px]" bind:checked={hideShort} />
			hide short works
		</label>
		<Button class="pointer-events-auto ml-auto whitespace-nowrap" onclick={expandAll}>
			{expanded ? 'Collapse all' : 'Expand all'}
		</Button>
	</div>
	{@html data.body}
</main>

<footer
	class="mx-auto mt-4 mb-12 grid max-w-4xl gap-x-12 gap-y-4 px-8 text-sm text-gray-700 sm:pl-32 md:grid-cols-[1fr_2fr]">
	<div>
		<h2 class="font-sans-sc font-bold lowercase">Sources</h2>
		<p>
			Oxytone is built entirely on freely licensed scholarship, and is grateful for it. Each
			dataset is used under its own terms; follow a link for the full license.
		</p>
		<p class="mt-4 border-t border-gray-300 pt-2">
			Oxytone itself is free software, licensed under
			<a href="https://www.gnu.org/licenses/agpl-3.0.html" target="_blank" class={link}
				>AGPL&#8209;3.0</a
			>; the
			<a href="https://github.com/Vincent-Carrier/oxytone" target="_blank" class={link}
				>source is on GitHub</a
			>.
		</p>
	</div>
	<div class="card space-y-2 bg-gray-50 p-4 text-xs text-gray-600">
		<div>
			<h3 class="font-bold">
				<a href="https://github.com/alekkeersmaekers/glaux" target="_blank" class={link}
					>GLAUx</a>
			</h3>
			<p>
				The treebank corpus, by Alek Keersmaekers and others &mdash; see
				<a href="https://aclanthology.org/2021.lchange-1.6/" target="_blank" class={link}
					>Keersmaekers (2021)</a
				>. It compiles several treebanks whose licenses differ, most under
				<a href={ccbysa} target="_blank" class={link}>CC BY-SA</a>, some under
				<a href={ccbyncsa} target="_blank" class={link}>CC BY-NC-SA</a>; the corpus metadata
				records the license of each source text.
			</p>
		</div>
		<div>
			<h3 class="font-bold">
				<a href="https://github.com/gcelano/LSJ_GreekUnicode" target="_blank" class={link}
					>LSJ</a>
			</h3>
			<p>
				Liddell &amp; Scott&rsquo;s <i>Greek&ndash;English Lexicon</i> in Giuseppe
				Celano&rsquo;s Unicode edition, under
				<a href={ccbyncsa} target="_blank" class={link}>CC BY-NC-SA</a>.
			</p>
		</div>
		<div>
			<h3 class="font-bold">
				<a href="https://www.perseus.tufts.edu/" target="_blank" class={link}
					>Perseus Digital Library</a>
			</h3>
			<p>
				The Greek texts and English translations, under
				<a href={ccbysa} target="_blank" class={link}>CC BY-SA 4.0</a>.
			</p>
		</div>
		<div>
			<h3 class="font-bold">
				<a
					href="https://kaikki.org/dictionary/Ancient%20Greek/"
					target="_blank"
					class={link}>Wiktionary</a>
			</h3>
			<p>
				Short definitions, extracted by
				<a href="https://kaikki.org/" target="_blank" class={link}>Kaikki.org</a> from
				English Wiktionary, under
				<a href={ccbysa} target="_blank" class={link}>CC BY-SA 4.0</a>.
			</p>
		</div>
	</div>
</footer>
