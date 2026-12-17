# Deployment

Oxytone runs on Cloudflare: a Worker serves the SvelteKit app and its static assets (`cloudflare.config.ts`, `@sveltejs/adapter-cloudflare`), and an R2 bucket, `oxytone-data`, holds what the app reads: the corpus index, each page of the treebank, its translations and each dictionary entry, as fragments of HTML. BaseX is not deployed. It runs locally, where it builds that data.

The two ship separately:

| What         | Built by      | Shipped by    | When                                                      |
| ------------ | ------------- | ------------- | --------------------------------------------------------- |
| App (Worker) | `pnpm build`  | `just deploy` | a change under `src/`, or to the config                   |
| Data (R2)    | `just export` | `just upload` | a change to the databases, `webapp/`, `repo/` or the XSLT |

The Worker reads the bucket through `src/routes/data/[...path]/+server.ts`, at the keys `seed/export.xq` writes. Anything the bucket leaves out is answered there: a lemma with no definition, and a page with no translation.

## First-time setup

1. Sign in: `pnpm exec cf auth login`.
2. Create the bucket: `pnpm exec cf r2 buckets create --name oxytone-data`.
3. Give rclone access to it. In the dashboard, under R2 → Manage API tokens, create a token with Object Read & Write on `oxytone-data`, then:

    ```sh
    rclone config create r2 s3 provider=Cloudflare \
      access_key_id=<ACCESS_KEY_ID> secret_access_key=<SECRET_ACCESS_KEY> \
      endpoint=https://<ACCOUNT_ID>.r2.cloudflarestorage.com no_check_bucket=true
    ```

4. For error reporting, add to `.env` (gitignored; read at build time):

    ```sh
    PUBLIC_SENTRY_DSN=   # baked into the build; unset, Sentry is off
    SENTRY_ORG=          # these three upload source maps, so stack traces are readable
    SENTRY_PROJECT=
    SENTRY_AUTH_TOKEN=
    ```

5. Upload the data, then deploy (below). The Worker answers on its `workers.dev` address. To serve `oxytone.xyz` from it, add `domains: ['oxytone.xyz']` to `worker` in `cloudflare.config.ts` and deploy again; the domain's DNS has to be on Cloudflare.

## Data

```sh
just export    # BaseX stopped: prerender what is missing, then write data/r2
just upload    # sync data/r2 to the bucket
```

`export` runs `just prerender` first, which renders whatever the `normalized` cache is missing (about 20 minutes from empty) and refuses to start while BaseX serves :8080. After a change to the XQuery or the stylesheets, clear the cache first with `just normalized`. The export itself takes about 3 minutes and writes 76,000 files, 3.4 GB.

`upload` sends only the files whose checksum changed, and deletes from the bucket what `data/r2` no longer has. The Worker sends the fragments with an hour's `max-age`, so readers see a change within the hour; the service worker refreshes its copy of a text in the background on the next visit.

## App

```sh
just deploy
```

Builds the Worker and deploys it with the static assets, from `main` only. `just logs` tails the live logs.

Then smoke-test in a browser:

- [ ] A treebank reading page renders (`/data/read/`).
- [ ] A word definition opens (`/data/define/`).
- [ ] A translation renders, and another edition of it (`/data/translate/`).
- [ ] A flashcard deck exports.

## Rollback

Each deploy is a Worker version, and the dashboard can roll back to an earlier one (Workers → oxytone → Deployments). Or redeploy a known-good commit:

```sh
git checkout <last-good-sha>
pnpm exec cf deploy
```

The bucket has no versions: to go back, check out the old XQuery, `just normalized`, `just export` and `just upload`.

## Notes

- On the Workers Free plan a request gets 10 ms of CPU. A page of a long text is several MB of HTML that the Worker reads from R2 and renders into the page, which may run past that; if they fail with error 1102, the Paid plan raises the limit to 30 seconds.
- Corpus search is development-only: it queries the 3.6 GB `syntax` database live, and production has no BaseX.
