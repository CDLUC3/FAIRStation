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
bin/rails 'matching:preview[Quail Ridge,Napa|Berryessa,golf|Quail Ridge Press|Quail Ridge Books|medical investors,Quail Ridge Reserve|Quail Ridge Ecological Reserve|Quail Ridge Natural Reserve|QuRiNet]'
```

Supply the station name followed by optional pipe-separated place words, exclusions,
and aliases. Include full station names and named facilities among the aliases.
The preview searches the first 100 OpenAlex hits for each distinct name or alias
and ranks each OpenAlex work once. The hit totals include overlap between queries.

Following the [discovery notebook](https://github.com/CDLUC3/FAIRStation-Discovery/blob/main/public_discovery/station_discovery.ipynb),
a visible name or facility in the title or abstract earns 3 points once. A place
word adds 1 point once and a namesake exclusion subtracts 3 points once. Each
lead includes the text behind its score. The preview saves no records.

To evaluate new signals, compare the additional known Zotero items recovered
with the additional leads a reserve manager would have to review. Sample the
unlisted leads for human review to estimate precision. Check for failed or
truncated searches before interpreting low recall.

It can make a small anonymous search or use the optional `openalex.api_key` in
Rails encrypted credentials.
