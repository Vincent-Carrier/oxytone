(: Renders a batch of cache entries for seed/prerender.xq in parallel and stores
   them in one transaction. A key is a /read path, author/work[/page], or a
   definition's, define/{lemma}, and its entry is what that route would store. :)
import module namespace r = "oxytone/read" at "../webapp/read.xqm";
import module namespace def = "oxytone/define" at "../webapp/define.xqm";
import module namespace n = "normalize";
import module namespace urn = "urn";

declare variable $keys as xs:string* external;

declare function local:render($key as xs:string) {
  if (starts-with($key, 'define/')) then def:definition-html(substring-after($key, 'define/'))
  else
    let $author := substring-before($key, '/')
    let ${ $work, $page } := urn:work-page(substring-after($key, '/'))
    return r:render(n:get-normalized($author, $work, $page))
};

(: Each entry in an array, so that results line up with keys whatever each
   render returns. :)
let $entries := xquery:fork-join(for $key in $keys return fn() { [local:render($key)] })
for $key at $i in $keys
return db:put('normalized', $entries[$i]?*, $key)
