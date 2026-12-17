set unstable
set script-interpreter := ["bash", "-euxo", "pipefail"]

export BASEX_HOME := x"~/.basex"

[group('db')]
[doc('Build every BaseX database, in order')]
seed: lsj glaux tei translations-db wiktionary-seed index divisions translated pagers titles normalized

[group('db')]
[doc('Build the lsj dictionary DB plus short-defs')]
lsj:
  basex -Q seed/shortdefs.xq
  basex -O ATTRINCLUDE=id -O TEXTINDEX=false \
        -c "CREATE DB lsj" \
        -Q seed/lsj.xq

# Load seed/wiktionary-defs.tsv into the shared store under 'wikt/' keys. Must run
# after `lsj` (whose shortdefs.xq clears the store) and before `index` (which
# writes the store out) — see the header comment in seed/wiktionary.xq.
[group('db')]
[doc('Load Wiktionary glosses into the shared store')]
wiktionary-seed:
  basex -Q seed/wiktionary.xq

[group('db')]
[doc('Create the empty normalized write-through cache DB')]
normalized:
  basex -c "SET UPDINDEX false" -c "SET TEXTINDEX false" -c "SET ATTRINDEX false" -c "CREATE DB normalized"

# Renders offline, in parallel batches each stored in one transaction (see
# seed/prerender.xq). Already cached entries are skipped, so an interrupted run
# picks up where it stopped.
[group('db')]
[doc('Fill the normalized cache with every page and definition (BaseX stopped)')]
prerender:
  #!/usr/bin/env bash
  set -euo pipefail
  if curl -s -o /dev/null http://localhost:8080/; then
    echo 'BaseX is running on :8080. Stop it first: two processes must not write one database.' >&2
    exit 1
  fi
  # Batch progress overwrites itself on one line; anything else, such as an
  # error, gets a line of its own.
  basex seed/prerender.xq 2>&1 >/dev/null | awk '
    /^(read|define): [0-9]+\/[0-9]+$/ { printf "\r\033[K%s", $0; fflush(); next }
    { printf "\r\033[K%s\n", $0 }
    END { print "" }'

# Everything production serves from the R2 bucket, as files under data/r2 (see
# seed/export.xq). Starts from a fresh directory so that `upload`, which deletes
# what the directory no longer holds, never keeps a page that is gone.
[group('db')]
[doc('Prerender, then write every page, translation and definition to data/r2')]
export: prerender
  rm -rf data/r2
  basex seed/export.xq

# Through R2's S3 API, since `cf r2 objects put` sends one file per command.
# Needs an rclone remote named `r2`: see DEPLOYMENT.md. --checksum compares MD5s,
# which R2 keeps as the ETag of a file this small, so only what changed is sent.
[group('deploy')]
[doc('Sync data/r2 to the R2 bucket')]
upload:
  rclone sync data/r2 r2:oxytone-data --checksum --fast-list --transfers 32 --progress

[group('db')]
[doc('Build the glaux treebank DB')]
glaux:
  basex -O MAXCATS=10000 -O ATTRINCLUDE=id,head,form,lemma,relation,speaker,div_chapter,div_section,analysis \
        -c "CREATE DB glaux glaux/"

# The treebank as nested dependency trees, for corpus search (repo/syntax.xqm).
# Reads glaux, so it has to run after it. Indexed on what a search filters by;
# there is no text to index, since every value lives in an attribute.
#
# INTPARSE: the JDK's parser refuses elements nested more than 100 deep, and
# machine-parsed sentences reach 139 — long chains of coordinated clauses, each
# hanging off the last.
[group('db')]
[doc('Build the syntax DB of nested dependency trees, and the lemmas DB from it')]
syntax:
  #!/usr/bin/env bash
  set -euo pipefail
  # 2.4 GB of XML: staged here rather than in /tmp, which is often RAM-backed.
  dir=$(mktemp -d -p . syntax.XXXXXX)
  trap 'rm -rf "$dir"' EXIT
  basex -b dir="$dir" seed/syntax.xq
  basex -O INTPARSE=true -O TEXTINDEX=false \
        -O ATTRINCLUDE=lemma,form,relation,pos,person,number,tense,mood,voice,gender,case,degree,animacy,analysis \
        -c "CREATE DB syntax $dir"
  basex seed/lemmas.xq

