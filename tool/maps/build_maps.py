"""Builds the bundled MAP-format SVGs in assets/maps/ and the 3D-globe polygon
files in assets/maps/globe/ from Natural Earth data.

Natural Earth is public domain (https://www.naturalearthdata.com/about/terms-of-use/).
Each country path id is its ISO 3166-1 alpha-2 code and each subdivision path id
its ISO 3166-2 code, matching the backend's seeded map regions (svgId).

Usage (download the two GeoJSON files first, see tool/maps/README.md):
    python3 -I tool/maps/build_maps.py <ne_50m_admin_0_countries.geojson> \
        <ne_10m_admin_1_states_provinces.geojson> assets/maps

Globe files (`assets/maps/globe/<name>.bin`, little-endian):
    'LMG1', u16 regionCount, f32 x4 file bbox (minLng, minLat, maxLng, maxLat)
    per region: u8 idLen + ascii id, f32 centerLng, f32 centerLat,
                f32 mainRadiusDeg (largest ring), f32 fullRadiusDeg (every ring),
                f32 x4 bbox, u16 ringCount
    per ring:   u8 isHole, u16 n, n x (i16 lng*100, i16 lat*100); closed implicitly
"""

import json
import math
import os
import struct
import sys

ARAB_LEAGUE = {
    "DZ", "BH", "KM", "DJ", "EG", "IQ", "JO", "KW", "LB", "LY", "MR",
    "MA", "OM", "PS", "QA", "SA", "SO", "SD", "SY", "TN", "AE", "YE",
}
WIDTH = 1000.0


def rings_of(geometry):
    if geometry["type"] == "Polygon":
        return [geometry["coordinates"]]
    if geometry["type"] == "MultiPolygon":
        return geometry["coordinates"]
    return []


def simplify_indices(points, tolerance):
    """Douglas-Peucker, iterative; returns the indices kept."""
    if len(points) < 4:
        return list(range(len(points)))
    keep = [False] * len(points)
    keep[0] = keep[-1] = True
    stack = [(0, len(points) - 1)]
    while stack:
        start, end = stack.pop()
        ax, ay = points[start]
        bx, by = points[end]
        dx, dy = bx - ax, by - ay
        norm = math.hypot(dx, dy)
        best, index = -1.0, -1
        for i in range(start + 1, end):
            px, py = points[i]
            # A closed ring starts and ends on the same point: measure from it.
            if norm < 1e-9:
                dist = math.hypot(px - ax, py - ay)
            else:
                dist = abs(dy * px - dx * py + bx * ay - by * ax) / norm
            if dist > best:
                best, index = dist, i
        if best > tolerance and index > 0:
            keep[index] = True
            stack.append((start, index))
            stack.append((index, end))
    return [i for i, k in enumerate(keep) if k]


def simplify(points, tolerance):
    return [points[i] for i in simplify_indices(points, tolerance)]


def ring_area(points):
    return abs(sum(x1 * y2 - x2 * y1 for (x1, y1), (x2, y2) in zip(points, points[1:]))) / 2


def build(features, name, bounds=None):
    """features: [(id, geometry)]. Projects equirectangularly around the mean
    latitude, fits WIDTH, and writes one path per id."""
    lons, lats = [], []
    for _, geometry in features:
        for polygon in rings_of(geometry):
            for lon, lat in polygon[0]:
                lons.append(lon)
                lats.append(lat)
    if bounds:
        min_lon, min_lat, max_lon, max_lat = bounds
    else:
        min_lon, max_lon, min_lat, max_lat = min(lons), max(lons), min(lats), max(lats)
    k = math.cos(math.radians((min_lat + max_lat) / 2))
    scale = WIDTH / ((max_lon - min_lon) * k)
    height = (max_lat - min_lat) * scale
    tolerance = 0.6  # in output units

    def project(lon, lat):
        return ((lon - min_lon) * k * scale, (max_lat - lat) * scale)

    grouped = {}
    for region_id, geometry in features:
        grouped.setdefault(region_id, []).extend(rings_of(geometry))
    out = []
    for region_id in sorted(grouped):
        parts = []
        polygons = grouped[region_id]
        biggest = max((ring_area([project(*p) for p in poly[0]]) for poly in polygons), default=0)
        for polygon in polygons:
            for ring in polygon:
                pts = simplify([project(lon, lat) for lon, lat in ring], tolerance)
                area = ring_area(pts)
                # Drop specks, but never the region's main shape.
                if len(pts) < 4 or (area < 4 and area < biggest):
                    continue
                parts.append(
                    "M" + "L".join(f"{x:.1f} {y:.1f}" for x, y in pts[:-1]) + "Z"
                )
        if parts:
            out.append(f'  <path id="{region_id}" d="{"".join(parts)}"/>')
    svg = (
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {WIDTH:.0f} {height:.0f}">\n'
        + "\n".join(out)
        + "\n</svg>\n"
    )
    return name, svg


