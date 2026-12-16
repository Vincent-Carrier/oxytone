(: Every BaseX path the reading app requests that `normalized` caches, one per
   line and percent-encoded: each work without a page (its first, for a paged
   work), each of its pages, then the definition of each lemma. Read by `just prerender`, which requests them all from a running server.

   Lemmas are NFC-normalized as normalize.xqm hands them to the frontend: the
   treebank stores them decomposed, which matches no dictionary key. Those
   without a letter are left out, since the frontend never looks them up. :)
import module namespace p = "paginate";

declare function local:path($segments as xs:string*) as xs:string {
  string-join($segments ! encode-for-uri(.), '/')
};

let $_ := store:read('glaux')
let $works := store:keys()[matches(., '^tlg\d+/tlg\d+$')]
return (
  for $urn in $works
  let $work := ('read', tokenize($urn, '/'))
  return (
    local:path($work),
    p:pager($urn)?list ! local:path(($work, tokenize(string(.), '/')))
  ),
  for $lemma in distinct-values(db:get('glaux')//word/@lemma ! normalize-unicode(.))
  where matches($lemma, '\p{L}') and not(contains($lemma, '/'))
  return local:path(('define', 'lsj', $lemma))
)
