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

# Goes through the server rather than writing the cache itself, so it renders
# exactly what a reader would get, and can warm the droplet's cache too:
# `just prerender https://oxytone.xyz/basex 4`. Already cached paths come back at
# once, so an interrupted run picks up where it stopped. The path list is read
# from this machine's databases, which are the ones the droplet is shipped.
[group('db')]
[doc('Fill the normalized cache with every page and definition, via a running BaseX')]
prerender url='http://localhost:8080' jobs=num_cpus():
  #!/usr/bin/env bash
  set -euo pipefail
  paths=$(mktemp)
  trap 'rm -f "$paths"' EXIT
  basex -Q seed/prerender.xq > "$paths"
  sed 's|.*|url = "{{url}}/&"\noutput = "/dev/null"|' "$paths" \
    | curl --silent --parallel --parallel-max {{jobs}} --config - --write-out '%{http_code} %{url}\n' \
    | awk -v total="$(wc -l < "$paths")" '
        $1 != 200 { failed++; print }
        NR % 1000 == 0 || NR == total { printf "%d/%d\n", NR, total > "/dev/stderr" }
        END { if (failed) { print failed " failed"; exit 1 } }'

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

[group('dev')]
[doc('Run SvelteKit alone on :5173 (no Caddy)')]
svelte:
  pnpm dev

# Run the whole stack behind Caddy on http://localhost:5000.
#
# Going through Caddy (rather than hitting `pnpm dev` on :5173) is what makes
# /basex/* same-origin: BaseX sends no CORS headers, so the browser blocks a
# direct cross-port fetch. PUBLIC_BASEX_URL is baked in at build time, so it has
# to be set here too — same reason as `build-local`.
#
# BaseX is started only if it isn't already running, and is left running on exit;
# Caddy and Vite are stopped with the recipe.
[group('dev')]
[doc('Run the whole stack behind Caddy on http://localhost:5000')]
dev:
  #!/usr/bin/env bash
  set -euo pipefail
  # Job control, so each background job leads its own process group and can be
  # killed as a group (see cleanup below).
  set -m
  if ! curl -sf -o /dev/null http://localhost:8080/; then
    # -S detaches; plain `basexhttp` (and `-d`, which only enables debug output)
    # runs in the foreground and would block the rest of this recipe.
    echo "starting basex ..."
    basexhttp -S
    until curl -sf -o /dev/null http://localhost:8080/; do sleep 0.5; done
  fi
  caddy run --config Caddyfile.dev &
  caddy_pid=$!
  PUBLIC_BASEX_URL=/basex/ pnpm dev --port 5173 --strictPort &
  vite_pid=$!
  # :5000, never Vite's :5173 — PUBLIC_BASEX_URL is the relative /basex/, which
  # only resolves through Caddy. Opening :5173 directly 404s every BaseX fetch and
  # leaves the catalogue empty, which reads as a broken app rather than a wrong
  # URL. Asking rather than just opening, since a browser may already be on it.
  if [ -t 0 ] && command -v xdg-open >/dev/null; then
    # Bounded: if Caddy or Vite failed to come up, their own errors are the useful
    # output, and blocking here would hide them behind a hung prompt.
    for _ in $(seq 40); do
      curl -sf -o /dev/null http://localhost:5000/ && break
      sleep 0.5
    done
    read -rp "open http://localhost:5000/ ? [Y/n] " reply
    case "$reply" in [Nn]*) ;; *) xdg-open http://localhost:5000/ >/dev/null 2>&1 & ;; esac
  fi
  # Kill each child's whole process group: pnpm spawns vite as a grandchild, so
  # signalling pnpm alone would strand the dev server holding port 5173.
  cleanup() {
    trap - EXIT INT TERM
    for pid in $caddy_pid $vite_pid; do
      kill -- -$pid 2>/dev/null || kill $pid 2>/dev/null || true
    done
    # Escalate: both hold their listening sockets open briefly after SIGTERM, and
    # a lingering vite keeps :5173 bound so the next `just dev` fails to start.
    for _ in 1 2 3 4 5 6 7 8 9 10; do
      if ! kill -0 $caddy_pid 2>/dev/null && ! kill -0 $vite_pid 2>/dev/null; then
        return 0
      fi
      sleep 0.2
    done
    for pid in $caddy_pid $vite_pid; do
      kill -9 -- -$pid 2>/dev/null || kill -9 $pid 2>/dev/null || true
    done
  }
  trap cleanup EXIT INT TERM
  echo "oxytone -> http://localhost:5000"
  wait -n $caddy_pid $vite_pid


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

# Build the SvelteKit adapter-node output for production. PUBLIC_BASEX_URL is a
# build-time ($env/static/public) var, so it must be set here for the deployed
# app to reach BaseX through Caddy. During SSR the relative prefix is swapped for
# a direct localhost call (see src/lib/api.ts). Produces a self-contained build/
# (see ssr.noExternal in vite.config.ts).
[group('deploy')]
[doc('Build the production SvelteKit output into build/')]
build-local:
  PUBLIC_BASEX_URL=/basex/ pnpm build

# Deploy to the droplet in deploy/inventory.ini. Builds the frontend first, then
# runs the Ansible playbook (which rsyncs webapp/, repo/, the prebuilt data/ DBs,
# and build/), skipping the system setup that `provision` does. See DEPLOYMENT.md
# for the pre-flight checklist.
[group('deploy')]
[doc('Build, then deploy to the droplet via Ansible')]
deploy: push-main build-local
  ANSIBLE_CONFIG=deploy/ansible.cfg ansible-playbook -i deploy/inventory.ini deploy/oxytone.yml -e @deploy/vars.yml --skip-tags provision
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

# The whole playbook: packages, firewall, Caddy, Node, BaseX and Saxon, then the
# deploy. For a new droplet, or after changing a version in deploy/vars.yml.
[group('deploy')]
[doc('Set up the droplet, then deploy to it')]
provision: push-main build-local
  ANSIBLE_CONFIG=deploy/ansible.cfg ansible-playbook -i deploy/inventory.ini deploy/oxytone.yml -e @deploy/vars.yml
  git rev-parse HEAD > .last-deploy

[group('deploy')]
[doc('Tail the BaseX service log on the droplet')]
logs-basex:
  ansible oxytone -i deploy/inventory.ini -a 'journalctl -u oxytone-basex -f -n 200'

[group('deploy')]
[doc('Tail the web service log on the droplet')]
logs-web:
  ansible oxytone -i deploy/inventory.ini -a 'journalctl -u oxytone-web -f -n 200'

[group('deploy')]
[doc('Show systemd status for both services on the droplet')]
status:
  ansible oxytone -i deploy/inventory.ini -a 'systemctl status oxytone-basex oxytone-web --no-pager'
