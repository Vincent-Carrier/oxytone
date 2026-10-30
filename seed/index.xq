(: Appends work metadata (keyed by tlg path) to the shared store, on top of the
   LSJ shortdefs written by seed/shortdefs.xq. This BaseX build keeps a single
   on-disk store, so we read the existing contents first rather than clearing,
   then write everything back. Metadata keys (tlg...) and shortdef keys (Greek
   lemmas) never collide. Run shortdefs before index. :)
let $_ := store:read('lsj_shortdefs')
let $f := file:read-text('seed/glaux.tsv', 'utf-8', true())
let $index := csv:parse($f, {'header': true(), 'separator': 'tab', 'format': 'w3', 'quotes': false()})
(: Columns are read positionally, since glaux.tsv's header repeats two of its
   names (the Latin and English AUTHOR_STANDARD and TITLE_STANDARD). :)
for $text in $index?rows
    let $[ $_, $urn, $date, $end, $author, $title, $genre, $dialect, $_, $_, $_, $tokens, $_,
      $english-author, $english-title, $fragmentary ] := $text
    (: The TSV writes the URN as "0012-001"; the store keys it as "tlg0012/tlg001". :)
    let $( $author-id, $work-id ) := tokenize($urn, '-')
    let $tlg := `tlg{$author-id}/tlg{$work-id}`
    let $_ := message(`{$tlg}, {$english-author}, {$english-title}`)
    return store:put(`{$tlg}`, {
      'tlg': $tlg,
      'author': $author,
      'title': $title,
      (: GLAUx dates a work by a range of signed years, negative for BC, usually
         one or two whole centuries: Homer is -800 to -701. :)
      'date': $date cast as xs:integer,
      'end': $end cast as xs:integer,
      'genre': $genre,
      'dialect': $dialect,
      'tokens': $tokens cast as xs:integer,
      'english-author': $english-author,
      'english-title': $english-title,
      (: Collected fragments and testimonia rather than a transmitted text, which
         the home page can hide. :)
      'fragmentary': $fragmentary = 'true'
    }),

store:write('glaux')
