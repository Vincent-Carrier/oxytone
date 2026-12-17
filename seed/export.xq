(: Writes everything the reading app fetches, as the files `just upload` syncs to
   the R2 bucket: the corpus index, each page of the treebank, each translated
   page in each of its editions, and each definition. Run by `just export`, after
   `just prerender` has filled the `normalized` cache, so pages and definitions
   are copied from it rather than rendered again.

   A file's path is its key in the bucket, which src/lib/server/data.ts builds
   from the request:

     index.html
     read/{author}/{work}.html                      the work without a page
     read/{author}/{work}/{page}.html
     translate/{author}/{work}[/{page}].html        the oldest edition
     translate/{author}/{work}[/{page}]@{ed}.html   each edition by name
     define/{lemma}.html

   The .html suffix lets a work be both a file and the directory of its pages.

   What is left out is answered by the Worker instead: a definition with no
   entry (61,000 of 130,000 lemmas), and a page with no translation, which is
   most of them. :)
import module namespace p = "paginate";
import module namespace t = "translations";
import module namespace tr = "oxytone/translate" at "../webapp/translate.xqm";
import module namespace idx = "oxytone/index" at "../webapp/index.xqm";

declare variable $out external := file:resolve-path('../data/r2/', static-base-uri());

declare function local:write($key as xs:string, $html as item()*) {
  let $file := $out || $key || '.html'
  return (
    file:create-dir(file:parent($file)),
    file:write-text($file, serialize($html, { 'method': 'html' }))
  )
};

(: See seed/prerender.xq about /dev/stderr. :)
declare function local:say($line as xs:string) {
  file:append-text-lines('/dev/stderr', $line)
};

let $_ := store:read('glaux')
let $works := store:keys()[matches(., '^tlg\d+/tlg\d+[a-z]?$')]
let $cached := db:get('normalized')
let $pages := $cached[not(starts-with(db:path(.), 'define/'))]
let $definitions := $cached[starts-with(db:path(.), 'define/')][exists(*/node())]
let $translated := $works[exists(db:list('translations', .))]
return (
  local:write('index', idx:get-index()),

  for $doc in $pages
  return local:write('read/' || db:path($doc), $doc),
  local:say(`read: {count($pages)}`),

  for $doc in $definitions
  return local:write(db:path($doc), $doc),
  local:say(`define: {count($definitions)}`),

  let $written :=
    for $work in $translated
    let $author := substring-before($work, '/')
    let $title := substring-after($work, '/')
    let $editions := t:editions($work)?edition
    for $page in ('', p:pager($work)?list ! string())
    let $work-page := string-join(($title, $page[. ne '']), '/')
    for $ed in ('', $editions)
    return (
      local:write(
        `translate/{$work}{if ($page) then '/' || $page else ''}{if ($ed) then '@' || $ed else ''}`,
        tr:get-page($author, $work-page, $ed[. ne ''])
      ),
      1
    )
  return local:say(`translate: {count($written)}`)
)
