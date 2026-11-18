# Map data

## Flat SVGs

`assets/maps/<slug>.svg` holds one SVG per seeded map asset (`world`, `arab-world`, `africa`,
`egypt-governorates`, `saudi-regions`). Path ids are ISO 3166-1 alpha-2 codes for countries and
ISO 3166-2 codes for subdivisions, which is what the backend stores as each region's `svgId`.
The flat board (`FlatMapBoard`) is the fallback for map assets without globe data; it loads the
bundled file first and falls back to the asset's `svgUrl`.

## Globe polygons

`assets/maps/globe/<name>.bin` holds lat/lng polygons for the 3D globe (`lib/shared/widgets/globe`):

- `world.bin`: every country (Antarctica included, inert) as the base layer. `arab-world` and
  `africa` quizzes are the world plus their highlighted ISO ids, so they need no file of their own.
- `egypt-governorates.bin`, `saudi-regions.bin`: subdivision overlays drawn on top of the world.

The binary layout (`LMG1`) is documented in `build_maps.py`. Budgets asserted by the script:
12 000 vertices for the world, 3 000 per overlay. Rings smaller than the tolerance are refined so
tiny regions (Luxor, Bahrain, Singapore) keep a shape; `test/shared/globe/globe_data_test.dart`
guards the id parity with the SVGs.

## Globe texture

`assets/maps/globe/earth_2048.jpg` and `earth_1024.jpg` are equirectangular rasters sampled by
`shaders/globe.frag` (the small one is used while the disc is small, to avoid shimmer). Source:
Natural Earth II with shaded relief and water, 1:50m (`NE2_50M_SR_W`), public domain. NASA Blue
Marble is a drop-in alternative.

Source for everything: [Natural Earth](https://www.naturalearthdata.com/), public domain. The app
credits it in Settings → About.

## To rebuild

```bash
mkdir -p /tmp/ne && cd /tmp/ne
B=https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson
curl -sSfLO $B/ne_50m_admin_0_countries.geojson
curl -sSfLO $B/ne_10m_admin_1_states_provinces.geojson
curl -sSfLO https://naturalearth.s3.amazonaws.com/50m_raster/NE2_50M_SR_W.zip && unzip -q NE2_50M_SR_W.zip
cd -
python3 -I tool/maps/build_maps.py /tmp/ne/ne_50m_admin_0_countries.geojson \
  /tmp/ne/ne_10m_admin_1_states_provinces.geojson assets/maps
tool/maps/build_texture.sh /tmp/ne/NE2_50M_SR_W/NE2_50M_SR_W.tif assets/maps/globe
```

A new map on the backend needs a matching `build(...)` line in `build_maps.py`, named after the
map's `slug`; a new subdivision set also needs a `build_globe(...)` line and its slug added to
`kGlobeOverlaySlugs` in `lib/shared/widgets/globe/globe_loader.dart`.
