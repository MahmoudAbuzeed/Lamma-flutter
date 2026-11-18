#!/bin/sh
# Builds the globe textures assets/maps/globe/earth_{2048,1024}.jpg from one public-domain
# equirectangular raster (Natural Earth II shaded relief, or NASA Blue Marble).
# Usage: tool/maps/build_texture.sh <NE2_50M_SR_W.tif | world.topo.bathy.jpg> assets/maps/globe
set -e
src=$1
out=$2
mkdir -p "$out"
sips -s format jpeg -s formatOptions 82 -z 1024 2048 "$src" --out "$out/earth_2048.jpg" >/dev/null
sips -s format jpeg -s formatOptions 82 -z 512 1024 "$src" --out "$out/earth_1024.jpg" >/dev/null
ls -la "$out"/earth_*.jpg
