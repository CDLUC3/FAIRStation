# Connect RAMS to the publication leads API

Use the [RAMS contract](https://github.com/UCNRS-RAMS/ucnrs-rams/blob/3195dab19f5190694f3a8751e37507bdb000175a/docs/specs/fair-station-publication-leads.md#5-fair-station-api-contract-the-json)
and [tested responses](../test/fixtures/files/rams) for the list, detail and
decision endpoints (§§5.1–5.4). Email notification endpoints and Zotero
writes are outside the pilot.

All four tabs use `page` (starting at 1) and `per_page` (default and maximum
30). This supersedes the pending cap in the linked contract. For example,
`GET /api/v1/reserves/27/leads?status=pending&page=2` returns matches 31–60
in descending score order, with ties broken by ascending match ID.
`meta.counts.pending` counts all eligible matches after filtering. Use
`meta.total_pages` for navigation. Refresh the current page after a decision
because later matches can move up.

Use `status: "deferred"` with `decided_by` and an optional `note` to set a
lead aside or replace its note. Deferred leads remain available below the
score threshold. Returning one to `pending` reapplies the current ranking.

The RAMS backend must validate the selected project and supply the signed-in
reviewer’s identity. FAIR Station trusts that identity.
Send the bearer token over HTTPS and keep it out of browsers, URLs, and logs.
The [RAMS import token](source_imports.md#sync-a-reserve-from-rams) is separate.

Before displaying search highlights, sanitize them to allow only `em` tags
without attributes. Check project attribution separately. An affiliation on
a work can belong to a coauthor.

## Manage a RAMS client

Create a client for a [configured RAMS connection](../config/sources.yml).
The token covers every reserve mapped to that installation, including reserves
imported later. RAMS must check the signed-in user's access to the requested
reserve and action before each API call. FAIR Station resolves one reserve per
request using the token's installation and the RAMS reserve ID.

```sh
env NAME="UC Nature RAMS" CONNECTION=ucnature bin/rails api:clients:create
```

Transfer the token printed once to the RAMS backend's secret store. Use the
returned client ID in place of `1`. Coordinate rotation with RAMS because it
invalidates the old token immediately. To change installations, create a new
client and deactivate the old one.

```sh
env CLIENT_ID=1 bin/rails api:clients:rotate
env CLIENT_ID=1 bin/rails api:clients:deactivate
```

Use a shared Rails cache to enforce the client quota across processes.
