module namespace idx = "oxytone/index";
import module namespace p = "paginate";

(: The corpus index: every work, grouped by century and then author. Works of 2000
   tokens or fewer are marked short — mostly fragments and spurious attributions,
   which crowd out the texts anyone came to read, so the home page hides them by
   default. :)
declare %rest:path("")
        %rest:GET
        %output:method("html")
        function idx:get-index() {
  let $_ := store:read('glaux')
  for $k in store:keys()
    let $work := store:get($k)
    (: The store also holds LSJ shortdefs (Greek lemma -> gloss string) and page
       titles (maps, like the metadata, but without a ?tlg), so skip anything
       that isn't a work's metadata. :)
    where $work instance of map(*) and exists($work?tlg)
    group by $date := $work?date
    order by $date
    (: GLAUx dates are signed years, negative for BC. Rounded to the century and
       made positive, they read as a decade label ("400s BC"). :)
    return <section class="century">
      <h2>
        {abs(1 + round($date div 100)) * 100}
        <small>s   </small>{" "}
        {if ($date > -101) then 'AD' else 'BC'}
      </h2>
      <ul class="authors">{
        for $author-in-date in $work
        group by $author := $author-in-date?english-author
          return
            <li>
              <details class="author" open="">
                <summary><span>{$author}</span></summary>
                <ul class="works">
                  {for $work in $author-in-date return idx:work($work)}
                </ul>
              </details>
            </li>
      }</ul>
    </section>
};

declare function idx:work($work) {
  let $pager := p:pager($work?tlg)
  return
    <li>
      {if ($work?fragmentary) then attribute data-fragmentary {}}
      {if ($work?tokens <= 2000) then attribute data-short {}}
      {if (exists($pager)) then (
        (: Paged works open on their first page; the rest of the pages wait in a
           tooltip, shown on hover or by tapping the page count. As square as three
           columns allow, past which the tooltip grows down and scrolls. :)
        let $id := `pages-{translate($work?tlg, '/', '-')}`
        let $n := count($pager?list)
        let $cols := min((3, ceiling(math:sqrt($n))))
        return (
          <a data-sveltekit-preload-code=""
             href="{`read/{$work?tlg}/{head($pager?list)}`}">{$work?english-title}</a>,
          <button class="page-count" popovertarget="{$id}">{$n}</button>,
          <ol class="pages" id="{$id}" popover="" style="{`--rows: {ceiling($n div $cols)}`}">
          {for $n in $pager?list
            return <li>
              {
                (: Long titles are cut short with an ellipsis; the full one is kept
                   for hover. :)
                let $label := $pager?format($n)
                return <a data-sveltekit-preload-code="" href="{`read/{$work?tlg}/{$n}`}">{
                  if (string-length($label) > 30) then attribute title {$label},
                  $label
                }</a>
              }
            </li>}
          </ol>
        )
      ) else
        (: Works short enough to read whole link straight to the text. ?tlg is
           already the full URN, suffix included — see urn:work. :)
        <a data-sveltekit-preload-code="" href="{`read/{$work?tlg}`}">{$work?english-title}</a>}
    </li>
};
