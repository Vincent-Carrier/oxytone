module namespace s = "oxytone/search";
import module namespace pt = "postag";
import module namespace p = "paginate";
import module namespace n = "normalize";
import module namespace urn = "urn";
import module namespace syn = "syntax";

(: Corpus search over the `syntax` DB (see repo/syntax.xqm): a head word and,
   optionally, one direct dependant, each described by lemma, relation and
   morphology. Parameters are `h.{field}` for the head and `d.{field}` for the
   dependant; a bare `d` asks for a dependant with no constraints of its own.

   Nothing the reader types is evaluated as XQuery. Every field is checked against
   $s:fields, enumerated values against their vocabulary, and the comparisons are
   written out in s:match. :)

(: Base relations of the AGLDT scheme, as the search form offers them. A search
   for one also matches its suffixed variants (OBJ_CO, OBJ_AP, …), which mark
   coordination and apposition rather than a different function. :)
declare variable $s:relations := (
  'PRED', 'SBJ', 'OBJ', 'ATR', 'ADV', 'PNOM', 'OCOMP', 'APOS', 'ExD', 'ATV', 'AtvV',
  'COORD', 'AuxP', 'AuxC', 'AuxY', 'AuxZ', 'AuxX', 'AuxK', 'AuxG', 'MWE', 'GAP', 'UNLINKED'
);

(: Each searchable field and its vocabulary, in the order the form shows them. An
   empty vocabulary means free text. :)
(: What the form shows for each value. The values themselves are what the
   `syntax` DB stores — abbreviated by repo/postag.xqm, and the AGLDT's own codes
   for relations — so they stay the parameters, and only the labels are spelled
   out. :)
declare variable $s:labels := {
  'PRED': 'predicate', 'SBJ': 'subject', 'OBJ': 'object', 'ATR': 'attribute',
  'ADV': 'adverbial', 'PNOM': 'predicate nominal', 'OCOMP': 'object complement',
  'APOS': 'apposition', 'ExD': 'external dependency', 'ATV': 'complement',
  'AtvV': 'verbal complement', 'COORD': 'coordinator', 'AuxP': 'preposition',
  'AuxC': 'subordinator', 'AuxY': 'sentence adverbial', 'AuxZ': 'emphasizing particle',
  'AuxX': 'comma', 'AuxK': 'final punctuation', 'AuxG': 'bracketing punctuation',
  'MWE': 'multi-word expression', 'GAP': 'gap', 'UNLINKED': 'unlinked',
  'adj.': 'adjective', 'adv.': 'adverb', 'conj.': 'conjunction', 'prep.': 'preposition',
  'interj.': 'interjection', 'punct.': 'punctuation',
  '1st': 'first', '2nd': 'second', '3rd': 'third',
  'sg.': 'singular', 'pl.': 'plural',
  'pres.': 'present', 'imperf.': 'imperfect', 'perf.': 'perfect', 'pluperf.': 'pluperfect',
  'fut.-perf.': 'future perfect', 'fut.': 'future', 'aor.': 'aorist',
  'ind.': 'indicative', 'subj.': 'subjunctive', 'opt.': 'optative', 'inf.': 'infinitive',
  'partcpl.': 'participle',
  'act.': 'active', 'pass.': 'passive', 'mid.': 'middle', 'm.-p.': 'middle-passive',
  'masc.': 'masculine', 'neut.': 'neuter', 'fem.': 'feminine',
  'nom.': 'nominative', 'acc.': 'accusative', 'dat.': 'dative', 'gen.': 'genitive',
  'voc.': 'vocative', 'loc.': 'locative'
};

declare function s:options($values as xs:string*) as array(*) {
  array { $values ! { 'value': ., 'label': $s:labels(.) otherwise . } }
};

declare variable $s:fields as map(*)* := (
  { 'name': 'lemma', 'values': [] },
  { 'name': 'relation', 'values': s:options($s:relations) },
  $pt:positions ! { 'name': ?name, 'values': s:options(?codes?*) }
);

declare variable $s:page-size := 50;

(: Centuries are signed like GLAUx's years, -5 for the fifth century BC; there is
   no century 0. Its first and last years, -500 to -401 or 101 to 200, are the
   bounds GLAUx dates works by. :)
declare function s:first-year($c as xs:integer) as xs:integer {
  if ($c < 0) then 100 * $c else 100 * ($c - 1) + 1
};

declare function s:last-year($c as xs:integer) as xs:integer {
  if ($c < 0) then 100 * ($c + 1) - 1 else 100 * $c
};