def unit(lon, lat):
    lon, lat = math.radians(lon), math.radians(lat)
    c = math.cos(lat)
    return (c * math.cos(lon), c * math.sin(lon), math.sin(lat))


def angle_deg(a, b):
    d = max(-1.0, min(1.0, a[0] * b[0] + a[1] * b[1] + a[2] * b[2]))
    return math.degrees(math.acos(d))


def build_globe(features, name, tol_deg, min_area_deg2, budget, tol_overrides=None):
    """features: [(id, geometry)] in lon/lat. Simplifies in locally scaled
    degrees (lon x cos(lat), so the tolerance is roughly an arc length), keeps
    every part above min_area_deg2 plus each region's largest ring, and packs
    the result into the LMG1 binary described in the module docstring."""
    tol_overrides = tol_overrides or {}
    grouped = {}
    for region_id, geometry in features:
        grouped.setdefault(region_id, []).extend(rings_of(geometry))

    def scaled(ring):
        lat0 = sum(p[1] for p in ring) / len(ring)
        k = max(math.cos(math.radians(lat0)), 0.05)
        return [(lon * k, lat) for lon, lat in ring], k

    regions = []
    total = 0
    for region_id in sorted(grouped):
        tol = tol_overrides.get(region_id, tol_deg)
        polygons = grouped[region_id]
        areas = [ring_area(scaled(poly[0])[0]) for poly in polygons]
        biggest = max(areas, default=0)
        rings = []  # (is_hole, area, [(lon, lat)])
        for poly, area in zip(polygons, areas):
            if area < min_area_deg2 and area < biggest:
                continue
            for idx, ring in enumerate(poly):
                s, k = scaled(ring)
                pts = []
                # A ring smaller than the tolerance collapses to a line: refine until it has a shape.
                for t in (tol, tol / 4, tol / 16, 0.0):
                    pts = [ring[i] for i in simplify_indices(s, t)]
                    if len(pts) > 1 and pts[0] == pts[-1]:
                        pts = pts[:-1]
                    if len(pts) >= 3:
                        break
                if len(pts) < 3:
                    continue
                kept_area = ring_area([(p[0] * k, p[1]) for p in pts] + [(pts[0][0] * k, pts[0][1])])
                if idx > 0 and kept_area < min_area_deg2:
                    continue
                rings.append((idx > 0, kept_area, pts))
        outers = [r for r in rings if not r[0]]
        if not outers:
            continue
        main = max(outers, key=lambda r: r[1])
        cx = cy = cz = 0.0
        for lon, lat in main[2]:
            x, y, z = unit(lon, lat)
            cx, cy, cz = cx + x, cy + y, cz + z
        norm = math.sqrt(cx * cx + cy * cy + cz * cz) or 1.0
        centre = (cx / norm, cy / norm, cz / norm)
        main_r = max(angle_deg(centre, unit(*p)) for p in main[2])
        full_r = max(angle_deg(centre, unit(*p)) for r in rings for p in r[2])
        lons = [p[0] for r in rings for p in r[2]]
        lats = [p[1] for r in rings for p in r[2]]
        regions.append(
            {
                "id": region_id,
                "centre": (math.degrees(math.atan2(centre[1], centre[0])), math.degrees(math.asin(centre[2]))),
                "main_r": main_r,
                "full_r": full_r,
                "bbox": (min(lons), min(lats), max(lons), max(lats)),
                "rings": rings,
            }
        )
        total += sum(len(r[2]) for r in rings)

    def q(v):
        return max(-32767, min(32767, round(v * 100)))

    buf = bytearray(b"LMG1")
    buf += struct.pack("<H", len(regions))
    buf += struct.pack(
        "<4f",
        min(r["bbox"][0] for r in regions),
        min(r["bbox"][1] for r in regions),
        max(r["bbox"][2] for r in regions),
        max(r["bbox"][3] for r in regions),
    )
    for r in regions:
        rid = r["id"].encode("ascii")
        buf += struct.pack("<B", len(rid)) + rid
        buf += struct.pack("<2f", *r["centre"])
        buf += struct.pack("<2f", r["main_r"], r["full_r"])
        buf += struct.pack("<4f", *r["bbox"])
        buf += struct.pack("<H", len(r["rings"]))
        for is_hole, _, pts in r["rings"]:
            buf += struct.pack("<BH", 1 if is_hole else 0, len(pts))
            buf += struct.pack(f"<{2 * len(pts)}h", *[q(v) for p in pts for v in p])
    assert total <= budget, f"{name}: {total} vertices exceed the budget of {budget}"
    return name, bytes(buf), len(regions), total


