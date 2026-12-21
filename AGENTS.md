# FAIR Station

FAIR Station helps reserve managers connect research context and candidate outputs.

## Stack and commands

Ruby 4.0.10; Rails 8.1; MySQL 8.4 owned by FAIR Station; server-rendered ERB;
Hotwire (Turbo/Stimulus), importmap, and Propshaft. No Node build step.
Activate `.ruby-version` before running commands.

- `bin/setup --skip-server` — install dependencies and prepare local databases.
- `bin/dev` — start the development server.
- `bin/rails test` — run the Minitest suite.
- `bin/rubocop` — Ruby lint checks.
- `bin/ci` — the full baseline used by GitHub Actions.

## Secrets

Application secrets live in Rails encrypted credentials. Deployment supplies
only `RAILS_MASTER_KEY` (or a mounted `config/master.key`); do not add separate
environment variables for `SECRET_KEY_BASE` or integration keys. CI/tooling
credentials such as `RELEASE_APP_PRIVATE_KEY` stay in GitHub Actions.

## Documentation

- Keep the README focused on orientation, setup, verification, and links.
- Skip routine feature write-ups. Express behavior in code and tests.
- Preserve non-obvious rationale, constraints, and operational steps where
  people need them. Remove duplication and correct outdated instructions
  when changing a workflow.
- Create architecture decision records only when explicitly requested.

## Read when relevant

- [README](README.md): local quickstart and verification.
- [Source imports](docs/source_imports.md): RAMS access, Zotero imports, and works searches.
- [Git conventions](docs/git_conventions.md): commit, branch, PR, and release rules.
- [GitHub setup](docs/github_setup.md): branch protections and the release token.
- [Rails guidelines](docs/rails_guidelines.md): code placement, migrations, testing, reserve access, and provenance.
