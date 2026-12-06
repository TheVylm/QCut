#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;
uniform float uMode; // 1.0 = Глитч, 2.0 = Ретро VHS, 3.0 = Свечение
uniform sampler2D uTexture;

out vec4 fragColor;

float rand(vec2 co) {
  return fract(sin(dot(co.xy, vec2(12.9898, 78.233))) * 43758.5453);
}

void main() {
  vec2 uv = FlutterFragCoord().xy / uSize;

  if (uMode > 0.5 && uMode < 1.5) {
    // Глитч: RGB-сдвиг и полосы
    float slice = floor(uv.y * 24.0);
    float jitter = (rand(vec2(slice, floor(uTime * 12.0))) - 0.5) * 0.025;
    float r = texture(uTexture, vec2(clamp(uv.x + jitter + 0.008, 0.0, 1.0), uv.y)).r;
    float g = texture(uTexture, vec2(clamp(uv.x + jitter, 0.0, 1.0), uv.y)).g;
    float b = texture(uTexture, vec2(clamp(uv.x + jitter - 0.008, 0.0, 1.0), uv.y)).b;
    float scan = 0.92 + 0.08 * sin(uv.y * uSize.y * 1.5);
    fragColor = vec4(r * scan, g * scan, b * scan, 1.0);
    return;
  }

  if (uMode >= 1.5 && uMode < 2.5) {
    // Ретро VHS: виньетка, тёплое зерно и лёгкий сдвиг
    float shift = 0.004 * sin(uTime * 6.0 + uv.y * 12.0);
    vec4 base = texture(uTexture, vec2(clamp(uv.x + shift, 0.0, 1.0), uv.y));
    float noise = (rand(uv * 100.0 + uTime) - 0.5) * 0.08;
    float dist = distance(uv, vec2(0.5));
    float vig = smoothstep(0.85, 0.25, dist);
    vec3 col = base.rgb * vig + vec3(noise);
    col.r *= 1.08;
    col.b *= 0.92;
    fragColor = vec4(clamp(col, 0.0, 1.0), base.a);
    return;
  }

  // Свечение (Bloom + фиолетовый оттенок по краям)
  vec4 col = texture(uTexture, uv);
  vec2 off = vec2(2.0) / uSize;
  vec4 blur = (
    texture(uTexture, clamp(uv + vec2(off.x, 0.0), 0.0, 1.0)) +
    texture(uTexture, clamp(uv - vec2(off.x, 0.0), 0.0, 1.0)) +
    texture(uTexture, clamp(uv + vec2(0.0, off.y), 0.0, 1.0)) +
    texture(uTexture, clamp(uv - vec2(0.0, off.y), 0.0, 1.0))
  ) * 0.25;
  fragColor = mix(col, max(col, blur * 1.18), 0.45);
}
