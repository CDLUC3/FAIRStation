# Source imports

These optional tasks run in development. Follow the [local quickstart](../README.md#quickstart)
first, then run the commands from the repository root.

## Sync a reserve from RAMS

Choose a RAMS connection from [the source configuration](../config/sources.yml)
and a numeric reserve ID from that installation. The token for the connection
needs access to the reserve and its visit-linked projects. The sync creates or
reuses the local station, so a station seed is optional.

1. For the configured UC Nature connection, get the
   matching Rails master key from the team's shared password vault and save it
   to `config/master.key`. If Rails reports a decryption error, check that the
   key matches `config/credentials.yml.enc` for this checkout. An exported
   `RAILS_MASTER_KEY` takes precedence over the file.

2. If the credentials already contain a suitable token, go to step 3. Otherwise,
   open them with a terminal editor, or use VS Code if its `code` command is
   on your PATH. Save and close the file to let Rails re-encrypt it.

   ```sh
   VISUAL=vi bin/rails credentials:edit
   # Or use VS Code
   VISUAL="code --wait" bin/rails credentials:edit
   ```

   Add `api_token` under the existing `rams` section, or create the section
   if needed. Git ignores `config/master.key`. Saving the edit changes the tracked
   encrypted file, `config/credentials.yml.enc`. If you use a personal token,
   leave that change out of commits.

   ```yaml
   rams:
     api_token: <your scoped token>
   ```

3. Substitute your connection key and reserve ID in the command below.

   ```sh
   bin/rails 'rams:sync[CONNECTION,RESERVE_ID]'
   ```

Check the summary for skipped project IDs and stderr for ORCID warnings. If RAMS
returns 404 for a project, check access and rerun the sync. Reruns preserve
curated station metadata. Avoid overlapping syncs because they share a quota.
The task prints the local archive path for checking source records.

## Import a public Zotero library

Only configure lists curated by the station. Importing one confirms its works for
that station and preserves previous human decisions.

Choose a library key from [the Zotero configuration](../config/zotero_libraries.yml)
and substitute it for `LIBRARY`. Its station must already exist with the source
identifier listed in that entry.

Review existing duplicates individually. Reimporting a library will not
merge records that already have separate identities.

```sh
bin/rails 'zotero:seed[LIBRARY]'
```

The task prints the number of items processed and the local archive path.

### Bundled example

The [database seed](../db/seeds.rb) creates Quail Ridge Reserve (UC Nature RAMS
ID `27`). A fresh database loads it during setup. On an existing database, run
`bin/rails db:seed` if the station is missing. Quail Ridge is currently the
only configured Zotero library and the default for `bin/rails zotero:seed`.
To try the RAMS sync for the same station, run `bin/rails 'rams:sync[ucnature,27]'`.

## Discover works for a station

Use the **local station ID**, not the RAMS reserve ID. This command saves
results. For activity searches, use a host with access to the private DMP
Works domain and set its HTTPS origin and signing region. Override
`DMP_WORKS_INDEX` if the index differs from `works-index`. For AWS SSO, run

```sh
export AWS_PROFILE=my-profile
aws sso login --profile "$AWS_PROFILE"
export AWS_REGION=us-west-2
export DMP_WORKS_ENDPOINT=https://your-domain.us-west-2.es.amazonaws.com
bin/rails 'matching:discover[STATION_ID]'
```

Discovery searches OpenAlex for the station name and distinct short name even
if activity searches fail. Without a key, OpenAlex [limits numbered pages](https://help.openalex.org/api/paging/)
to 10,000 results per name. For larger searches, configure `openalex.api_key`
in encrypted Rails credentials to enable cursor pagination.
If any page fails, retry the station search by rerunning discovery. No partial
station results are saved, and successful activity saves remain in place.

A nonzero exit can leave successful saves in place. Check `failures` before
retrying. To inspect unresolved title and identity conflicts for this station, run

```sh
bin/rails 'matching:conflicts[STATION_ID]'
```

Each line pairs the provider's work and search evidence with the existing
output. Keep this research data private. Compare the IDs, titles and DOIs
before correcting the source and rerunning discovery. A successful retry with
the corrected metadata clears that conflict from the list.

For coverage checks, use staging because the development index has fewer works.

After a scoring change, discovery refreshes only the hits it saves again.
Check for older scores before comparing runs. A score sets review priority
and does not measure the probability of a match.
