# Admin console 3.0
Run bash deploy/update-admin.sh from updated checkout. Existing Basic Auth retained. No map or TLS changes. Overview metrics, history, packages, service state, dataset presence, route listener check. Builder start/stop and journal use a root-owned systemd socket broker with peer UID checks, fixed commands and no shell arguments. API sandbox remains enabled. If the existing transient builder is still loaded, start/stop acts on that unit; after it unloads the installed persistent unit provides continuation. No arbitrary shell, uploads or deletes. Existing running satellite job preserved. Target 671 is the operator's original rectangle, not actual national boundary.
## 4.0
Inventory of actual IPA files, address and Valhalla archives; downloadable file links; published grounds list; real fixed-point route smoke test and address query. No file publication/deletion yet. Existing credentials and sandbox unchanged. Test routing requires a live local engine.

## 4.1 live monitoring
Authenticated /ops/v2/metrics reads procfs and disk only. Visible browser polls once per second after response, service/catalog overview every five seconds after response. No overlapping requests per loop, automatic reconnect and backoff, pause while hidden, resume on focus. Metrics update existing DOM nodes. Live and slower service timestamps separate; existing chart retains last 30 samples in browser memory. No new dependencies or privilege changes.

## 5.0 release uploads
IPA-only resumable upload, 4 MiB chunks, maximum 2 GiB, 8 active sessions, 10 GiB disk reserve. Operator supplies expected SHA-256; validates archive metadata without extraction, publishes with an atomic hard link and no overwrite. Explicit confirmation, staged discard only. Writes restricted to release and dedicated staging directories. Existing file names never replaced. Checksums do not verify Apple signature or provenance. Admin audit events go to API journal. Published package/map management remains separate.

## 5.1 satellite operations
Interactive Leaflet coverage map, published package selection, bounded SHA-256/SQLite/tile-count verification, next-run bbox and limit configuration. Current generator is not stopped by saving a plan or updating the console. Persistent builder reads validated plan on next launch. Target region is a rectangle, not national border. No deletion or replacement of published maps. Map background uses online OSM tiles.

## 5.1.1 transient migration
Permanent generator now has a distinct name qaz-satellite-worker.service. Legacy transient jobs are preserved and shown only while their fragment exists. Both journals remain visible. Never remove /run/systemd/transient files. Update removes only the recognized old persistent unit and reloads systemd, without restarting a running generator. Routing guard refuses concurrent start instead of stopping the other service automatically.

## Shared routing profile
Run deploy/enable-shared-routing.sh on an installed, running Valhalla host with builder stopped. Updates Docker limits without restarting it; keeps routing graph/config and published packages. Background worker MemoryHigh 700M, MemoryMax 850M, swap 256M, CPU 40%, routing 450M RAM/600M total, CPU 50%. A host timer stops the worker after sustained available memory below 250 MiB; manual restart only, no automatic restart loop. Builder is not started by deployment. Failed deployment restores prior service definitions and restarts routing. Shared mode remains experimental until route tests under actual generator load pass.