# Homer only. m:merge is the sole reader of this DB, and it switches on
# 'tlg0012', so the other 88 authors in tei/ were 98% of the database (216 MB ->
# 5 MB) and were never queried. Speaker labels for the tragedians and Plato come
# from @speaker on the GLAUx treebank, not from TEI.
#
# Added under an explicit tlg0012 path rather than `CREATE DB tei tei/tlg0012`,
# which would strip that segment and break the `{$author}/{$work}` lookup.
#
# Greek editions only: `just translations` puts English ones beside them, and
# m:merge takes the first document under a work, which would then be English.
[group('db')]
[doc('Build the tei DB (Homer only)')]
tei:
  basex -O STRIPNS=true -c "CREATE DB tei"
  basex -O STRIPNS=true -O 'CREATEFILTER=*-grc*.xml' -c "OPEN tei; ADD TO tlg0012 tei/tlg0012"

# Every *-eng*.xml under tei/, which `just translations` puts there. Created empty
# when that has not been run: the DB is what webapp/translate.xqm queries, and an
# absent one is an error rather than the "no translation for this work" it should
# read as.
#
# Added under an explicit {author}/{work} path for the same reason as `tei`, so
# db:get('translations', '{$author}/{$work}') finds them.
[group('db')]
[doc('Build the English translations DB')]
translations-db:
  basex -O STRIPNS=true -c "CREATE DB translations"
  basex -O STRIPNS=true -Q seed/translations.xq

[group('db')]
[doc('Build the work-metadata index')]
index:
  basex -Q seed/index.xq

# Decide the page division for works that paginate automatically. Extends the
# metadata `index` writes, so it has to run after it.
[group('db')]
[doc('Decide page divisions for auto-paginated works')]
divisions:
  basex -Q seed/divisions.xq

# Extends the metadata `index` writes, so it has to run after it.
[group('db')]
[doc('Flag which works have an English translation')]
translated:
  basex -Q seed/translated.xq

# Titles for the pages of works divided by fable (seed/page-titles.tsv). Writes into
# the same store as `index`, so it has to run after it.
[group('db')]
[doc('Store page titles for works divided into short pieces')]
titles:
  basex -Q seed/titles.xq

# Store the hand-curated per-work book lists that `p:curated-pager` reads. Writes
# into the same store as `index`, so it has to run after it.
[group('db')]
[doc('Store the hand-curated per-work book lists')]
pagers:
  basex -Q seed/pagers.xq


# Syntactic-complexity measures (MDD, MHD, non-projectivity) over a sample of the
# treebank, written to out/*.tsv. Analysis, not seeding — reads the glaux DB and
# the store, writes neither, so it can run any time after `just seed`.
[group('db')]
[doc('Syntactic-complexity measures over the treebank -> out/*.tsv')]
complexity:
  basex -Q seed/complexity.xq

[group('dev')]
[doc('Start the BaseX HTTP server')]
basex:
  basexhttp -d

# SvelteKit on :5173, with BaseX behind it: in development /data/ is forwarded to
# BaseX (src/routes/data/[...path]/+server.ts) rather than read from R2. BaseX is
# started only if it isn't already running, and is left running on exit.
[group('dev')]
[doc('Run SvelteKit on http://localhost:5173, starting BaseX if needed')]
dev:
  #!/usr/bin/env bash
  set -euo pipefail
  if ! curl -sf -o /dev/null http://localhost:8080/; then
    # -S detaches; plain `basexhttp` runs in the foreground and would block.
    echo "starting basex ..."
    basexhttp -S
    until curl -sf -o /dev/null http://localhost:8080/; do sleep 0.5; done
  fi
  pnpm dev --port 5173 --strictPort --open


