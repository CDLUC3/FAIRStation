# FAIR Station

**Connecting fieldwork, data, and research outputs.**

FAIR Station is a community initiative building open infrastructure to connect research at field stations and marine labs with the people, places, data, and outputs that make up the research lifecycle, while advancing shared practices around identifiers, metadata, and research stewardship.

Learn more at [fairstation.org](https://fairstation.org).

## Quickstart

1. Install [mise](https://mise.en.dev/installing-mise.html), [activate it for your shell](https://mise.en.dev/shell-setup.html), and start Docker with Compose.
2. Install the native build tools for the MySQL gem. On macOS, install Xcode Command Line Tools and Homebrew’s `mysql-client`. On Debian or Ubuntu, install `build-essential` and `default-libmysqlclient-dev`. For macOS build errors, see the [mysql2 build notes](https://github.com/brianmario/mysql2#macos).
3. From the repository root, install the pinned Ruby and start the app.

   ```sh
   mise install
   bin/setup
   ```

4. Open <http://localhost:3000>. You should see the FAIR Station landing page.

`bin/setup` installs gems, starts MySQL if needed, prepares the database, and launches Rails. Press Ctrl-C to stop Rails. MySQL keeps running in Docker. You can run `bin/setup` again to restart the app.

Local development and tests work without integration credentials. Run `bin/rails test` for the test suite or `bin/ci` for the full checks.

## Developer documentation

- [Source imports](docs/source_imports.md) covers optional local data, Zotero, and RAMS access and sync.
- [Rails guidelines](docs/rails_guidelines.md) and [architecture decisions](docs/architecture_decisions.md) describe the application and its design.
- [Git conventions](docs/git_conventions.md) and [GitHub setup](docs/github_setup.md) cover pull requests and releases.

## Preview output matches

```sh
bin/rails 'matching:preview[Quail Ridge,Napa|Berryessa|Quail Ridge Reserve|Quail Ridge Ecological Reserve|Quail Ridge Natural Reserve|QuRiNet,golf|Quail Ridge Press|Quail Ridge Books|medical investors]'
```

Supply the station name and optional pipe-separated context and exclusion terms.
The preview ranks the first 100 OpenAlex title or abstract search hits using text
it can show as evidence. It reports how many hits it examined and saves no records.
It can make a small anonymous search or use the optional `openalex.api_key` in
Rails encrypted credentials.

## Save output leads for station review

For the Quail Ridge pilot, import the RAMS station and run `bin/rails zotero:seed`
in development before saving leads. Use the station's local `Station` ID in
place of `STATION_ID`:

```sh
bin/rails 'matching:save[STATION_ID,Napa|Berryessa|Quail Ridge Reserve|Quail Ridge Ecological Reserve|Quail Ridge Natural Reserve|QuRiNet,golf|Quail Ridge Press|Quail Ridge Books|medical investors,Quail Ridge]'
```

Supply at least one context term. The optional final argument lets you search
with a name used in publications, such as `Quail Ridge`. It defaults to the
station record's name. The command saves pending leads from the first 100 hits
with both a name match and supporting context and no exclusion. It reports
created, refreshed, and skipped counts across the hits examined. Skips include
weak or excluded hits, duplicate leads, and already reviewed or imported station
matches. Existing matches at other stations can share the same output.

Seed first so the match run can reuse the curated outputs by DOI. If OpenAlex
owns the DOI before Zotero imports it, the Zotero importer can create a separate
output without a DOI. Reconciling existing identities across the providers needs
its own follow-up.

Run `bin/rails 'matching:save_datacite[station_id,context|context,exclusion|exclusion,optional search name]'`
to search the public DataCite DOI index. Like the OpenAlex save task, this examines
the first 100 hits and reports the total available. Only strong title or description
evidence creates leads. A later search never deletes leads absent from its page.

### Manager review pilot

Open `/stations/LOCAL_STATION_ID/candidate_reviews` over HTTPS. Provision each
manager in Rails encrypted credentials with a unique random password (at least
32 random bytes). Give the password to that manager separately. Example shape:

```yaml
pilot_reviewers:
  manager_login:
    password_sha256: "hex SHA-256 digest of the random password"
    station_ids: [42]
```

IDs are local FAIR Station primary keys. HTTP Basic prompts for the manager's
login and password. Restart after provisioning or revoking a grant. The pilot
requires TLS and an operator who verifies reserve assignments. Institutional
SSO and its account lifecycle remain deployment decisions.

### Confirmed Zotero exports

A manager confirmation creates a durable export in the review transaction.
Delivery then uses the station identity in `config/zotero_libraries.yml`.
Provision a group-specific Zotero API key with read and write access in Rails
encrypted credentials. For the Quail Ridge configuration the shape is:

```yaml
zotero_exports:
  quail_ridge:
    group_id: "323576"
    api_key: "group-scoped key"
```

Restart after changing credentials. Check outstanding deliveries with
`bin/rails runner 'pp ZoteroExport.where.not(status: "delivered").pluck(:id, :status, :last_error)'`.
Retry an export with `bin/rails 'zotero:deliver[export_id]'`. Each attempt reads
the group's top-level items before any write and conditions creation on the
observed library version. Keep the FAIR Station export identifier in the item's
Extra field so a lost acknowledgement can be reconciled. Resolve competing DOI
claims or changed destinations before retrying. Existing seed confirmations
do not enqueue exports.
