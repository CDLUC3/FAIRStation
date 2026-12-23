# Connect RAMS to the publication leads API

Send the bearer token over HTTPS and keep it out of browsers, URLs, and logs.
The [RAMS import token](source_imports.md#sync-a-reserve-from-rams) is separate.

## Manage a RAMS client

After migrating, create a client for each RAMS environment. Use UC Nature
**reserve IDs** mapped to local stations. Transfer the token printed once
to the RAMS backend’s secret store.

```sh
env NAME="UC Nature RAMS" RESERVE_IDS=27 bin/rails api:clients:create
```

Use the returned client ID in place of `1`. Choose the command for the
change you need. Assignment replaces **all** grants. Coordinate rotation
with RAMS because it invalidates the old token immediately.

```sh
env CLIENT_ID=1 RESERVE_IDS=27,40 bin/rails api:clients:assign
env CLIENT_ID=1 bin/rails api:clients:rotate
env CLIENT_ID=1 bin/rails api:clients:deactivate
```

Use a shared Rails cache to enforce the client quota across processes.
