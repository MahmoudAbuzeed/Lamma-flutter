"""Builds the bundled MAP-format SVGs in assets/maps/ from Natural Earth data.

Natural Earth is public domain (https://www.naturalearthdata.com/about/terms-of-use/).
Each country path id is its ISO 3166-1 alpha-2 code and each subdivision path id
its ISO 3166-2 code, matching the backend's seeded map regions (svgId).

Usage (download the two GeoJSON files first, see tool/maps/README.md):
    python3 -I tool/maps/build_maps.py <ne_50m_admin_0_countries.geojson> \
        <ne_10m_admin_1_states_provinces.geojson> assets/maps
"""

import json
import math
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


def simplify(points, tolerance):
    """Douglas-Peucker, iterative."""
    if len(points) < 4:
        return points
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
    return [p for p, k in zip(points, keep) if k]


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


if __name__ == "__main__":
    main()
