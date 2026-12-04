# Source imports

FAIR Station imports research activity one reserve at a time. A visit at the
selected reserve brings the RAMS project into scope. The project's team
memberships supply its people and their roles. See the
[README](../README.md#configure-and-run-the-rams-import) to configure credentials
and run the development sync.

```mermaid
flowchart TD
    client["Rams::Client fetches RAMS API pages"]
    client -->|Parsed API responses| adapter["Imports::Rams::Adapter adds projects with a visit<br/>at this reserve to the import batch"]
    adapter -->|Imports::Batch| importer["Imports::BatchImport matches and writes records"]
    importer --> records["Research activities<br/>linked to stations and people"]
    importer -.-> provenance["Provenance<br/>RAMS IDs and import receipt"]
```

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
processed in that run.

## Troubleshoot the RAMS sync

- **The import stopped.** Check that the token can read every project linked to
  a visit at the selected reserve. Missing or inaccessible projects, network
  errors, and inconsistent pagination stop the pull before database writes.
  Conflicting ORCID assertions roll back the import. A reserve without visits
  can complete successfully with no projects. If the task exits with HTTP 429
  and a `Retry-After` delay, wait that long before rerunning.
- **Find the source archive.** The task prints the path under
  `tmp/source-imports/run-*`. It contains `snapshot.json` and `retrieval.json`.
  The snapshot collects responses fetched across multiple requests. Rails
  writes the archive before starting the database transaction and removes it
  on a caught failure. A crash can leave the files behind. Keep source archives
  out of Git.
- **Check whether a run committed.** An `ImportRun` receipt commits with the
  imported records. It records the source, reserve, sync timestamps, archive
  paths, and checksums. Source identifiers link imported records to the receipt.
  A failed import leaves the last successful time intact. Check that time for
  Quail Ridge from the project root.

  ```sh
  bin/rails runner '
    source = { source_system: "rams", source_instance: "ucnature" }
    puts ImportRun.last_successful_sync(source: source, station_external_id: 27) || "No successful sync"
  '
  ```
