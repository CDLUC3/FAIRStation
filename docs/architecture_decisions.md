# Platform architecture decisions

These decisions were originally recorded for
issue [#31](https://github.com/CDLUC3/FAIRStation/issues/31).

## Application and database

Server-rendered Rails keeps the application and frontend in one build and
runtime. Development, test, and CI use MySQL to exercise the same SQL behavior
we expect from the planned RDS deployment. See the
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
OpenSearch. Keep OpenAlex identifiers on existing outputs so a future
enrichment step can look up full text for known works. FAIR Station does
not currently retrieve full text.

## Deferred: build and deployment

AWS hosting is deferred until the research workflow is ready to deploy. The
repo defines the [production image build](../Dockerfile).

- Follow the [UC3 RAMS infrastructure](https://github.com/CDLUC3/ngrams-infrastructure)
  pattern of CodePipeline → CodeBuild → ECR → ECS Fargate. Provision separate
  FAIR Station services, database, credentials, and certificate.
- Use an AWS CodeConnections source triggered by a `v*` release tag. Build one
  immutable image per release and prepare the database before starting the web
  service.
- Supply the Rails master key as the service's only runtime secret. Keep
  application secrets in Rails encrypted credentials.
