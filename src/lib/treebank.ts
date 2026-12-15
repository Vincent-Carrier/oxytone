// The words on a page, gathered once when they are first needed.
//
// A page of Herodotus holds 33,000 words, so re-querying them on every toggle of
// the breathings setting is worth avoiding.
export type Treebank = {
	// Every word in reading order.
	words: WordElement[]
}

// The index for a given body element, built on first use and reused after.
//
// Deliberately not held in reactive state and not built inside the treebank
// attachment: that attachment re-runs whenever the article's class changes
// (`g.verbs`, `g.colors`, `g.memMode`), so writing state from it that the click
// path then reads is a cycle — one that re-rendered `{@html data.treebank}` and
// tore the words out of the DOM mid-click.
//
// Keyed by the element itself through a WeakMap, so a new page gets a new index
// and the old one is collectable with the DOM it described.
const cache = new WeakMap<HTMLElement, Treebank>()

export function treebankFor(body: HTMLElement): Treebank {
	let tb = cache.get(body)
	if (!tb) {
		tb = indexTreebank(body)
		cache.set(body, tb)
	}
	return tb
}

export function indexTreebank(body: HTMLElement): Treebank {
	return { words: [...body.querySelectorAll<WordElement>('span.w')] }
}
