# QAZ TRAIL satellite builder

Uses public ESA WorldCover Sentinel-2 2021 composites, CC BY 4.0, with attribution and modified RGB stretch. Data source is not real-time. Native resolution 10 m, output Z8–13 JPEG80. Ubuntu system Python and GDAL required.

On the cloud server:

    cd /root/qaz-trail-source
    git pull --ff-only
    /usr/bin/python3 tools/build_satellite.py --list --bbox 76 43 78 45
    /usr/bin/python3 tools/build_satellite.py --bbox 76 43 78 45 --limit 1

Default bounding rectangle (46,40,88,56) includes neighboring countries; this is NOT an exact national boundary. Use a smaller rectangle for a measured batch. One process, 128 MiB GDAL cache, minimum 10 GiB free space plus 3 GiB working allowance before each download. Existing verified files preserved. Per-package temporary files deleted on normal completion or handled failure. Abrupt termination may leave staging files; inspect manually. Files and catalog are public static data, no personal data. A crash between file and metadata publication causes a safe stop, not replacement.

    curl -fsS https://maps.qaztrail.kz/satellite/catalog.json

Catalog is unsigned; iOS downloader integration remains pending. Existing manual import works independently. No automatic country-wide start, no vector tile changes. Check image quality on an iPhone before a large batch.

Source: https://esa-worldcover.org/en/data-access
License: https://creativecommons.org/licenses/by/4.0/
