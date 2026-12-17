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

## Find works by station name

Use a local station ID. No research activity or PI is required.

```sh
bin/rails 'matching:preview_station[STATION_ID]'
bin/rails 'matching:save_station[STATION_ID]'
```

Each command runs a fresh [OpenAlex phrase search](https://help.openalex.org/api/searching/)
for the station name across titles, abstracts and available full text. Preview
prints the first 100 hits at most and writes nothing. Save processes the same
page size and reports counts and failures like `matching:save_activity`.
For higher usage, set `openalex.api_key` in Rails encrypted credentials.

The evidence records the search phrase. OpenAlex doesn't identify which
field matched. A mention alone does not establish that the work took place
at the station.

## Existing leads

The match evidence migration drops the old candidate evidence and activity
link without copying them. Source identifiers and review snapshots remain. Rerun Zotero imports
to populate current library evidence.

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
A work qualifies if an author matches an explicit PI’s ORCID. Otherwise,
the query looks for the PI’s full display name. For a two-part name like
Robin Fen, it also accepts an author such as Robin Lee Fen if that author’s
given name and surname match. Each part must contain only letters, with
optional internal hyphens or apostrophes, to use this fallback.

In OpenSearch a PI name contributes one point whether the full name, the two parts, or
both match. Either kind of name match requires at least one of the following.

- The station name in its title or abstract
- A multiword taxonomic or project keyword phrase in its title or abstract
- An institution listed for that PI on this activity in RAMS

Separate keywords with commas, semicolons, pipes, or newlines. Project keywords
use the first 12 distinct phrases of up to six words with at least two words
containing three consecutive letters. Single terms and email addresses are
ignored. Station name, activity title and two distinct team author names can
boost OpenSearch ranking. Project keyword and institution filters add no
OpenSearch score of their own.
Topic ranking uses the activity title, keywords and description, even when
only the title is available. It rewards distinctive terms in the work’s title
or abstract and shared two-word phrases in its title.

For each PI membership, match the ROR ID if available, otherwise the exact
normalized institution name. The index lists institutions for the entire work.
A coauthor may have supplied the affiliation. Review the evidence before
attributing a work to a project, even when the PI’s ORCID matches.

In `matched_queries`, `pi_name_with_context` identifies the PI name and context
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

If your SSO session expires, run `aws sso login --profile "$AWS_PROFILE"`
again. In ECS, the SDK uses the application's task role. The client obtains
the SDK credential provider from the STS client configuration and signs
each search with its current credentials.

### Reading the preview

The activity query requests the first 100 works in relevance order. The
preview prints a JSON object. For example, a completed search with no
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
  source fields include `doi`, `title`, `publication_date`, `work_type`,
  `authors` with names (`full`) and ORCIDs (`orcid`), and `institutions` with
  names (`name`) and ROR IDs (`ror`). Institutions are listed for the whole
  work, so a matching institution may belong to a coauthor.

The preview only reads station and activity data. A provider failure or
incomplete search exits nonzero.

## Save matching works for one activity

Use the same IDs and OpenSearch settings as the preview. This command runs a
fresh search and writes the first page of up to 100 hits.

```sh
bin/rails 'matching:save_activity[STATION_ID,ACTIVITY_ID]'
```

Each hit is saved independently. The OpenSearch origin and index identify the
source instance. Repeating the search refreshes evidence for that activity
and preserves review decisions. Each save updates the candidate score.
OpenSearch relevance determines the order of the page.

The JSON summary counts hits processed, including refreshes. For example, if
one document conflicts with an existing output, the other hit can still save.

```json
{ "hits": 2, "saved": 1, "failures": [{ "id": "W1", "reason": "identity_conflict" }] }
```

A completed search with no hits succeeds with zero saves. A failed or
incomplete search exits nonzero before saving anything. Individual save
failures also cause a nonzero exit after the command reports the summary.

## Rank candidates for a station

Each save recalculates the candidate’s score from all its saved evidence.
The score helps prioritize review. These initial weights are heuristics.
They do not estimate the probability of a correct match.

| Evidence | Points |
| --- | ---: |
| Station name | 40 |
| PI ORCID or PI name, whichever is stronger | 30 or 10 |
| Two team authors | 15 |
| Activity title, topic, taxon or project keyword | 10 |
| PI name paired with an institution | 5 additional |

Count each row once across all activities and sources, then divide by 100.
A station mention and a PI ORCID give 0.70 even if both searches found the
mention. A Zotero library seed retains its existing score of 1.0.
Provider relevance scores only affect search results.

Use `station.candidate_matches.ranked` for highest score first, breaking ties
by candidate ID. To apply the current weights to previously saved candidates
without contacting providers, run the following command.

```sh
bin/rails 'matching:rescore[STATION_ID]'
```

Candidates without recognized evidence receive zero. Rescoring preserves
review decisions and the score and evidence the reviewer saw.
