module namespace p = 'paginate';
import module namespace xsm = "xsm";

declare namespace xsl = "http://www.w3.org/1999/XSL/Transform";

(: The hand-curated page list for a work, or empty if it has none. Written by
   seed/pagers.xq under a "books/" prefix — the store is a single keyspace, so
   prefixes are what keep these apart from the work metadata and LSJ shortdefs.

   They are data rather than a rule because the lists are not all plain ranges:
   some have gaps, a preface, or labels like "17/18". :)
declare function p:book-list($urn as xs:string) {
  let $_ := store:read('glaux')
  return store:get('books/' || $urn)
};

(: The fallback pager for works long enough to need paging but with no curated
   book list, so a text divided by fable or oration pages like one divided by
   book. Which division to use, and its page list, are precomputed by
   seed/divisions.xq: deciding it here would mean scanning //word for two dozen
   candidate attributes on every request, once per work on the index page. :)
declare function p:auto-pager($urn as xs:string) {
  let $_ := store:read('glaux')
  let $meta := store:get($urn)
  where exists($meta?division)
  return p:div-pager($meta?division, $meta?pages?*, store:get('titles/' || $urn))
};

(: How to page a work, or empty for one that is read whole. A pager is a map of
   `get` (a treebank and a page label -> that page's sentences), `list` (every page
   label, in reading order), `format` (a label -> its heading, "Book 3"),
   `label` (a label -> its shorter form in the nav) and `heading` (the plural noun
   naming the whole list, "Books"). Curated lists win over the division picked
   automatically. :)
declare function p:pager($urn as xs:string) {
  p:curated-pager($urn) otherwise p:auto-pager($urn)
};

(: Whether a work exists and, if a page is asked for, whether that work has it.
   The read route takes everything after the work as the page, so without this any
   path below a work renders, and gets cached, as a page of it. A work read whole
   has no pages to ask for. :)
declare function p:exists($urn as xs:string, $page as xs:string?) as xs:boolean {
  let $_ := store:read('glaux')
  return exists(store:get($urn)) and (empty($page) or $page = p:pager($urn)?list ! string())
};

(: Homer is the one text numbered by Greek letter as well as by digit. :)
declare variable $p:greek-numbered := ('tlg0012/tlg001', 'tlg0012/tlg002');

declare function p:curated-pager($urn as xs:string) {
  let $books := p:book-list($urn)
  where exists($books)
  return
    if ($urn = $p:greek-numbered)
    then p:homer-pager($books?*)
    else p:book-pager($books?*)
};

declare function p:homer-pager($list) {
  let $format := fn($n) { `Book {$n} ({p:greek-numeral($n)})` }
  return map {
    'get': fn($tb, $n) {
      let $page := $n otherwise head($list)
      return $tb transform with {
        delete nodes .//sentence[string(./word[1]/@div_book) != string($page)]
      }
    },
    'list': $list,
    'heading': 'Books',
    'format': $format,
    'label': $format
  }
};


(: Same shape as p:book-pager, but filters on whichever division attribute the
   text uses rather than assuming @div_book. $titles maps page labels to the
   titles seed/titles.xq stored for them, if the work has any: a titled page is
   named by its title alone, in the nav and the heading alike. :)
