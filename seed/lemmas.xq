(: Builds the `lemmas` DB the search form autocompletes from: every lemma in the
   `syntax` DB with its frequency and the accent-free key (syn:key) a prefix is
   matched against.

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
    return <l key="{$key}" n="{$counts($lemma)}">{$lemma}</l>
  }</lemmas>,
  'lemmas.xml',
  { 'attrinclude': 'key', 'textindex': false() })
