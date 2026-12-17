(: Fills the `normalized` cache with everything the reading app requests from it:
   each work without a page (its first, for a paged work), each of its pages, and
   the definition of each lemma. Run by `just prerender`, with the HTTP server
   stopped, since two processes must not write one database.

   Entries are rendered by the same functions as /read and /define, in batches:
   seed/prerender-batch.xq renders a batch in parallel and stores it in one
   transaction. Through the server, each entry was a request with a write of its
   own, and the 130,000 definitions spent most of their time queued for the
   write lock. Each batch is a job, so its write is committed when it ends and an
   interrupted run keeps what it stored; this query itself never names
   `normalized`, whose lock it would otherwise hold until the last batch.

   Lemmas are NFC-normalized as normalize.xqm hands them to the frontend: the
   treebank stores them decomposed, which matches no dictionary key. Those
   without a letter are left out, since the frontend never looks them up. :)
import module namespace p = "paginate";

(: Pages are up to 7 MB of markup each, held in memory until their batch is
   stored; definitions are a few KB. :)
declare variable $batch-sizes := { 'read': 16, 'define': 2000 };

(: Progress and errors are written to /dev/stderr rather than with fn:message,
   whose output goes through System.err: xslt:transform swaps System.err out to
   capture xsl:message, and transforms running in parallel restore each other's
   capture buffer, so after the first batch every message, and the error that
   ends a failing run, went into a buffer nobody reads. :)
declare function local:say($line as xs:string) {
  file:append-text-lines('/dev/stderr', $line)
};

declare function local:run($query as xs:string, $bindings as map(*)) {
  let $job := job:eval(xs:anyURI(resolve-uri($query)), $bindings, { 'cache': true() })
  return try {
    job:wait($job), job:result($job)
  } catch * {
    local:say(`Stopped at {$err:module}, {$err:line-number}/{$err:column-number}:`),
    local:say(`[{$err:code}] {$err:description}`),
    error($err:code, $err:description, $err:value)
  }
};

let $_ := store:read('glaux')
let $works := store:keys()[matches(., '^tlg\d+/tlg\d+[a-z]?$')]
let $wanted := {
  'read': for $work in $works return ($work, p:pager($work)?list ! `{$work}/{.}`),
  'define':
    for $lemma in distinct-values(db:get('glaux')//word/@lemma ! normalize-unicode(.))
    where matches($lemma, '\p{L}') and not(contains($lemma, '/'))
    return `define/{$lemma}`
}
let $cached := map:build(local:run('prerender-cached.xq', {}), value := true#0)
for $kind in ('read', 'define')
let $todo := $wanted($kind)[not(map:contains($cached, .))]
let $size := $batch-sizes($kind)
return (
  local:say(`{$kind}: {count($todo)} of {count($wanted($kind))} to render`),
  for $b in 1 to (count($todo) + $size - 1) idiv $size
  return (
    local:run('prerender-batch.xq', { 'keys': $todo[position() = ($b - 1) * $size + 1 to $b * $size] }),
    local:say(`{$kind}: {min(($b * $size, count($todo)))}/{count($todo)}`)
  )
)