[group('install')]
[doc('Install JS dependencies with pnpm')]
install:
  pnpm install

# Refresh seed/wiktionary-defs.tsv from the kaikki.org dump (41.5 MB download).
# Only needed to update the data: the TSV is tracked in git and `just seed` reads
# it, not the dump. The upstream .jsonl is deprecated and may be removed.
[group('install')]
[doc('Refresh seed/wiktionary-defs.tsv from the kaikki.org dump')]
wiktionary:
  python3 seed/wiktionary.py

[group('install')]
[doc('Download and unzip corpus.zip')]
corpus:
  wget https://github.com/Vincent-Carrier/oxytone/releases/download/1.2/corpus.zip
  unzip corpus.zip

# Kept out of `corpus` and out of corpus.zip: 770 files, 118 MB, against a 5 MB
# archive. Covers 634 of the works in glaux/.
[group('install')]
[doc('Download Perseus English translations into tei/')]
translations:
  wget -O canonical-greekLit.tar.gz \
    https://codeload.github.com/PerseusDL/canonical-greekLit/tar.gz/refs/heads/master
  python3 seed/translations.py canonical-greekLit.tar.gz
  rm -f canonical-greekLit.tar.gz

[group('install')]
[doc('Install Saxon-HE into the BaseX custom lib dir')]
saxon:
  wget https://github.com/Saxonica/Saxon-HE/releases/download/SaxonHE12-5/SaxonHE12-5J.zip
  unzip -o SaxonHE12-5J.zip -d saxon-he/
  mkdir -p "$BASEX_HOME/lib/custom/"
  # Saxon needs its main jar plus the xmlresolver jars (nested under lib/).
  # Skip the test/xqj/jline jars: unused, and test/xqj can shadow classes.
  cp saxon-he/saxon-he-12.5.jar \
     saxon-he/lib/xmlresolver-5.2.2.jar \
     saxon-he/lib/xmlresolver-5.2.2-data.jar \
     "$BASEX_HOME/lib/custom/"
  rm -rf SaxonHE12-5J.zip saxon-he/


# Only Homer's TEI is shipped: m:merge is the sole consumer of tei/ and switches
# on tlg0012, so the other 88 authors were 175 MB of the archive that nothing
# ever read. Speaker labels come from @speaker on the treebank, not from TEI.
[group('install')]
[doc('Zip the corpus and publish it as a GitHub release')]
release tag:
  # -x 'tei/*eng*': `just translations` drops Perseus English translations next
  # to Homer's Greek TEI, and those are the 118 MB this archive deliberately omits.
  # Scoped to tei/ because every lsj/ file is also named perseus-eng*.
  zip -r corpus.zip glaux/ tei/tlg0012/ lsj/ -x 'tei/*eng*'
  gh release create {{tag}} corpus.zip --title {{tag}} --notes "Corpus archive: glaux/, tei/tlg0012/, lsj/"
  rm -f corpus.zip

# Builds the Worker and deploys it with the static assets. The data it reads is
# in R2, uploaded separately by `just upload`, so an app deploy sends neither.
[group('deploy')]
[doc('Build, then deploy the Worker to Cloudflare')]
deploy: push-main
  pnpm exec cf deploy
  git rev-parse HEAD > .last-deploy

[private]
[script]
push-main:
  branch=$(git branch --show-current)
  if [ "$branch" != main ]; then
    echo "Refusing to deploy from '$branch': check out main first." >&2
    exit 1
  fi
  git push

# `cf` has no live log tail yet, so this borrows Wrangler's for the one command.
[group('deploy')]
[doc("Tail the Worker's live logs")]
logs:
  pnpm dlx wrangler tail oxytone
