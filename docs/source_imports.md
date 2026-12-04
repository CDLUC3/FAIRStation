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
