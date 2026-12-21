# Source imports

These optional tasks run in development. Follow the [local quickstart](../README.md#quickstart)
first, then run the commands from the repository root.

## Debug a works query locally

Install the AWS CLI and [Session Manager plugin](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-install-plugin.html).
Sign in to the environment you need. To compare the same query on both,
sign in to both profiles and change only the target.

```sh
aws sso login --profile uc3-dev-ops
aws sso login --profile cdl-uc3-prd-ops

echo '{"query":{"match_none":{}}}' > tmp/query.json
script/search-works dev < tmp/query.json
script/search-works staging < tmp/query.json
```

The example checks connectivity without returning documents. To debug a
real query, replace the sample with an activity query using local station
and activity IDs. You can edit the file before sending it to either index.

```sh
bin/rails runner 'puts JSON.pretty_generate(Matching::ActivityWorksQueryBuilder.new(station: Station.find(1), activity_id: 42).build)' > tmp/query.json
script/search-works staging < tmp/query.json
```

Use `--profile NAME` after the target if your SSO profile has a different
name. Staging shares an AWS account with production. The script checks
the private `dmpworks` domain's environment tag (`dev` or `stg`) before
forwarding through the DMP Tool dev proxy or staging Apollo task.
It searches `works-index` once and prints JSON without saving candidates.

If AWS denies `ssm:TerminateSession`, the script stops the local forward
and prints the session ID to stderr. The remote session can remain active
until an authorized operator closes it or it times out.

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

## Import a public Zotero library

Choose a library key from [the Zotero configuration](../config/zotero_libraries.yml)
and substitute it for `LIBRARY`. Its station must already exist with the source
identifier listed in that entry.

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

## How the RAMS sync works

FAIR Station imports research activity one reserve at a time. A visit at the
selected reserve brings the RAMS project into scope. The project's team
memberships supply its people and their roles.

```mermaid
flowchart TD
    client["Rams::Client fetches RAMS API pages"]
    client -->|Parsed API responses| adapter["Imports::Rams::Adapter adds projects with a visit<br/>at this reserve to the import batch"]
    adapter -->|Imports::Batch| importer["Imports::BatchImport matches and writes records"]
    importer --> records["Research activities<br/>linked to stations and people"]
    importer -.-> provenance["Provenance<br/>RAMS IDs and import receipt"]
```

Each sync starts RAMS requests at least 250 milliseconds apart (up to 240 per
minute). Overlapping syncs share the RAMS quota and pace their requests
independently. On HTTP 429, the client retries the same request up to twice when
RAMS sends a usable `Retry-After`. It waits for the longer delay if RAMS also sends
a usable `RateLimit-Reset`. Each wait is limited to two minutes. Persistent
throttling, a missing or unusable `Retry-After`, and a delay over two minutes stop
the pull before it writes any records. Network errors and invalid or inconsistent
pagination also stop the pull. Each new run fetches from the beginning.

The adapter is configured for one reserve. It uses that reserve ID to filter
visits in the API responses, then returns an in-memory `Imports::Batch`.
The task counts distinct projects referenced by those visits. If a project detail
request returns HTTP 404, the sync skips that project and its role and membership
assertions. It imports the accessible projects and prints the skipped RAMS IDs.
The archive retains the visits, and the receipt's retrieval metadata lists the
skipped IDs under `project_detail_http_404_ids`. Existing records and links for
skipped projects retain their prior provenance. Each rerun requests their details
again. If every referenced project returns 404, the sync stops before writing.
A reserve with no visits can still complete an empty sync.

Within the caller's transaction, the importer writes stations, people,
activities, and memberships in that order. Memberships retain the institution
asserted by RAMS and its ROR ID when available. Owners and applicants are
recorded as project roles even when they are absent from the team list.

**On a rerun**, the importer uses record type and RAMS ID within the same source
installation to find the local record. If a project visits two reserves, importing
the second reserve adds a station link to the same activity. Existing station
metadata stays intact. Reruns refresh mapped fields and reassign project roles
when RAMS reports a change. The imported-record count includes existing records
processed in that run.

If another person already holds an ORCID, the importer warns on stderr and
skips only that field. Both accounts keep their project links. When two new
accounts claim the same ORCID, the first one imported keeps it. The source
snapshot preserves the original claims. A different, unclaimed ORCID for a
person who already has one still rolls back the import.

**On success**, the task prints the local archive path under
`tmp/source-imports/run-*`. An `ImportRun` receipt commits with the imported
records and records the source, reserve, sync timestamps, archive paths, and
checksums. Source identifiers link the records to that receipt. A failed import
leaves the last successful sync time intact.
