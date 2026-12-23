# FAIR Station

[FAIR Station](https://fairstation.org) helps field stations and marine labs
connect research projects with the people, data, and publications they produce.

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

- [Source imports and matching](docs/source_imports.md)
- [Connect RAMS to the publication leads API](docs/rams_api.md)
- [Rails guidelines](docs/rails_guidelines.md)
- [Git conventions and releases](docs/git_conventions.md)
