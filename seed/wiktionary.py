#!/usr/bin/env python3
"""Distill the kaikki.org Wiktionary dump into seed/wiktionary-defs.tsv.

Only needed to refresh the data — `just seed` reads the tracked TSV, not the
dump. The upstream .jsonl is marked deprecated and slated for removal (the
replacement is a 23 GB all-languages extract), hence the tracked copy.

The dump is streamed line by line, so memory stays constant regardless of the
390 MB uncompressed size.
"""

import gzip
import json
import sys
import tempfile
import urllib.request
from pathlib import Path

URL = (
    'https://kaikki.org/dictionary/Ancient%20Greek/'
    'kaikki.org-dictionary-AncientGreek.jsonl.gz'
)

ROOT = Path(__file__).resolve().parent
OUT = ROOT / 'wiktionary-defs.tsv'
COGNATES_OUT = ROOT / 'wiktionary-cognates.tsv'
CACHE = Path(tempfile.gettempdir()) / 'kaikki-grc.jsonl.gz'

# The Greek letters themselves, not words — ~20% of entries.
SKIP_POS = {'character', 'symbol'}

# Which cognate languages are worth showing a classicist: attested Germanic and
# Romance, the families an English-speaking reader already half-knows. Seeing
# that λόγος and Latin `legere` are the same word is the moment etymology earns
# its place on the page.
#
# Deliberately excluded, though the dump offers them: Sanskrit and Gothic (real
# cognates, but a reader who cannot read Devanagari or Gothic script learns
# nothing from being shown one), Armenian, Lithuanian, Slavic and Sumerian.
GERMANIC = {
    'en', 'ang', 'enm', 'sco',
    'de', 'goh', 'gmh', 'nl', 'dum', 'odt', 'osx', 'yi',
    'non', 'is', 'da', 'sv', 'no', 'nb', 'nn', 'fo',
    'ofs', 'fy', 'af',
}
ROMANCE = {
    'la', 'it', 'fr', 'fro', 'frm', 'es', 'osp', 'pt', 'ro', 'ca', 'oc',
    'gl', 'sc', 'rm', 'ast', 'an', 'scn', 'nap', 'vec', 'lld', 'co',
    'roa-opt', 'roa-pro',
}
COGNATE_LANGS = GERMANIC | ROMANCE

# The proto-form the word descends from, shown above the cognates: it is the
# reason they are a list rather than a pile of foreign words. Reconstructed
# rather than attested, hence the asterisk Wiktionary gives these forms.
ROOT_LANGS = {
    'ine-pro': 'PIE',
    'grk-pro': 'Proto-Hellenic',
}

# How each code is labelled in the sidebar. Anything absent falls back to the
# code itself, which is ugly enough to notice and fix.
LANG_NAMES = {
    'en': 'English', 'ang': 'Old English', 'enm': 'Middle English', 'sco': 'Scots',
    'de': 'German', 'goh': 'Old High German', 'gmh': 'Middle High German',
    'nl': 'Dutch', 'dum': 'Middle Dutch', 'odt': 'Old Dutch',
    'osx': 'Old Saxon', 'yi': 'Yiddish', 'non': 'Old Norse', 'is': 'Icelandic',
    'da': 'Danish', 'sv': 'Swedish', 'no': 'Norwegian', 'nb': 'Norwegian',
    'nn': 'Norwegian', 'fo': 'Faroese', 'ofs': 'Old Frisian', 'fy': 'Frisian',
    'af': 'Afrikaans',
    'la': 'Latin', 'it': 'Italian', 'fr': 'French', 'fro': 'Old French',
    'frm': 'Middle French', 'es': 'Spanish', 'osp': 'Old Spanish',
    'pt': 'Portuguese', 'ro': 'Romanian', 'ca': 'Catalan', 'oc': 'Occitan',
    'gl': 'Galician', 'sc': 'Sardinian', 'rm': 'Romansch', 'ast': 'Asturian',
    'an': 'Aragonese', 'scn': 'Sicilian', 'nap': 'Neapolitan',
    'vec': 'Venetian', 'lld': 'Ladin', 'co': 'Corsican',
    'roa-opt': 'Old Portuguese', 'roa-pro': 'Old Provençal',
}


def download(dest: Path) -> None:
    if dest.exists() and dest.stat().st_size > 0:
        print(f'using cached {dest} ({dest.stat().st_size / 1e6:.1f} MB)')
        return
    print(f'downloading {URL} -> {dest}')
    urllib.request.urlretrieve(URL, dest)
    print(f'downloaded {dest.stat().st_size / 1e6:.1f} MB')


def clean(text: str) -> str:
    """Collapse whitespace so the field can't break the TSV."""
    return ' '.join(text.split())


def gloss(sense: dict) -> str | None:
    """Prefer raw_glosses: it keeps the register label — "(derogatory) a bitch".

    It is present on only ~23% of senses, so glosses (always present) is the
    fallback.

    Wiktextract flattens sub-senses into extra list entries, so a gloss can
    arrive as ['The meaning is uncertain. Possibilities include:', 'inviolable']
    where the real definition is the tail. Joining keeps it; taking [0] alone
    would leave a dangling colon.
    """
    for key in ('raw_glosses', 'glosses'):
        values = sense.get(key)
        if values:
            return clean(' '.join(values))
    return None


