import g from '#lib/global-state.svelte.js'

// Selects a word, or deselects it if it was already selected. Selection both
// opens the definition panel and, in flashcard mode, adds the word to the deck.
export function selectWord(w: WordElement) {
	const old = g.selected

	if (old === w) {
		g.selected = null
		old.removeAttribute('defined')
		if (g.selecting) {
			w.removeAttribute('selected')
			g.selection.delete(w)
		}
		return
	}

	old?.removeAttribute('defined')
	g.selected = w
	w.setAttribute('defined', '')

	if (g.selecting) {
		w.setAttribute('selected', '')
		g.selection.add(w)
	}
}
