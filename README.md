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

## Existing OpenAlex leads

FAIR Station no longer searches OpenAlex by station name. Previously saved
leads retain their source identifiers, evidence, and review decisions.

Check for existing outputs before importing a Zotero library. If a saved lead
owns the DOI before Zotero imports it, the Zotero importer can create a separate
output without a DOI. Reconciling existing identities across the providers needs
its own follow-up.

## Build a works query for one activity

```sh
bin/rails 'matching:works_query[STATION_ID,ACTIVITY_ID]'
```

Use local database IDs for a station and one of its research activities. The
task prints an offline OpenSearch request body for the [DMP matcher works
index](https://github.com/CDLUC3/dmptool-works-matching/blob/9599b7a019a6ae86aae34e90dc67b1fddeffea33/python/dmpworks/opensearch/mappings/works-mapping.json).
A work qualifies if an author matches an explicit PI’s ORCID. Otherwise, an
author must match an explicit PI’s full display name and the work must have
at least one of the following.

- The station name in its title or abstract
- A multiword taxonomic or project keyword phrase in its title or abstract
- An institution listed for that PI on this activity in RAMS

Separate keywords with commas, semicolons, pipes, or newlines. Project keywords
use the first 12 distinct phrases of up to six words with at least two words
containing three consecutive letters. Single terms and email addresses are
ignored. Station name and activity title matches boost ranking. Project keyword
and institution filters add no score of their own.

For each PI membership, match the ROR ID if available, otherwise the exact
normalized institution name. The index lists institutions for the entire work.
A coauthor may have supplied the affiliation. Review the evidence before
attributing a work to a project, even when the PI’s ORCID matches.

In `matched_queries`, `pi_name_with_context` identifies the full name and context
condition. Look for `project_keyword_<index>` or `pi_name_with_institution_<person_id>`
to identify the new evidence. A hit can also match `pi_orcid_<person_id>`.

When the activity has a start date, publication dates must be on or after it.
Insufficient evidence produces an explanation on stderr and a nonzero exit.

## Preview matching works for one activity

From a host with network access to the private OpenSearch domain, set the
domain origin and signing region. The development domain uses the default index
`works-index`. Set `DMP_WORKS_INDEX` to override it for another deployment.
The AWS SDK uses its default credential chain. For an SSO profile, sign in before running the task.

```sh
export AWS_PROFILE=my-profile
aws sso login --profile "$AWS_PROFILE"
export AWS_REGION=us-west-2
export DMP_WORKS_ENDPOINT=https://your-domain.us-west-2.es.amazonaws.com
export DMP_WORKS_INDEX=works-index
bin/rails 'matching:preview_activity[STATION_ID,ACTIVITY_ID]'
```

### Search the dev index from a laptop

Install the AWS CLI and its [Session Manager plugin](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-install-plugin.html).
Use your UC3 dev SSO profile with access to the DMP Tool OpenSearch proxy and
the dev index. Run from the project root with the project's Ruby active.

```sh
export AWS_PROFILE=uc3-dev-ops
aws sso login --profile "$AWS_PROFILE"
bin/rails 'matching:works_query[STATION_ID,ACTIVITY_ID]' | script/search-dev-works
```

Use station and activity IDs from your local database. Only the generated query
is submitted to OpenSearch. To test connectivity without sending activity data,
run a search that returns no documents.

```sh
echo '{"query":{"match_none":{}}}' | script/search-dev-works
```

The script checks the dev domain tag, opens a temporary Session Manager
connection through the DMP Tool dev proxy, searches `works-index`, and closes
the connection. It keeps the domain hostname for TLS and SigV4. The script
also accepts a saved query via `script/search-dev-works < query.json`.

If your SSO session expires, run `aws sso login --profile "$AWS_PROFILE"`
again. In ECS, the SDK uses the application's task role. The client obtains
the SDK credential provider from the STS client configuration and signs
each search with its current credentials.

### Reading the preview

Both commands print a JSON object. For example, a completed search with no
matches might print the following.

```json
{ "total": 0, "total_relation": "eq", "took_ms": 12, "hits": [] }
```

- `total` counts matching works across pages. `total_relation` is `eq` for an
  exact count or `gte` for a lower bound. Both are `null` when a custom query
  disables total tracking and OpenSearch omits the count.
- `took_ms` measures search time reported by OpenSearch. It excludes local
  setup and network time.
- `hits` contains the requested page in OpenSearch order. An empty page can
  still have a positive total, for example when testing a query with `"size": 0`.
  Each hit includes the document `id`, relevance `score` (nullable), named
  matches in `matched_queries`, and text fragments in `highlight`. Available
  source fields include `doi`, `title`, `publication_date`, `work_type`, and
  `authors` with names (`full`) and ORCIDs (`orcid`).

The preview only reads station and activity data. A provider failure or
incomplete search exits nonzero.
