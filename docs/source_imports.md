# Source imports

Start the app with the [local quickstart](../README.md#quickstart), then run
these optional tasks from the repository root with MySQL running.

## Seed the station and import Zotero items

On a fresh database, `db:prepare` loads the [built-in seed](../db/seeds.rb). Run
`db:seed` directly if the database was already initialized and the Quail Ridge
station is missing. The seed adds Quail Ridge Reserve and its RAMS identifier,
reserve `27`. Both imports use that station record.

```sh
bin/rails db:seed
bin/rails zotero:seed
```

`zotero:seed` fetches the public Quail Ridge library, prints how many items it
processed, and reports the local source archive path. It needs network access
and works without RAMS credentials.

## Configure and run the RAMS import

1. Get a scoped UC Nature RAMS API token with access to the visit-linked
   Quail Ridge projects. To edit the shared encrypted credentials, get the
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

3. Run the draft sync in development. The connection key is `ucnature`
   and the Quail Ridge reserve ID is `27`.

   ```sh
   bin/rails 'rams:sync[ucnature,27]'
   ```

   The task reads from the UC Nature RAMS API and writes records to your
   local FAIR Station database. It reuses the seeded station by its RAMS
   identifier.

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
Within the caller's transaction, the importer writes stations, people,
activities, and memberships in that order. Memberships retain the institution
asserted by RAMS and its ROR ID when available. Owners and applicants are
recorded as project roles even when they are absent from the team list.

**On a rerun**, the importer uses record type and RAMS ID within the same source
installation to find the local record. If a project visits two reserves, importing
the second reserve adds a station link to the same activity. Existing station
metadata stays intact. Reruns refresh mapped fields and reassign project roles
when RAMS reports a change. The imported-record count includes existing records
processed in that run. A conflicting ORCID rolls back the import.

**On success**, the task prints the local archive path under
`tmp/source-imports/run-*`. An `ImportRun` receipt commits with the imported
records and records the source, reserve, sync timestamps, archive paths, and
checksums. Source identifiers link the records to that receipt. A failed import
leaves the last successful sync time intact.