declare function s:century($year as xs:integer) as xs:integer {
  if ($year < 0) then -((-$year - 1) idiv 100 + 1) else ($year - 1) idiv 100 + 1
};

(: Every century some work is dated in, earliest first, as the form offers them. :)
declare function s:centuries() as array(*) {
  let $works := store:keys() ! store:get(.)[. instance of map(*) and exists(?tlg)]
  let $first := min($works?date) => s:century()
  let $last := max($works?end) => s:century()
  return array {
    for $c in ($first to $last)[. != 0]
    let $n := abs($c)
    let $suffix :=
      if ($n mod 100 idiv 10 = 1) then 'th'
      else ('st', 'nd', 'rd')[$n mod 10] otherwise 'th'
    return { 'value': string($c), 'label': `{$n}{$suffix} century {if ($c < 0) then 'BC' else 'AD'}` }
  }
};

(: The works whose dates overlap a range of years, each with its length in
   tokens. GLAUx's dates are a span the work was written in, often two centuries
   wide, so a work counts for any century it may be from: Plato, dated -500 to
   -301, is in the fifth century and the fourth. :)
declare function s:dated($from as xs:integer, $to as xs:integer) as map(*) {
  map:merge(
    for $k in store:keys()
    let $w := store:get($k)
    where $w instance of map(*) and exists($w?tlg) and $w?date <= $to and $w?end >= $from
    return map:entry($k, $w?tokens)
  )
};

(: Hits counted past this are reported as "more than", so a search for something
   common does not have to visit every match to say how many there are. :)
declare variable $s:cap := 10000;

(: Every stored value of a relation that a search for $base should match: the base
   itself and the variants built on it. Read from the index rather than listed, so
   a variant the scheme adds later is not missed. :)
declare function s:relation-values($base as xs:string) as xs:string* {
  index:attributes('syntax', $base)[tokenize(., '_')[1] = $base] ! string()
};

(: A constraint holds several values when a transliterated lemma reduces to
   several Greek ones (see s:lemma); any of them matches. :)
declare function s:values($field as xs:string, $value as xs:string*) as xs:string* {
  if ($field = 'relation') then $value ! s:relation-values(.) else $value
};

declare function s:match($w as element(w), $c as map(*)) as xs:boolean {
  every $k in map:keys($c) satisfies (
    if ($k = 'relation') then tokenize($w/@relation, '_')[1] = $c($k)
    else string($w/@*[name() = $k]) = $c($k)
  )
};

(: How many words carry a constraint's value, from the index's own counts. An
   estimate, since a value is counted under every attribute that holds it — a
   lemma and an identical form are counted together. :)
declare function s:estimate($field as xs:string, $value as xs:string*) as xs:integer {
  sum(
    for $v in s:values($field, $value)
    return index:attributes('syntax', $v)[. = $v]/@count ! xs:integer(.)
  )
};

declare function s:latin($q as xs:string) as xs:boolean {
  matches(normalize-unicode($q, 'NFD'), '[A-Za-z]')
};

(: The lemmas a typed lemma stands for. Greek is taken as written, NFC as
   syn:node stores it, whatever a keyboard produced. A transliteration is every
   lemma that reduces to the same Latin (syn:lat) — or, when none does, itself,
   so the search reports no matches rather than failing. :)
declare function s:lemma($value as xs:string) as xs:string+ {
  if (s:latin($value))
  then (db:attribute('lemmas', syn:lat($value), 'lat')/.. ! string()) otherwise $value
  else normalize-unicode($value, 'NFC')
};

(: Candidate heads, read from the attribute index on whichever single constraint,
   head or dependant, matches the fewest words. The other constraints are checked
   afterwards by s:match.

   Built to stay lazy, since a search stops at $s:cap hits and a common value
   matches millions of words — OBJ alone is 2.2 million, and reading them all
   took 4 s where the first 10,000 hits take 0.1 s. Each of these reads every
   match before returning the first, so each is avoided here and in s:hits:

   - db:attribute given several values: it is called once per value instead.
   - a path step such as `/..`, which sorts and deduplicates: `!` instead.
   - a call BaseX does not inline, whose result is built whole before it is
     returned: hence %basex:inline.
   - a declared return type, checked against the whole sequence once the call is
     inlined: hence none.
   - a filter `$ws[…]` over a bound sequence, which BaseX evaluates with the whole
     sequence as its context: s:hits filters with `for … where` instead.

   Hits therefore come grouped by value — every OBJ before any OBJ_CO — and in
   document order within each.

   A dependant's candidates become heads through their parents. A head with two
   matching dependants would then be reached twice, so it is only taken from the
   first of them. :)
