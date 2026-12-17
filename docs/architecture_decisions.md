# Platform architecture decisions

These decisions were originally recorded for
issue [#31](https://github.com/CDLUC3/FAIRStation/issues/31).

## Application and database

Server-rendered Rails keeps the application and frontend in one build and
runtime. Development, test, and CI use MySQL to exercise the same SQL behavior
we expect from the dev RDS deployment. See the
[quickstart](../README.md#quickstart) for local setup.

## External sources

FAIR Station owns its research data model. Adapters translate API responses
into local records so source changes stay within the integration. Source IDs
are scoped to the API installation, so imports for different reserves can
reuse the same records. Reruns preserve curated station metadata. Reserve
selection scopes an import. FAIR Station controls access to the resulting
data. See [source imports](source_imports.md) for the RAMS workflow.

## Output discovery and enrichment

Use research activities to build queries against the DMP works index in
OpenSearch. Independently, search the OpenAlex index for the station name,
including available full text. Store the search phrase and OpenAlex work
identifier without downloading papers. Both searches produce `Matching::Hit`
values for the same save operation.

Each station reviews an output once through a `CandidateMatch`. Current
signals and activity links live in `MatchEvidence`, one record per candidate,
source record and search context. Zotero imports record a station-level
assertion with the library and item key. Deleting an activity clears its
link and preserves the evidence.

The candidate keeps the score and the review decision. Its `reviewed_score`
and `reviewed_evidence` capture what the reviewer saw, even if the signals
or score change later.

`Matching::SaveMatch.new.call(hit)` saves one normalized `Matching::Hit` per
transaction. The hit carries a symbol-keyed `work` hash with an output kind
and optional bibliographic fields. A provider identifier can identify an
output without a DOI. When linking a new identifier by DOI, conflicting
titles require reconciliation. A failed save rolls back that hit.

Refreshing a hit replaces its own signals and preserves other evidence.
In the same transaction, `Matching::ScoreMatch` recalculates the live score
from the strongest match in each signal group across all saved evidence.
[Candidate ranking](../README.md#rank-candidates-for-a-station) is independent
of provider relevance and leaves review snapshots intact. Both preview tasks
remain read-only.

## Release images and deployment

A Release Please version tag starts the [dev infrastructure pipeline](https://github.com/CDLUC3/fairstation-infrastructure).
[CodeBuild](../buildspec.yaml) checks that the tag from `version.txt` points to
the checked-out commit. It builds or reuses one ARM64 image, publishes its
immutable commit and version tags, and passes `source-commit.txt` and
`release-tag.txt` to the preparation stage. Run `script/test-buildspec` to
exercise the build with a temporary Git repository and simulated ECR and Docker.

Infrastructure runs `bin/rails db:prepare` and registers a matching task for
the same digest. Publishing a tag can change the dev database while the old
web service is still running. Use backward-compatible migrations. An operator
selects a prepared image in Parameter Store for UC3 Autodeploy to roll out to
ECS. Only the Rails master key is injected as a runtime secret.
