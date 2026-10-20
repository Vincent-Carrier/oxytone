module namespace syn = "syntax";
import module namespace pt = "postag";

(: Turns GLAUx's flat sentences — every <word> a sibling, pointing at its head by
   @head — into nested trees in which each <w> contains its dependants. Nesting is
   what makes the treebank searchable with plain paths: "an object with a genitive
   attribute" becomes //w[@relation = 'OBJ'][w[@relation = 'ATR'][@case = 'gen.']]
   rather than a join on ids.

   Dependants are found through the attribute index on glaux's @head. The optimizer
   only rewrites to that index for paths starting at a database root, never for a
   path relative to a node in a variable such as $s/word[@head = $id], so the lookup
   is spelled out with db:attribute. Left to the relative path, each word rescans
   its sentence and the build goes quadratic in sentence length: 12 s instead of
   1.7 s on Thucydides. The lookup therefore only works on sentences stored in the
   glaux database, and only while its index is current (glaux is never updated in
   place, so it always is).

   Ids of real words are unique across the corpus, but elliptical nodes are numbered
   from a per-document counter (1000000001, …), so their lookups return dependants
   from every document. The [.. is $s] filter keeps those out. :)

(: Morphology and annotation a search might filter on. Citation attributes (line,
   div_*, speaker) describe where the sentence is rather than the word, so they move
   to the <sentence>; see syn:sentence. :)
declare variable $syn:word-attributes := ('id', 'form', 'relation', 'artificial', 'animacy');

declare function syn:node($w as element(word), $s as element(sentence),
    $order as map(*), $above as xs:string*) as element(w) {
  let $id := string($w/@id)
  return element w {
    $w/@*[name() = $syn:word-attributes],
    attribute n { $order($id) },
    attribute lemma { normalize-unicode($w/@lemma, 'NFC') },
    if ($w/@postag) then pt:expand($w/@postag),
    (: $above is the path from the root. Annotation errors can close a cycle, and
       without it the recursion would follow one forever. $id itself is excluded
       too, for the words (13 in the corpus) whose head is their own id. :)
    for $d in db:attribute('glaux', $id, 'head')/..[.. is $s]
      where not(string($d/@id) = ($above, $id))
      return syn:node($d, $s, $order, ($above, $id))
  }
};

(: The first word met twice walking up @head from $w. Only called on words no root
   reaches, whose chain of heads never leaves the sentence, so it has to come back
   on itself. :)
declare function syn:on-cycle($w as element(word), $s as element(sentence),
    $seen as xs:string*) as element(word) {
  let $id := string($w/@id)
  return if ($id = $seen) then $w
    else syn:on-cycle(db:attribute('glaux', string($w/@head), 'id')/..[.. is $s], $s, ($seen, $id))
};

(: Words no root reaches: those on a cycle of @head links, which machine parsing
   occasionally produces, and everything hanging off one. Each cycle is rooted at
   a word on it, so its tree takes in the rest of the cycle and its dependants;
   rooting it at a dependant instead would leave the cycle to be rooted again
   later, copying that dependant into both trees. :)
declare function syn:unreached($ws as element(word)*, $s as element(sentence),
    $order as map(*)) as element(w)* {
  if (exists($ws)) then
    let $tree := syn:node(syn:on-cycle(head($ws), $s, ()), $s, $order, ())
    let $reached := $tree/descendant-or-self::w/@id ! string()
    return ($tree, syn:unreached($ws[not(@id = $reached)], $s, $order))
};

declare function syn:sentence($s as element(sentence)) as element(sentence) {
  let $ws := $s/word
  (: 1-based reading order, so searches can still ask what precedes what once the
     words are no longer siblings. :)
  let $order := map:merge(for $w at $i in $ws return map:entry(string($w/@id), $i))
  (: A root is a word whose head is not in the sentence: head="0" for the main
     predicate, and the occasional head pointing at an id that does not exist. :)
  let $trees := for $r in $ws[not(map:contains($order, string(@head)))]
    return syn:node($r, $s, $order, ())
  let $reached := $trees/descendant-or-self::w/@id ! string()
  let $first := $ws[not(@artificial)][1]
  return element sentence {
    $s/@*,
    $first/@*[name() = ('line', 'speaker') or starts-with(name(), 'div_')],
    $trees,
    if (count($reached) < count($ws))
      then syn:unreached($ws[not(@id = $reached)], $s, $order)
  }
};

declare function syn:unflat($tb as node()) as element(treebank) {
  <treebank>{ $tb//sentence ! syn:sentence(.) }</treebank>
};

(: A lemma as the search's autocompletion matches it: without accents, breathings,
   iota subscript or case, and with final sigma folded into medial, so "λεγω" and
   "Λέγω" both find λέγω. :)
declare function syn:key($s as xs:string) as xs:string {
  normalize-unicode($s, 'NFD') => replace('\p{M}', '') => lower-case() => replace('ς', 'σ')
};

(: A lemma or a search term reduced to plain Latin letters, so a lemma can be
   typed in transliteration: "logos" finds λόγος. Both sides go through it, so
   what a user types needs only to reduce to the same string, whichever of the
   common schemes they follow: "kharis" and "charis" for χάρις, "y" or "u" for υ,
   "angelos" for ἄγγελος, with or without macrons and accents.

   It is lossy on purpose. Latin has one e and one o for ε/η and ο/ω, and no mark
   of breathing, so ἔρως and ἔρος reduce alike; the search takes every lemma
   that does. :)
declare function syn:lat($s as xs:string) as xs:string {
  syn:key($s)
  => replace('θ', 'th') => replace('φ', 'ph') => replace('χ', 'ch') => replace('ψ', 'ps')
  => translate('αβγδεζηικλμνξοπρστυω', 'abgdezeiklmnxoprstuo')
  (: Latin spellings of the same sound, folded together. :)
  => replace('kh', 'ch') => replace('c([^h]|$)', 'k$1') => replace('y', 'u')
  => replace('f', 'ph') => replace('ks', 'x')
  (: An h that is not part of th, ph or ch marks rough breathing or rho's
     aspiration, which the Greek side has already lost. :)
  => replace('(^|[^tpc])h', '$1')
  (: Gamma before a velar is a nasal, written n by most transliterations. :)
  => replace('g(g|k|x|ch)', 'n$1')
};