declare function s:best($head as map(*), $dep as map(*)?) as map(*) {
  (
    for $c at $i in ($head, $dep)
    for $k in map:keys($c)
    let $estimate := s:estimate($k, $c($k))
    order by $estimate
    return { 'dep': $i = 2, 'field': $k, 'value': $c($k), 'estimate': $estimate }
  )[1]
};

declare %basex:inline function s:candidates($best as map(*), $dep as map(*)?) {
  for $value in s:values($best?field, $best?value)
  for $w in db:attribute('syntax', $value, $best?field) ! ..
  return
    if (not($best?dep)) then $w
    else if ($w/preceding-sibling::w[s:match(., $dep)]) then ()
    else $w/parent::w
};

(: $dated is the works of the requested period (s:dated), or empty for any. :)
declare %basex:inline function s:hits($head as map(*), $dep as map(*)?, $scope as xs:string?,
    $dated as map(*)?, $manual as xs:boolean) {
  let $best := s:best($head, $dep)
  (: A scope is searched by scanning it: a single work is small, and filtering
     index hits for the whole corpus by document would visit far more. So is a
     period whose works hold fewer words than the index offers candidates: the
     archaic works are a few hundred thousand, OBJ alone is 2.2 million. :)
  for $w in
    if (exists($scope)) then db:get('syntax', $scope)//w
    else if (exists($dated) and sum($dated?*) < $best?estimate)
      then map:keys($dated) ! db:get('syntax', .)//w
    else s:candidates($best, $dep)
  where s:match($w, $head)
    and (empty($dep) or (some $d in $w/w satisfies s:match($d, $dep)))
    and (not($manual) or $w/ancestor::sentence[1]/@analysis = 'manual')
    and (empty($dated) or $dated(urn:work(db:path($w))))
  return $w
};

(: The page of /read a sentence is on, or empty for a work read whole. The same
   division the pagers filter on: @div_book for the curated lists, the division
   seed/divisions.xq picked otherwise. :)
declare function s:page($work as xs:string, $sen as element(sentence)) as xs:string? {
  let $div :=
    if (exists(p:book-list($work))) then 'div_book'
    else store:get($work)?division
  return $sen/@*[name() = $div] ! string()
};

(: The citation shown with a hit, finest first. Also the read page's anchor for
   it: lines, sections, chapters and Stephanus pages are all anchored by their
   own value there. :)
declare function s:cite($sen as element(sentence)) as xs:string? {
  ($sen/@line, $sen/@div_section, $sen/@div_stephanus_section, $sen/@div_chapter,
   $sen/@*[starts-with(name(), 'div_')])[1] ! string()
};

(: A hit as the results list needs it: the sentence in reading order, with the
   head and its matching dependants marked. Elliptical nodes have no surface form
   and are left out; crasis fragments are spelled the way n:word spells them. :)
declare function s:hit($w as element(w), $dep as map(*)?) as map(*) {
  let $sen := $w/ancestor::sentence[1]
  let $work := urn:work(db:path($w))
  let $meta := store:get($work)
  let $deps := if (exists($dep)) then $w/w[s:match(., $dep)]/@id ! string()
  let $words := sort($sen//w[not(@artificial)][not(matches(@form, '-$'))], (),
    fn { xs:integer(@n) })
  return {
    'work': $work,
    'author': $meta?english-author,
    'title': $meta?english-title,
    'page': s:page($work, $sen) otherwise '',
    'cite': s:cite($sen) otherwise '',
    'manual': $sen/@analysis = 'manual',
    'words': array {
      for $x at $i in $words
      let $next := $words[$i + 1]
      return {
        'form': normalize-unicode(replace($x/@form, '^-(.*)', '$1'), 'NFC'),
        'space': empty($next) or n:pad-right($x, $next),
        'mark':
          if ($x is $w) then 'head'
          else if ($x/@id = $deps) then 'dep'
          else ''
      }
    }
  }
};

(: The works dated in the centuries from `from` to `to`, either of them open, or
   empty for neither. A century outside the vocabulary is rejected, as an unknown
   field is. :)
declare function s:period($from as xs:string?, $to as xs:string?) as map(*)? {
  let $known := s:centuries()?*?value
  let $from := $from[. != '']
  let $to := $to[. != '']
  return
    if (($from, $to)[not(. = $known)])
      then web:error(400, 'Unknown century: ' || ($from, $to)[not(. = $known)][1])
    else if (exists($from) and exists($to) and xs:integer($from) > xs:integer($to))
      then web:error(400, 'The date range ends before it starts.')
    else if (exists(($from, $to))) then s:dated(
      if (exists($from)) then s:first-year(xs:integer($from)) else -10000,
      if (exists($to)) then s:last-year(xs:integer($to)) else 10000
    )
};

