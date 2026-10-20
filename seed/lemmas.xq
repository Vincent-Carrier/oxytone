(: Builds the `lemmas` DB the search form autocompletes from: every lemma in the
   `syntax` DB with its frequency, the accent-free key (syn:key) a Greek prefix is
   matched against, and the Latin key (syn:lat) a transliterated one is.

   Counted with map:build rather than `group by`, which keeps every grouped node
   until the end — 20 million of them here. The map only ever holds a running
   count per lemma. :)
import module namespace syn = "syntax";

let $counts := map:build(db:get('syntax')//w/@lemma, string#1, fn { 1 }, { 'duplicates': op('+') })
return db:create('lemmas',
  <lemmas>{
    for $lemma in map:keys($counts)
    let $key := syn:key($lemma)
    order by $key
    return <l key="{$key}" lat="{syn:lat($lemma)}" n="{$counts($lemma)}">{$lemma}</l>
  }</lemmas>,
  'lemmas.xml',
  { 'attrinclude': 'key,lat', 'textindex': false() })
