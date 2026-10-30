(: Titles for the pages of works divided into many short pieces, from the tracked
   seed/page-titles.tsv, written into the store under a "titles/" prefix as a map
   from page label to title, where p:auto-pager reads them.

   GLAUx numbers Aesop's fables but drops the titles its sources give them, so a
   reader looking for the fox and the grapes had 359 numbers to choose from. The
   TSV gives them back, translated into English from the editions GLAUx draws on:
   Chambry's (fabula-numerica) for tlg002a, Halm's (First1K) for tlg002b.

   Runs after seed/index.xq, which rewrites the store from scratch. :)
let $_ := store:read('glaux')
let $tsv := file:read-text('seed/page-titles.tsv', 'utf-8', true())
let $rows := csv:parse($tsv, { 'header': true(), 'separator': 'tab', 'format': 'w3', 'quotes': false() })?rows
for $row in $rows
group by $work := $row?1
let $_ := message(`{$work}: {count($row)} titles`)
return store:put('titles/' || $work, map:merge($row ! map:entry(?2, ?3))),

store:write('glaux')
