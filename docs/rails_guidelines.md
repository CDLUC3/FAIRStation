# Rails conventions

## Application directories

- `app/models` — Active Record models and their invariants.
- `app/clients/<provider>` — API clients and provider-specific response handling.
- `app/features/<feature>` — operations and the plain Ruby objects they use.

## Responsibilities

- Prefer RESTful controllers for HTTP, permitted parameters, authorization, and responses.
- Keep queries and business calculations out of ERB. Use helpers for formatting and explicit locals for partials.
- Use Turbo for navigation and forms, and Stimulus for small browser behaviors.
- Render invalid forms with HTTP 422 and redirect after successful writes.
- Limit callbacks to record integrity. Invoke external side effects explicitly.

## Database changes

- Generate migrations with `bin/rails generate migration` and commit the generated `db/schema.rb`.
- Protect invariants with database constraints and model validations.
- Wrap multi-record writes in transactions with bang writes or explicit failure handling.
- Leave deployed migrations intact. Review new migrations for locking, existing data, and recovery before rollout.
- Paginate growing lists and avoid N+1 queries.

## Tests and verification

- Mirror application paths in Minitest. Use integration tests for HTTP and authorization.
- Test observable outcomes and meaningful failures. Prefer a failing regression test before fixing a bug.
- Stub external HTTP at the provider boundary.
- Check changed pages in a browser for Hotwire behavior, keyboard access, and narrow layouts.

## Authorization and external input

- Keep operational data off public pages, including the landing page and `/up`.
- Scope reads and writes to the caller’s permitted reserves. Verify cross-reserve denial even when a caller has RAMS access.
- Keep Rails’ CSRF protection and HTML escaping. Parameterize SQL, validate redirects, and filter sensitive logs.

## External-source provenance

- FAIR Station owns its data model. Translate API responses in adapters so provider changes stay local.
- Read RAMS data through its API. Scope source IDs to the installation and record type so a project visiting two reserves keeps one identity. Enforce reserve access separately.
- Retain the source system, source identifier, retrieval time, and evidence for imports and matches.
- Keep source assertions, inferred candidates, and human review decisions distinct.
- Preserve identifier types, missing values, and source statuses. Handle identity conflicts explicitly.
- Make imports safe to repeat and preserve human review decisions across refreshes.
- Report provider failures separately from successful empty results.
