module namespace tr = "oxytone/translate";
import module namespace p = "paginate";
import module namespace t = "translations";
import module namespace urn = "urn";

(: The English translation of one page of a work, from the Perseus editions
   `just translations` puts in the `translations` DB.

   A page is a range of citations rather than a document, so the translation is
   assembled by keeping the TEI blocks whose own citation falls on the requested
   page. Which citation that is varies by work — see repo/cite.xqm — so the key is
   resolved per request against the treebank rather than assumed.

   Most works have no translation: 128 of the 180 that paginate. That returns an
   empty <translation>, not an error, and the frontend hides the link. :)

(: Whether a div is the edition wrapper, whose @n is the work's URN rather than a
   citation ("urn:cts:greekLit:tlg0020.tlg001.perseus-eng2"). :)
declare %private function tr:wrapper($div as element()) as xs:boolean {
  lower-case(($div/@subtype, $div/@type)[1]) = ('edition', 'translation')
};

(: The blocks the reader actually sees, each carrying its own citation. A <div>
   holding other divs is structure rather than a passage, so the lowest one wins.

   Verse translations are the other shape: Hesiod hangs <l> straight off the
   translation wrapper with no divs between, so without the <l> branch the wrapper
   itself came out as the sole passage and rendered its URN as a citation. :)
declare %private function tr:passages($tei as node()) as element()* {
  let $divs := $tei//*:div[@n][not(*:div)][not(tr:wrapper(.))]
  return if (exists($divs)) then $divs else $tei//*:l[@n]
};

(: A passage's text, with the editorial apparatus left out. Two kinds of it sit
   inline and splice into the sentence if the string value is taken whole:

   <reg> holds a Getty-thesaurus regularization beside the reading text, so
   Herodotus is "of Bodrum [27.466,37.5] (inhabited place), Mugla Ili…
   Halicarnassus" rather than "of Halicarnassus".

   <note> holds an editorial footnote. Its text has to come out of the running
   prose — the Loeb Odyssey otherwise reads "flashing-eyed1 Athena" — but it is
   worth keeping: 49 of the 51 paginated translations carry substantive notes,
   38,502 across the corpus. tr:content emits it as a marker the reader turns into
   a popover, so only Homer's two, whose notes are bare digits, lose anything.

   A <milestone/> line marker carries no text of its own, and the edition leans on
   it for the break, so the text nodes on either side run together as "upon the
   sea,seeking to win". It contributes a space; joining every node on one instead
   would space the punctuation off its word ("citadel of Troy ."), since
   <placeName>Troy</placeName> and the period that follows are separate nodes.

   Dropping an inline element leaves the whitespace that surrounded it, which then
   sits in front of the following punctuation — "of Halicarnassus , so that". The
   final replace closes that gap up. :)
declare %private function tr:text($nodes as node()*) as xs:string {
  let $text := normalize-space(string-join(
    $nodes/descendant-or-self::node()[self::text() or self::*:milestone]
      [not(ancestor::*:reg or ancestor::*:note)]
      ! (if (self::*:milestone) then ' ' else string(.))
  ))
  return replace($text, '\s+([,.;:!?’”)])', '$1')
};

(: A note's own text, which needs the same apparatus stripping as the prose: notes
   carry <reg> gazetteer entries too. :)
declare %private function tr:note-text($note as element()) as xs:string {
  normalize-space(replace(
    string-join($note/descendant-or-self::node()[self::text()][not(ancestor::*:reg)]),
    '\s+', ' '))
};