def entry_rows(entry: dict):
    """Yield (lemma, pos, joined-glosses) for one dump entry, if it has any."""
    if entry.get('pos') in SKIP_POS:
        return

    senses = entry.get('senses') or []
    # Drop inflected-form stubs ("present active participle of κῠ́ω"); if every
    # sense is one, the entry carries no definition at all.
    content = [s for s in senses if not (s.get('form_of') or s.get('alt_of'))]
    glosses = [g for g in (gloss(s) for s in content) if g]
    if not glosses:
        return

    word = entry.get('word')
    pos = entry.get('pos')
    if not word or not pos:
        return

    # Preserve sense order, but drop repeats — some entries restate a gloss
    # across senses that differ only in tags. A parent sense also arrives
    # alongside each of its sub-senses, which repeat it verbatim as their own
    # prefix ("… Possibilities include:" then "… Possibilities include: X"), so
    # drop any gloss another one merely extends.
    unique = [
        g
        for i, g in enumerate(glosses)
        if not any(o != g and o.startswith(g) for o in glosses)
        and g not in glosses[:i]
    ]
    yield clean(word), clean(pos), ' | '.join(unique)


def cognate_row(entry: dict):
    """Yield (lemma, root, cognates) for one entry, if it has either.

    Both come from etymology_templates, which wiktextract has already parsed out
    of the prose — `cog` for a sibling language, `inh`/`der` for the proto-form.
    Reading those beats parsing etymology_text, which is free-form ("Cognates
    include Latin … and Old English …").

    Cognates are packed one per `|` group as lang/form/gloss, the same pipe
    convention the definitions file uses, so both are read by the same splitter
    on the other end.
    """
    if entry.get('pos') in SKIP_POS:
        return

    word = entry.get('word')
    if not word:
        return

    root = ''
    cognates = []
    for t in entry.get('etymology_templates') or []:
        args = t.get('args') or {}
        name = t.get('name')

        # The first ancestor named wins: templates run oldest-first, so a word
        # inherited from Proto-Hellenic out of PIE takes the PIE form, which is
        # the one that explains the cognates below it.
        if name in ('inh', 'der') and not root:
            label = ROOT_LANGS.get(args.get('2', ''))
            form = clean(args.get('3', ''))
            if label and form:
                gloss_ = clean(args.get('t') or args.get('4', ''))
                # A gloss that is itself a starred form is an alternate
                # reconstruction ("*-eh-nos"), not a meaning — 95 of the 695 —
                # and it reads as nonsense in a column of English glosses.
                if gloss_.startswith('*'):
                    gloss_ = ''
                root = f'{label} {form}' + (f' “{gloss_}”' if gloss_ else '')
            continue

        if name != 'cog':
            continue
        code = args.get('1', '')
        if code not in COGNATE_LANGS:
            continue
        form = clean(args.get('2', ''))
        if not form:
            continue
        lang = LANG_NAMES.get(code, code)
        gloss_ = clean(args.get('t') or args.get('4', ''))
        # Slashes separate the fields within one cognate, so anything that
        # already contains one would split wrong.
        parts = [p.replace('/', '⁄') for p in (lang, form, gloss_)]
        cognates.append('/'.join(parts))

    if not root and not cognates:
        return

    # The same language and form twice is one fact stated twice.
    yield clean(word), root, ' | '.join(dict.fromkeys(cognates))


def main() -> int:
    download(CACHE)

    rows: list[tuple[str, str, str]] = []
    cognates: list[tuple[str, str, str]] = []
    entries = 0
    with gzip.open(CACHE, 'rt', encoding='utf-8') as f:
        for line in f:
            line = line.strip()
            if not line:
                continue
            try:
                entry = json.loads(line)
            except json.JSONDecodeError:
                continue
            entries += 1
            rows.extend(entry_rows(entry))
            cognates.extend(cognate_row(entry))

    # Deterministic output so refreshes produce clean diffs. Sorting by lemma
    # then pos also groups each lemma's parts of speech together, which is the
    # order seed/wiktionary.xq folds them into an array.
    rows.sort(key=lambda r: (r[0], r[1]))

    with OUT.open('w', encoding='utf-8', newline='\n') as f:
        f.write('lemma\tpos\tdef\n')
        for lemma, pos, defs in rows:
            f.write(f'{lemma}\t{pos}\t{defs}\n')

    lemmas = len({r[0] for r in rows})
    print(f'{entries} entries in -> {len(rows)} rows ({lemmas} lemmas) -> {OUT}')

    # Etymology sits on the entry, not on each sense, so a lemma with several
    # parts of speech repeats it — keep the first, which is the richest often
    # enough not to be worth scoring.
    best: dict[str, tuple[str, str]] = {}
    for lemma, root, cogs in cognates:
        if lemma not in best:
            best[lemma] = (root, cogs)

    with COGNATES_OUT.open('w', encoding='utf-8', newline='\n') as f:
        f.write('lemma\troot\tcognates\n')
        for lemma in sorted(best):
            root, cogs = best[lemma]
            f.write(f'{lemma}\t{root}\t{cogs}\n')

    print(f'{len(best)} lemmas with a root or cognates -> {COGNATES_OUT}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
