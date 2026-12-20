#!/usr/bin/env python3
"""Offline road packs (schema hunt-map-kz-routing-v1) from an OpenStreetMap extract.

    pip install osmium
    python tools/build_routing_packs.py kazakhstan.osm.pbf OUTPUT_DIR

The earlier packs held no motorway, trunk or *_link roads, so towns were not connected.
Every way is cut at the 0.5 degree grid; the border vertex is kept in both cells, so
neighbouring packs join exactly. bridge/layer are left out on purpose: the routers treat
them as separate levels and would disconnect a bridge from its own approaches (in OSM
roads that cross without a junction do not share a vertex anyway).
"""
import collections, datetime, hashlib, json, math, pathlib, shutil, sys
import osmium

GRID = 0.5
MAX_BYTES = 4_500_000
ROADS = set("motorway motorway_link trunk trunk_link primary primary_link secondary secondary_link tertiary tertiary_link "
            "unclassified residential living_street service track road footway path pedestrian steps cycleway bridleway".split())
ALWAYS = ("name", "surface", "access", "oneway")
OPTIONAL = ("junction", "foot", "vehicle", "motor_vehicle", "motorcar", "smoothness", "ford", "construction", "tracktype")


def cell(lon, lat):
    return math.floor(lon / GRID), math.floor(lat / GRID)


def split(points):
    """Runs of (cell, points); a segment belongs to the cell of its middle."""
    runs = []
    for a, b in zip(points, points[1:]):
        key = cell((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
        if runs and runs[-1][0] == key:
            runs[-1][1].append(b)
        else:
            runs.append((key, [a, b]))
    return runs


def feature(way_id, tags, points):
    props = {"osm_way_id": way_id, "highway": tags["highway"], **{k: tags.get(k, "") for k in ALWAYS},
             **{k: tags[k] for k in OPTIONAL if k in tags}}
    return json.dumps({"type": "Feature", "properties": props, "geometry": {"type": "LineString", "coordinates": points}},
                      ensure_ascii=False, separators=(",", ":"))


def read(pbf):
    cells = collections.defaultdict(list)
    source = osmium.FileProcessor(str(pbf), osmium.osm.NODE | osmium.osm.WAY).with_locations().with_filter(osmium.filter.KeyFilter("highway"))
    for way in source:
        if not way.is_way():
            continue
        tags = {t.k: t.v for t in way.tags}
        if tags["highway"] not in ROADS or tags.get("area") == "yes":
            continue
        points = []
        for n in way.nodes:
            if n.location.valid():
                p = [round(n.lon, 6), round(n.lat, 6)]
                if not points or points[-1] != p:
                    points.append(p)
        for key, run in split(points):
            cells[key].append(feature(way.id, tags, run))
    return cells


def write(cells, out, source_date):
    stage = out.with_name(out.name + ".next")
    shutil.rmtree(stage, ignore_errors=True)
    (stage / "packs").mkdir(parents=True)
    packs = []
    for (x, y), rows in sorted(cells.items()):
        parts, size = [[]], 0
        for row in rows:
            n = len(row.encode()) + 1
            if parts[-1] and size + n > MAX_BYTES:
                parts.append([]); size = 0
            parts[-1].append(row); size += n
        for i, part in enumerate(parts):
            lon, lat = x * GRID, y * GRID
            ident = f"grid_{y:03d}_{x:03d}_{i:03d}"
            raw = ('{"type":"FeatureCollection","features":[' + ",\n".join(part) + "]}").encode()
            (stage / "packs" / f"{ident}.geojson").write_bytes(raw)
            packs.append({"id": ident, "name": f"Дороги и тропы {lon}°E, {lat}°N" + (f" · часть {i + 1}/{len(parts)}" if len(parts) > 1 else ""),
                          "path": f"packs/{ident}.geojson", "type": "routing-geojson", "bounds": [lon, lat, lon + GRID, lat + GRID],
                          "bytes": len(raw), "sha256": hashlib.sha256(raw).hexdigest(), "feature_count": len(part),
                          "source": "OpenStreetMap / Geofabrik", "source_date": source_date})
    (stage / "catalog.json").write_text(json.dumps({
        "schema": "hunt-map-kz-routing-v1", "generated_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "source": "© OpenStreetMap contributors (ODbL 1.0), Geofabrik", "source_date": source_date, "grid_degrees": GRID,
        "packs": packs}, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    if out.exists():
        shutil.rmtree(out)
    stage.rename(out)
    return packs


if __name__ == "__main__":
    pbf, target = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
    date = osmium.io.Reader(str(pbf)).header().get("osmosis_replication_timestamp") or "unknown"
    result = write(read(pbf), target, date[:10])
    print(len(result), "packs", sum(p["bytes"] for p in result) // 1_000_000, "MB", "largest", max(p["bytes"] for p in result))
