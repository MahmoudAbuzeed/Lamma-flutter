# Map SVGs

`assets/maps/<slug>.svg` holds one SVG per seeded map asset (`world`, `arab-world`, `africa`,
`egypt-governorates`, `saudi-regions`). Path ids are ISO 3166-1 alpha-2 codes for countries and
ISO 3166-2 codes for subdivisions, which is what the backend stores as each region's `svgId`.
The MAP renderer loads the bundled file first and falls back to the asset's `svgUrl`.

Source: [Natural Earth](https://www.naturalearthdata.com/), public domain.

To rebuild:

```bash
mkdir -p /tmp/ne && cd /tmp/ne
B=https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson
curl -sSfLO $B/ne_50m_admin_0_countries.geojson
curl -sSfLO $B/ne_10m_admin_1_states_provinces.geojson
cd -
python3 -I tool/maps/build_maps.py /tmp/ne/ne_50m_admin_0_countries.geojson \
  /tmp/ne/ne_10m_admin_1_states_provinces.geojson assets/maps
```

A new map on the backend needs a matching `build(...)` line in `build_maps.py`, named after the
map's `slug`.