(: A passage rendered as text with its footnotes marked where they occur.

   Walked in document order rather than string-joined, so a note keeps its place in
   the sentence: each becomes a <button> carrying its text, which the reader turns
   into a popover. A note whose body is only a marker digit is dropped — Homer's
   Loeb numbers point at an apparatus this corpus does not ship — which is why the
   filter is on the note's own length rather than on its presence. :)
declare %private function tr:content($passage as element()) as node()* {
  (: Split at the notes worth keeping, then render each run of prose between them
     with tr:text — which is what collapses whitespace and tightens punctuation, and
     cannot be applied across the whole passage once buttons are interleaved. :)
  let $notes := $passage//*:note[string-length(tr:note-text(.)) gt 15]
  let $flat := $passage//node()[self::text() or self::*:milestone][not(ancestor::*:reg)]
  (: A note's own text is excluded from the prose, but the note still marks where
     the run ends: everything before it belongs to the preceding run. :)
  let $prose := $flat[not(ancestor::*:note)]
  return
    if (empty($notes)) then text { tr:text($passage) }
    else (
      for $note at $i in $notes
        let $start := if ($i eq 1) then () else $notes[$i - 1]
        let $run := $prose[. << $note and (empty($start) or . >> $start)]
        return (
          text { tr:text($run) },
          (: A dagger rather than the edition's own numeral: those number per page
             of a printed book, which this pagination does not follow, so they would
             restart and repeat down the screen. :)
          <button type="button" class="note" data-note="{tr:note-text($note)}"
                  aria-label="editorial note">†</button>
        ),
      text { tr:text($prose[. >> $notes[last()]]) }
    )
};

(: The citation chain a passage sits under, outermost first: the enclosing divs
   plus, for a verse line, its own @n. The edition wrapper is skipped — its @n is
   the work's URN, not a citation. :)
declare %private function tr:chain($passage as element()) as xs:string* {
  (
    $passage/ancestor::*:div[@n][not(tr:wrapper(.))],
    $passage[self::*:div][not(tr:wrapper(.))],
    $passage[self::*:l]
  ) ! string(@n)
};

(: A passage's full dotted citation, "2.35.1" rather than the "1" its own @n
   carries. Chapter and section numbering restarts in every book, so the local
   number alone repeats across the work — it would collide as an id, and it is the
   dotted form that GLAUx's @div_section holds and repo/cite.xqm joins on. :)
declare %private function tr:cite($passage as element()) as xs:string {
  string-join(tr:chain($passage), '.')
};

(: The page a passage belongs to: the leading segment of its citation, so section
   1.32.4 of Herodotus is on book 1.

   Empty when a translation is undivided — Hesiod's Theogony is one run of <l> with
   no book above them — in which case no passage belongs to any particular page and
   the caller falls back to showing the work whole. :)
declare %private function tr:page-of($passage as element()) as xs:string? {
  let $chain := tr:chain($passage)
  return if (count($chain) gt 1) then head($chain) else ()
};

declare
  %rest:path("/translate/{$author}/{$work-page=.+}")
  (: Which edition to read, as a query parameter rather than a path segment: the
     path already ends in {$work-page=.+}, which swallows everything after the
     work, so an edition segment could not be told from a page label. :)
  %rest:query-param("ed", "{$ed}")
  %output:method("html")
  function tr:get-page($author, $work-page, $ed) {
    let ${ $work, $page } := urn:work-page($work-page)
    let $tei := t:edition(`{$author}/{$work}`, $ed)
    let $pager := p:pager(`{$author}/{$work}`)
    (: Asked of the page as requested, before the default below: a label out of the
       pager is an integer on the curated lists, where p:exists takes a string. :)
    let $exists := p:exists(`{$author}/{$work}`, $page)
    let $page := $page otherwise head($pager?list)
    return
      if (not($exists)) then web:error(404, 'No such page')
      (: A marker rather than a 404: having no translation is the ordinary case for
         128 of the 180 works that paginate, and the reader says so in its own words
         rather than rendering this. :)
      else if (empty($tei)) then <div data-empty="yes" />
      else
        let $passages := tr:passages($tei)
        (: Unpaginated works are read whole, so every passage belongs. So is a
           translation with no division of its own: the Greek side may page the
           Theogony by book while the translation is one undivided run of lines,
           and showing all of it beats showing none. :)
        let $matching := $passages[tr:page-of(.) = string($page)]
        let $on-page := if (empty($page) or empty($matching)) then $passages else $matching
        (: <hgroup> and <main> as siblings rather than inside a wrapper:
           translation.css styles the heading with `& > hgroup` on .translation, so
           a wrapping div here would put it a level too deep and drop the styles. :)
        let $header := ($tei//*:teiHeader)[1]
        let $translator := t:translator($header)
        let $date := t:date($header)
        (: Which of the work's translations this is. Silent before, so a work with
           four of them read the same whichever one you were given. :)
        let $credit :=
          if ($translator ne '') then
            <p class="translator">{
              'translated by ' || $translator || (if ($date ne '') then ` ({$date})` else '')
            }</p>
        (: The printed volumes, for the introduction and appendices the notes cite
           but Perseus never encoded. A new tab, since the scan is a detour from
           the page being read rather than a place to continue from. :)
        let $scans := t:scans($header)
        let $printed :=
          if (exists($scans)) then
            <p class="scans">print edition: {
              for $scan at $i in $scans
              return (
                if ($i gt 1) then ' · ' else (),
                <a href="{$scan?href}" target="_blank" rel="noopener">{$scan?label}</a>
              )
            }</p>
        (: The same step-through the Greek side has. Built here rather than shared
           with read.xqm because that one renders through the stylesheet and this
           one returns markup directly, but both read p:neighbours, so the order
           is decided in one place.

           The href is absolute for the reason the read side's is: a relative
           "./3" resolves against the current path, which drops the work when the
           page segment is absent and keeps the leading half of a slashed label.

           The edition rides along in it too: dropping that would send a reader
           who picked a translator back to the default one on the next page. :)
        let $nbr := p:neighbours(`{$author}/{$work}`, $page)
        let $qs := if ($ed and $ed ne '') then `?ed={encode-for-uri($ed)}` else ''
        let $steps :=
          if (exists($nbr)) then
            <nav class="nav-group pages">{
              for $rel in ('prev', 'next')
              let $ref := $nbr?($rel)
              where exists($ref)
              let $arrow := <span class="arrow" aria-hidden="true">{
                if ($rel eq 'prev') then '&#8592;' else '&#8594;'}</span>
              let $label := <span class="label">{$ref?label}</span>
              return <a class="page-step {$rel}" rel="{$rel}"
                        href="/translation/{$author}/{$work}/{$ref?id}{$qs}">{
                if ($rel eq 'prev') then ($arrow, $label) else ($label, $arrow)
              }</a>
            }</nav>
        return (
            <hgroup>
              <h1>{normalize-space(string(($tei//*:titleStmt/*:title)[1]))}</h1>
              <p class="author">{normalize-space(string(($tei//*:titleStmt/*:author)[1]))}</p>
              {$credit}
              {$printed}
            </hgroup>,
            $steps,
            <main class="body" lang="en">{
              (: The marker shows the local number, as the Greek side does: the
                 page is already one book, so repeating it on every paragraph is
                 noise. The id keeps the full citation, which is what links. :)
              for $passage in $on-page
              let $cite := tr:cite($passage)
              return <p id="{$cite}"><a class="nbr section-nbr" href="#{$cite}">{
                string($passage/@n)
              }</a>{tr:content($passage)}</p>
            }</main>,
            $steps
          )
};