def main():
    countries_path, admin1_path, out_dir = sys.argv[1:4]
    countries = json.load(open(countries_path))["features"]
    admin1 = json.load(open(admin1_path))["features"]

    def code(f):
        return f["properties"]["ISO_A2_EH"]

    def centre(f):
        # The main landmass only, so overseas territories do not drag it around.
        pts = max((poly[0] for poly in rings_of(f["geometry"])), key=ring_area)
        return (sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts))

    world = [(code(f), f["geometry"]) for f in countries if code(f) not in ("-99", "AQ")]

    def in_box(f, box):
        lon, lat = centre(f)
        return box[0] <= lon <= box[2] and box[1] <= lat <= box[3]

    arab_box = (-18.0, -13.0, 60.0, 38.0)
    arab = [
        (code(f), f["geometry"])
        for f in countries
        if code(f) != "-99" and (code(f) in ARAB_LEAGUE or in_box(f, arab_box))
    ]
    africa = [
        (code(f), f["geometry"])
        for f in countries
        if code(f) != "-99" and f["properties"]["CONTINENT"] == "Africa"
    ]

    def subdivisions(country):
        return [
            (f["properties"]["iso_3166_2"], f["geometry"])
            for f in admin1
            if f["properties"].get("iso_a2") == country
        ]

    outputs = [
        build(world, "world", bounds=(-170.0, -58.0, 190.0, 84.0)),
        build(arab, "arab-world", bounds=(-18.0, -13.0, 60.0, 40.0)),
        build(africa, "africa"),
        build(subdivisions("EG"), "egypt-governorates"),
        build(subdivisions("SA"), "saudi-regions"),
    ]
    for name, svg in outputs:
        with open(f"{out_dir}/{name}.svg", "w") as fh:
            fh.write(svg)
        print(f"{name}.svg {len(svg) // 1024} KB, {svg.count('<path')} paths")

    # The globe draws the whole earth (Antarctica included, inert, coarser) as the base layer;
    # the two subdivision sets are overlays on top of it.
    globe_dir = f"{out_dir}/globe"
    os.makedirs(globe_dir, exist_ok=True)
    globe_world = [(code(f), f["geometry"]) for f in countries if code(f) != "-99"]
    globe_outputs = [
        build_globe(globe_world, "world", 0.2, 0.01, 12000, tol_overrides={"AQ": 0.5}),
        build_globe(subdivisions("EG"), "egypt-governorates", 0.03, 0.001, 3000),
        build_globe(subdivisions("SA"), "saudi-regions", 0.03, 0.001, 3000),
    ]
    for name, data, count, vertices in globe_outputs:
        with open(f"{globe_dir}/{name}.bin", "wb") as fh:
            fh.write(data)
        print(f"globe/{name}.bin {len(data) // 1024} KB, {count} regions, {vertices} vertices")


if __name__ == "__main__":
    main()
