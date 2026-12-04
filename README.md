# FAIR Station

**Connecting fieldwork, data, and research outputs.**

FAIR Station is a community initiative building open infrastructure to connect research at field stations and marine labs with the people, places, data, and outputs that make up the research lifecycle, while advancing shared practices around identifiers, metadata, and research stewardship.

This repository contains the FAIR Station platform.

Learn more at [fairstation.org](https://fairstation.org).

## Application baseline

The application currently serves a public landing page at `/` and a deployment
liveness check at `/up`. A draft development RAMS import exercises the initial
research models. Research review and sign-in are not implemented; the broader
model and identity provider remain undecided.

- **Application** — Ruby, Rails, and Puma.
- **Database** — MySQL in every environment. [Docker Compose](compose.yml)
  defines the local MySQL image.
- **Frontend** — Server-rendered ERB, Hotwire (Turbo and Stimulus), importmap,
  and Propshaft.

## Local setup

### Prerequisites

- [mise](https://mise.en.dev/installing-mise.html) for managing Ruby.
- Docker with Compose. Start Docker before running setup.
- Native gem build tools. On macOS, install Xcode Command Line Tools and
  Homebrew's `mysql-client`. On Debian or Ubuntu, install `build-essential`
  and `default-libmysqlclient-dev`. See the
  [mysql2 macOS build notes](https://github.com/brianmario/mysql2#macos)
  if Bundler has trouble compiling the gem.

### Start the app

1. [Activate mise for your shell](https://mise.en.dev/shell-setup.html) once.
   With zsh, if `mise` is on your PATH, add this line to `~/.zshrc`.

   ```sh
   eval "$(mise activate zsh)"
   ```

   Open a new terminal, go to the repository root, and run `mise install`.
   The activated shell selects the Ruby pinned in `.tool-versions` whenever
   you enter the project. Check the versions before continuing.

   ```sh
   ruby --version
   bundle --version
   ```

   Ruby should match [`.tool-versions`](.tool-versions). If you need to install
   Bundler, use the version under `BUNDLED WITH` in [`Gemfile.lock`](Gemfile.lock).
   When upgrading Ruby, update both `.tool-versions` and `.ruby-version` (used by CI).

2. From the project root, run `bin/setup` on the first checkout and whenever
   you want to start the app.

   ```sh
   bin/setup
   ```

   Setup installs gems as needed, starts the MySQL container if needed,
   prepares the database while preserving existing data, and launches Rails.
   Open <http://localhost:3000>. Ctrl-C stops Rails and leaves MySQL running
   in the background.

Running the app and tests requires no master key, RAMS access, Node, or Redis.

## Bootstrap local data

Run these tasks from the repository root with MySQL running. If gems are
already installed, `bin/rails db:prepare` runs just the database
step from `bin/setup`.

### Seed the station and import Zotero items

On a fresh database, `db:prepare` loads the [built-in seed](db/seeds.rb). Run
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

### Configure and run the RAMS import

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
   if needed. Keep edits containing a personal token local.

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
   identifier. See [Source imports](docs/source_imports.md) for import scope,
   troubleshooting, and source archives.

Run `bin/rails -T` to list available tasks.

## Verify

To run the same baseline used by `.github/workflows/ci.yml`, use:

```sh
bin/ci
```

It runs setup, RuboCop, Bundler Audit, importmap audit, Brakeman, test database
preparation, Minitest, and Zeitwerk's autoloading check. Dependency audits need
network access. GitHub Actions runs it for pull requests and pushes to `main`;
the separate `policy` check enforces the target branch and Conventional Commit
titles.

CI uses `bin/setup --skip-server` to prepare the environment without launching
Rails. Run the same command if you need to prepare the database while Rails
is already running.

For focused checks:

```sh
RAILS_ENV=test bin/rails db:prepare
bin/rails test
bin/rubocop
bin/rails zeitwerk:check
```

With the server running:

```sh
curl --fail http://localhost:3000/
curl --fail http://localhost:3000/up
```

Both should return HTTP 200. In a modern browser, verify the landing page and
check that `/assets/` requests succeed with no JavaScript errors.
`window.Turbo` and `window.Stimulus` should be available in the browser console.
`/up` checks that Rails boots; it does **not** certify database connectivity,
RAMS availability, or readiness of future integrations.

## Configuration and secrets

- **Database settings.** [`config/database.yml`](config/database.yml) defines
  separate FAIR Station databases for development and test. Local overrides
  come from the shell environment. Production reads `database.password` from
  Rails credentials. RAMS access is through its API.
- **Rails credentials.** Keep `secret_key_base` and integration secrets in
  Rails encrypted credentials. Production requires the matching key via
  `RAILS_MASTER_KEY` or a read-only `config/master.key` mount. Keep master keys
  and personal tokens out of commits. See [RAMS setup](#configure-and-run-the-rams-import)
  for credential editing and [`config/honeybadger.yml`](config/honeybadger.yml)
  for error reporting.
- **Release secrets.** Release Please uses `RELEASE_APP_PRIVATE_KEY` from GitHub
  Actions. See [GitHub setup](docs/github_setup.md#release-token).

## Workflow and releases

Feature PRs target `main`, use a Conventional Commit title, and squash. Release
Please watches `main` and opens a version/changelog PR; review it and squash-merge
it to publish the GitHub release and tag. There is no separate integration branch.

- [Git conventions](docs/git_conventions.md): commit, branch, PR, and release rules.
- [GitHub setup](docs/github_setup.md): protections, release token, and release steps.

The repo defines the [production image build](Dockerfile). AWS deployment is
deferred, so publishing a release currently changes no runtime. See the
[deployment plan](docs/architecture_decisions.md#deferred-build-and-deployment).

## Contributor guidance

Read [AGENTS.md](AGENTS.md) for the short working entrypoint and
[Rails guidelines](docs/rails_guidelines.md) for Rails responsibilities, migrations,
testing, authorization boundaries, and external-source provenance.
See [architecture decisions](docs/architecture_decisions.md) for the reasoning
behind the stack, external-source boundaries, and AWS plan.
