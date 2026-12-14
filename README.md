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
