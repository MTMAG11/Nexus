// What every scene shares. A scene is `float3 name(float2 p, float t, float a)`: p is up to 1 high and `a` wide each way, t runs 0..1 and must
// arrive where it began, the answer is a colour in linear light. Everything is drawn here from arithmetic; nothing is traced or copied.
#include <metal_stdlib>
using namespace metal;
constant float TAU = 6.28318530718, PI = 3.14159265359;
#define SCENE(n) float3 n(float2 p, float t, float a); \
kernel void k_##n(texture2d<float, access::write> o [[texture(0)]], constant float4 &u [[buffer(0)]], uint2 g [[thread_position_in_grid]]) { \
  float2 R = float2(o.get_width(), o.get_height()); float3 c = 0; int N = int(u.y); \
  for (int i = 0; i < N * N; i++) { float2 q = float2(g) + (float2(i % N, i / N) + 0.5) / N; float2 p = (q * 2 - R) / R.y; p.y = -p.y; c += clamp(n(p, u.x, R.x / R.y), 0, 8); } \
  c = film(c / (N * N)); o.write(float4(c + (h21(float2(g)) - 0.5) / 255 * u.z, 1), g); } \
float3 n(float2 p, float t, float a)

static float h11(float n) { return fract(sin(n * 127.1) * 43758.5453); }
static float h21(float2 p) { p = fract(p * float2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
static float2 h22(float2 p) { float n = h21(p); return float2(n, h21(p + n + 7.7)); }
static float h31(float3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
static float2 rot(float2 p, float a) { float c = cos(a), s = sin(a); return float2(c * p.x - s * p.y, s * p.x + c * p.y); }
static float vn(float2 p) { float2 i = floor(p), f = fract(p); f = f * f * (3 - 2 * f); return mix(mix(h21(i), h21(i + float2(1, 0)), f.x), mix(h21(i + float2(0, 1)), h21(i + 1), f.x), f.y); }
static float vn3(float3 p) { float3 i = floor(p), f = fract(p); f = f * f * (3 - 2 * f);
  return mix(mix(mix(h31(i), h31(i + float3(1,0,0)), f.x), mix(h31(i + float3(0,1,0)), h31(i + float3(1,1,0)), f.x), f.y), mix(mix(h31(i + float3(0,0,1)), h31(i + float3(1,0,1)), f.x), mix(h31(i + float3(0,1,1)), h31(i + 1), f.x), f.y), f.z); }
static float fbm(float2 p, int o = 5) { float s = 0, a = 0.5; for (int i = 0; i < o; i++) { s += a * vn(p); p = rot(p, 0.6) * 2.03 + 11.3; a *= 0.5; } return s; }
static float fbm3(float3 p, int o = 5) { float s = 0, a = 0.5; for (int i = 0; i < o; i++) { s += a * vn3(p); p = p * 2.03 + float3(3.1, 7.7, 1.3); p.xy = rot(p.xy, 0.5); a *= 0.5; } return s; }
/// Noise that comes back after one turn: a walk round a circle through more dimensions.
static float loopn(float2 p, float t, float r = 0.5, int o = 4) { float w = TAU * t; return mix(fbm3(float3(p, cos(w) * r + 5), o), fbm3(float3(p + 31.7, sin(w) * r + 9), o), 0.5); }
static float ss(float a, float b, float x) { return smoothstep(a, b, x); }
static float box(float2 p, float2 b) { float2 d = abs(p) - b; return length(max(d, 0)) + min(max(d.x, d.y), 0.0); }
static float rbox(float2 p, float2 b, float r) { return box(p, b - r) - r; }
static float box3(float3 p, float3 b) { float3 d = abs(p) - b; return length(max(d, 0)) + min(max(d.x, max(d.y, d.z)), 0.0); }
static float seg(float2 p, float2 a, float2 b) { float2 q = p - a, d = b - a; return length(q - d * clamp(dot(q, d) / dot(d, d), 0.0, 1.0)); }
static float smin(float a, float b, float k) { float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0); return mix(b, a, h) - k * h * (1 - h); }
/// Filled inside a shape, one pixel soft.
static float fill(float d, float w = 0.004) { return ss(w, -w, d); }
static float3 lin(uint h) { float3 c = float3((h >> 16) & 255, (h >> 8) & 255, h & 255) / 255; return pow(c, 2.2); }
static float3 pal(float t, float3 a, float3 b, float3 c, float3 d) { return a + b * cos(TAU * (c * t + d)); }
static float3 ramp3(float t, uint a, uint b, uint c) { return t < 0.5 ? mix(lin(a), lin(b), t * 2) : mix(lin(b), lin(c), t * 2 - 1); }
static float3 ramp4(float t, uint a, uint b, uint c, uint d) { t = clamp(t, 0.0, 1.0) * 3; return t < 1 ? mix(lin(a), lin(b), t) : t < 2 ? mix(lin(b), lin(c), t - 1) : mix(lin(c), lin(d), t - 2); }
/// Highlights roll off as on film, then back to what a screen shows.
static float3 film(float3 c) { c = max(c, 0); c = c * (1 + c * 0.10) / (1 + c * 0.42); return pow(clamp(c * 1.18, 0, 1), float3(1 / 2.2)); }
static float3 stars(float2 p, float s, float t, float keep = 0.9) { float3 c = 0; for (int k = 0; k < 3; k++) { float2 q = p * s * (1 + k * 0.7) + k * 17.3, i = floor(q), f = fract(q) - 0.5, h = h22(i); if (h.x < keep) continue; float2 o = (h22(i + 3.3) - 0.5) * 0.7; float b = 0.55 + 0.45 * sin(TAU * (t * (1 + floor(h.y * 3)) + h.y * 9)); c += exp(-dot(f - o, f - o) * 190) * b * mix(float3(0.7, 0.8, 1.2), float3(1.2, 0.95, 0.75), h.y) * (h.x - keep) / (1 - keep) * 2; } return c; }
