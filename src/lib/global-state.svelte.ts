import { browser } from '$app/env'
import { SvelteSet } from 'svelte/reactivity'

const g = $state({
	// The treebank's #tb-content element, published by the read route once the
	// server-rendered HTML is mounted.
	content: null as HTMLElement | null,
	// The `main.body` inside it: the Greek alone, without the heading, the
	// translations list or the page list that share the treebank div. Anything
	// acting on the *text* wants this rather than `content`.
	body: null as HTMLElement | null,
	// The word whose definition is showing. One at a time, unlike `selection`.
	selected: null as WordElement | null,
	// Whether flashcard mode is on, in which clicking words accumulates a deck.
	selecting: false,
	// The words gathered for the flashcard deck, only meaningful while `selecting`.
	selection: new SvelteSet<WordElement>(),
	analysis: stored('analysis', true),
	// Whether the loaded text's treebank was machine-annotated (GLAUx marks each
	// sentence `auto` or `manual`). Distinct from `analysis`, which is the user's
	// toggle and only takes its *initial* value from this.
	autoAnnotated: false,
	smoothBreathings: stored('smoothBreathings', true),
	verbs: stored('verbs', true),
	colors: stored('colors', true),
	// Whether prose is justified rather than ragged right. Verse never is.
	justify: stored('justify', true),
	// The same for a translation, apart because the defaults differ: English at this
	// measure opens rivers where the Greek does not.
	justifyTranslation: stored('justifyTranslation', false),
	// The typeface of the text, Greek and translation alike.
	font: stored<'serif' | 'sans'>('font', 'serif'),
	memMode: false
})

// Whether the user has ever set `analysis` themselves. Until they do, each text
// picks the default from its own annotation quality (see the read route); once
// they have, that choice wins on every text.
export const analysisChosen = $state({ current: hasStored('analysis') })

// Persists the toggles that survive a reload. Kept next to the state rather than
// at the call site so that every mutation persists wherever it comes from: the
// settings menu binds these with `bind:checked`, which writes straight into the
// state without going through any callback a menu could hang persistence off.
//
// $effect.root because a module has no component owner to attach an effect to.
// These live as long as the tab, so they are never torn down.
if (browser) {
	// Settings, API key included, that browsers which used the ask popover still
	// hold. Nothing reads them any more, and a key should not outlive its use.
	localStorage.removeItem('llm')

	$effect.root(() => {
		$effect(() => localStorage.setItem('verbs', JSON.stringify(g.verbs)))
		$effect(() => localStorage.setItem('colors', JSON.stringify(g.colors)))
		$effect(() => localStorage.setItem('smoothBreathings', JSON.stringify(g.smoothBreathings)))
		$effect(() => localStorage.setItem('justify', JSON.stringify(g.justify)))
		$effect(() =>
			localStorage.setItem('justifyTranslation', JSON.stringify(g.justifyTranslation))
		)
		$effect(() => localStorage.setItem('font', JSON.stringify(g.font)))
		// Only once the user has actually toggled it, so this stores their choice
		// and not the per-text default the read route assigns on every mount.
		$effect(() => {
			if (analysisChosen.current) localStorage.setItem('analysis', JSON.stringify(g.analysis))
		})
	})
}

export default g

// A persisted display setting. The toggles all default to on: each is a reading
// aid, so an unconfigured reader should see them all. The fallback is also the SSR
// value, so the server-rendered markup matches the common case.
function stored<T>(key: string, fallback: T): T {
	if (!browser) return fallback
	const store = localStorage.getItem(key)
	return store ? JSON.parse(store) : fallback
}

function hasStored(key: string): boolean {
	return browser && localStorage.getItem(key) !== null
}
