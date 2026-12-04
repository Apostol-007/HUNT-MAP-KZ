# QAZ TRAIL changelog

## 5.25.0 (133)
- Satellite MBTiles import and separate local raster mode; hybrid uses declared satellite files.
- SRTM HGT import, point elevation and NoData handling.
- Route intent recovery; offline request counters and legacy raster HTTP guard.
- GPS power modes, timestamp ordering and vertical accuracy.
- Readiness checks, source contracts and implementation report. Release acceptance pending.

## 5.25.1 (134)
- Local DEM route profile with bounded samples and explicit gaps.
- Installed map SHA-256 verification and current position bbox check.
- Update offline weather regression test.

## 5.25.2 (135)
- Align address builder and CI manifest with installed iOS schema; add spatial index and offline fixtures.
- Preserve existing address packages and prevent interrupted installation.

## 5.25.4 (137)
- Shared address importer and refreshed installed summary.
- Validate observation GPS metadata and wait for save in UI test.
- Capture screen without requesting an application snapshot.

## 5.25.6 (139)
- Prevent inconsistent satellite style selection and repeated style requests.
- Update Valhalla integration contract and test all four travel profiles.

## 5.25.7 (140)
- Allow validated resumed address database downloads.
- Recorded-track DEM profiles and sampled grade calculation without bridging gaps.

## 5.25.8 (141)
- Separate backup source and restore validation; verify encoded archive before sharing.
- Explicit share sheet and actionable backup error reporting.

## 5.25.9 (142)
- Move address V2 download to maps.qaztrail.kz; require HTTPS and matching catalog host, bind resumable download identity to URL and digest.
- Preserve existing installed databases and all other package endpoints.

## 5.26.0 (143)
- Add explicit satellite catalog and resumable installation from maps.qaztrail.kz, with final SHA-256, raster validation and offline network guard. Existing vector endpoints unchanged.
