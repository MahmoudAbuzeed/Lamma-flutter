#version 460 core
#include <flutter/runtime_effect.glsl>

// Textured, lit sphere under the vector country overlay (lib/shared/widgets/globe).
// The inverse rotation (uCol0..2 = columns of the view matrix) and the lat/lng
// formula mirror GlobeProjection.unproject so borders land on the coastlines.

uniform vec2 uCenter;
uniform float uRadius;
uniform vec3 uCol0;
uniform vec3 uCol1;
uniform vec3 uCol2;
uniform vec3 uLight;
uniform vec4 uRim;
uniform vec4 uTint;
uniform vec2 uTexSize;
uniform sampler2D uEarth;

out vec4 fragColor;

// The sampler is nearest-neighbour, so blend the four texels around the point ourselves.
vec3 sampleEarth(vec2 uv) {
  vec2 st = uv * uTexSize - 0.5;
  vec2 i = floor(st);
  vec2 f = st - i;
  vec2 base = (i + 0.5) / uTexSize;
  vec2 dx = vec2(1.0 / uTexSize.x, 0.0);
  vec2 dy = vec2(0.0, 1.0 / uTexSize.y);
  vec3 a = texture(uEarth, base).rgb;
  vec3 b = texture(uEarth, base + dx).rgb;
  vec3 c = texture(uEarth, base + dy).rgb;
  vec3 d = texture(uEarth, base + dx + dy).rgb;
  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void main() {
  vec2 p = (FlutterFragCoord().xy - uCenter) / uRadius;
  float r = length(p);
  float edge = 1.5 / uRadius;
  float cover = 1.0 - smoothstep(1.0 - edge, 1.0 + edge, r);
  if (cover <= 0.0) {
    fragColor = vec4(0.0);
    return;
  }
  float d = sqrt(max(0.0, 1.0 - r * r));
  vec3 n = vec3(d, p.x, -p.y);
  float x = dot(uCol0, n);
  float y = dot(uCol1, n);
  float z = dot(uCol2, n);
  float lat = asin(clamp(z, -1.0, 1.0));
  float lng = atan(y, x);
  vec2 uv = vec2(0.5 + lng / 6.28318530718, 0.5 - lat / 3.14159265359);
  vec3 col = sampleEarth(uv);
  float diff = 0.55 + 0.45 * max(dot(n, uLight), 0.0);
  col *= diff;
  float lum = dot(col, vec3(0.299, 0.587, 0.114));
  col = mix(col, mix(vec3(lum), uTint.rgb, 0.5), uTint.a);
  float rim = pow(1.0 - d, 3.0);
  col = mix(col, uRim.rgb, rim * uRim.a);
  fragColor = vec4(col * cover, cover);
}