declare function p:div-pager($div as xs:string, $list, $titles as map(*)?) {
  let $label := replace(replace($div, '^div_', ''), '_', ' ')
  let $name := `{upper-case(substring($label, 1, 1))}{substring($label, 2)}`
  (: Past a couple of dozen entries the noun is repeated more than it is read,
     and at 359 fables it was three times the width of the number it labels. Long
     numbered runs get the bare numeral; short lists keep the word. :)
  let $terse := empty($titles) and count($list) > 24
    and every($list, fn { string(.) castable as xs:integer })
  return map {
    'get': fn($tb, $n) {
      let $page := $n otherwise head($list)
      return $tb transform with {
        delete nodes .//sentence[string((./word/@*[name() = $div])[1]) != string($page)]
      }
    },
    'list': $list,
    'terse': $terse,
    'titled': exists($titles),
    (: Plural for the heading over the list. A consonant before a final "y" takes
       "-ies", which is what "homily" needs; everything else the corpus divides by
       — book, chapter, oration, psalm, fable, letter — takes a plain "s".
       "Fabula" is the one Latin label and would want "fabulae", but it names a
       single work and an English "s" is the lesser wrong. :)
    'heading':
      if (matches($name, '[^aeiouAEIOU]y$'))
      then replace($name, 'y$', 'ies')
      else `{$name}s`,
    (: The heading always spells the division out ("Fables, Fable 7"); only the
       nav list goes terse, where the noun is repeated hundreds of times. :)
    'format': fn($n) { $titles?(string($n)) otherwise `{$name} {$n}` },
    'label': fn($n) {
      $titles?(string($n)) otherwise (if ($terse) then string($n) else `{$name} {$n}`)
    }
  }
};

(: Both sides of the page comparisons below are wrapped in string(). @div_book is
   untyped, so comparing it against the integer a book list holds promotes both to
   xs:double, and a label like "17/18" — one page covering two books — is not a
   number. That raised FORG0001 and 500ed tlg0081/tlg001 on every page.

   It bit that one work because its list is integers with a single string among
   them: the promotion is what the integer side forces. A list that is strings
   throughout ("praef", "priora") compares as strings already and was unaffected,
   but it is the same latent bug, so all three sites compare as strings. :)
declare function p:book-pager($list) {
  let $format := fn($n) {
    typeswitch ($n) {
      case xs:integer return `Book {$n}`
      default return switch ($n) {
        case 'praef' return "Preface"
        default return $n
      }
    }
  }
  (: Book lists are short enough that the nav reads the same as the heading. :)
  return map {
    'get': fn($tb, $n) {
      let $page := $n otherwise head($list)
      return $tb transform with {
        delete nodes .//sentence[string(./word[1]/@div_book) != string($page)]
      }
    },
    'list': $list,
    'heading': 'Books',
    'format': $format,
    'label': $format
  }
};

(: The pages either side of the current one, as a map of `prev` and `next`, each
   a map of `id` and `label` or absent at the ends of the work. Empty for a work
   that does not paginate.

   Here rather than in the frontend because the order lives here: `list` is the
   reading order, which for the curated lists is neither numeric nor sortable —
   "praef" precedes book 1, and "17/18" is one page, not two. Comparing labels in
   TypeScript would have to reconstruct that. :)
declare function p:neighbours($urn as xs:string, $page) {
  let $pager := p:pager($urn)
  where exists($pager)
  let $list := $pager?list
  (: The same fallback the renderers apply: a paginated work requested with no
     page shows its first, so the neighbours are that page's. :)
  let $current := $page otherwise head($list)
  let $i := index-of($list ! string(.), string($current))[1]
  where exists($i)
  return map {
    'prev': if ($i > 1) then p:page-ref($pager, $list[$i - 1]),
    'next': if ($i < count($list)) then p:page-ref($pager, $list[$i + 1])
  }
};

(: A page as the nav needs it: the id that builds the href, and the spelled-out
   label. `format` rather than `label` because a terse list gives a bare numeral,
   which reads as a page number in the grid it sits in but not on a button. :)
declare %private function p:page-ref($pager, $n) {
  map { 'id': string($n), 'label': $pager?format($n) }
};

(: The nth capital Greek letter, as Homer's books are traditionally numbered.
   Counting from Α at U+0391, book 18 onward shifts by one to step over final
   sigma (U+03A2 is unassigned, and ς is not used as a numeral). :)
declare function p:greek-numeral($num) as xs:string {
  let $n := $num cast as xs:integer
  let $char := if ($n < 18) then $n - 1 else $n
  return char(0x0391 + $char)
};
