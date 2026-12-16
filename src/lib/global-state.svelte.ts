import { browser } from '$app/env'
import { SvelteSet } from 'svelte/reactivity'

export const CASES = ['nom', 'acc', 'dat', 'gen', 'voc'] as const
export type Case = (typeof CASES)[number]

// The theme's `--color-{case}-700` from app.css, converted from oklch to sRGB hex:
// a colour input takes nothing else. Keep the two in step.
export const DEFAULT_CASE_COLORS: Record<Case, string> = {
	nom: '#008236',
	acc: '#007595',
	dat: '#a65f00',
	gen: '#8200db',
	voc: '#c6005c'
}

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
	smoothBreathings: stored('smoothBreathings', true),
	verbs: stored('verbs', false),
	colors: stored('colors', false),
	// The reader's own colour for each case, overriding the theme's. A case left
	// out keeps its default.
	caseColors: stored<Partial<Record<Case, string>>>('caseColors', {}),
	// Whether prose is justified rather than ragged right. Verse never is.
	justify: stored('justify', true),
	// The same for a translation, apart because the defaults differ: English at this
	// measure opens rivers where the Greek does not.
	justifyTranslation: stored('justifyTranslation', false),
	// The typeface of the text, Greek and translation alike.
	font: stored<'serif' | 'sans'>('font', 'serif'),
	// Light or dark, or whichever the system asks for. The inline script in
	// app.html applies a pinned choice before first paint; this keeps it in step.
	theme: stored<'system' | 'light' | 'dark'>('theme', 'system'),
	memMode: false
})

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
		$effect(() => localStorage.setItem('caseColors', JSON.stringify(g.caseColors)))
		$effect(() => localStorage.setItem('theme', JSON.stringify(g.theme)))
		$effect(() => {
			const root = document.documentElement.classList
			root.toggle('light', g.theme === 'light')
			root.toggle('dark', g.theme === 'dark')
		})
		// Set on the root as the theme variable itself, so everything coloured by
		// case follows: the text, the legend in the settings menu, and the case
		// labels in definitions.
		$effect(() => {
			const root = document.documentElement.style
			for (const c of CASES) {
				const color = g.caseColors[c]
				if (color) root.setProperty(`--color-${c}-700`, color)
				else root.removeProperty(`--color-${c}-700`)
			}
		})
	})
}

export default g

// A persisted display setting. The fallback is also the SSR value, so the
// server-rendered markup matches a reader who has never changed it.
function stored<T>(key: string, fallback: T): T {
	if (!browser) return fallback
	const store = localStorage.getItem(key)
	return store ? JSON.parse(store) : fallback
}
