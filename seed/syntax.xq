(: Writes every glaux document as nested dependency trees (repo/syntax.xqm) to
   $dir, under the same path, for the `syntax` recipe to load with CREATE DB.

   Files rather than db:put: a db:put per document joins one pending update list
   that is only applied when the query ends, so every tree in the corpus would be
   held in memory at once. file:write is not an updating expression, so each tree
   is written and dropped before the next is built. :)
import module namespace syn = "syntax";

declare variable $dir external;

for $path in db:list('glaux')
  let $file := $dir || '/' || $path
  return (
    file:create-dir(file:parent($file)),
    file:write($file, syn:unflat(db:get('glaux', $path)), { 'indent': false() })
  )