(: The constraints a request makes on one side, as field -> value. Unknown
   fields and values outside a field's vocabulary are rejected rather than
   ignored, so a typo in a URL fails instead of silently widening the search. :)
declare function s:constraints($prefix as xs:string) as map(*) {
  map:merge(
    for $name in request:parameter-names()[starts-with(., $prefix || '.')]
    let $field := substring-after($name, '.')
    let $value := normalize-space(request:parameter($name)[1])
    where $value
    let $spec := $s:fields[?name = $field]
    return
      if (empty($spec)) then web:error(400, 'Unknown field: ' || $name)
      else if (array:size($spec?values) > 0 and not($value = $spec?values?*?value))
        then web:error(400, 'Unknown value for ' || $name || ': ' || $value)
      else if (string-length($value) > 64) then web:error(400, 'Value too long: ' || $name)
      else map:entry($field, if ($field = 'lemma') then s:lemma($value) else $value)
  )
};

declare
  %rest:GET
  %rest:path("/search")
  %rest:query-param("scope", "{$scope}")
  %rest:query-param("from", "{$from}")
  %rest:query-param("to", "{$to}")
  %rest:query-param("manual", "{$manual}")
  %rest:query-param("page", "{$page}", 1)
  %output:method("json")
  function s:search($scope as xs:string?, $from as xs:string?, $to as xs:string?,
      $manual as xs:string?, $page as xs:integer) {
  let $_ := store:read('glaux')
  let $head := s:constraints('h')
  let $dep-constraints := s:constraints('d')
  let $dep :=
    if (map:size($dep-constraints) > 0 or exists(request:parameter('d')))
    then $dep-constraints
  let $scope := $scope[. != '']
  let $dated := s:period($from, $to)
  return
    if (map:size($head) + map:size(($dep, {})[1]) = 0)
      then web:error(400, 'A search needs at least one field filled in.')
    else if (exists($scope) and not(matches($scope, '^tlg\w+(/tlg\w+)?$')))
      then web:error(400, 'Unknown scope: ' || $scope)
    else if ($page < 1) then web:error(400, 'Pages start at 1.')
    else
      let $hits := subsequence(s:hits($head, $dep, $scope, $dated, $manual = 'true'), 1, $s:cap + 1)
      let $total := count($hits)
      return {
        'total': min(($total, $s:cap)),
        'more': $total > $s:cap,
        'pageSize': $s:page-size,
        'hits': array {
          subsequence($hits, ($page - 1) * $s:page-size + 1, $s:page-size) ! s:hit(., $dep)
        }
      }
};

(: What the search form offers: every field with its vocabulary, every work for
   the scope picker, sorted by author and title, and the centuries to date by. :)
declare
  %rest:GET
  %rest:path("/search/vocabulary")
  %output:method("json")
  function s:vocabulary() {
  let $_ := store:read('glaux')
  return {
    'fields': array { $s:fields },
    'centuries': s:centuries(),
    'works': array {
      for $k in store:keys()
      let $w := store:get($k)
      where $w instance of map(*) and exists($w?tlg)
      order by $w?english-author, $w?english-title
      return { 'work': $w?tlg, 'author': $w?english-author, 'title': $w?english-title }
    }
  }
};

(: Lemma suggestions for the search form: those whose accent-free key (syn:key)
   starts with what was typed, or whose Latin key (syn:lat) does when it was typed
   in Latin letters, most frequent first. From the `lemmas` DB, which
   `just syntax` builds alongside the trees (seed/lemmas.xq). :)
declare
  %rest:GET
  %rest:path("/search/lemmas")
  %rest:query-param("q", "{$q}", "")
  %output:method("json")
  function s:lemmas($q as xs:string) {
  let $q := normalize-space($q)
  let $index := if (s:latin($q)) then 'lat' else 'key'
  let $key := if ($index = 'lat') then syn:lat($q) else syn:key($q)
  return array {
    if ($key != '' and string-length($key) <= 64) then
      (: U+FFFD sorts after every Greek and Latin letter, so the range is the prefix. :)
      let $ls := db:attribute-range('lemmas', $key, $key || char(0xFFFD), $index)/..
      return (
        for $l in $ls
        order by xs:integer($l/@n) descending
        return { 'lemma': string($l), 'count': xs:integer($l/@n) }
      )[position() <= 10]
  }
};
