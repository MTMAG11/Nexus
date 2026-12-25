// Atmospheric
/// Above the clouds as the sun goes.
static float cl(float3 x, float t, int o) { float2 w = float2(cos(TAU * t), sin(TAU * t)) * 0.16; float n = fbm3(float3(x.x * 0.42 + w.x, x.y * 0.75, x.z * 0.42 + w.y), o); return n * 2.5 - 0.98 - ss(-0.35, 0.85, x.y) * 0.80; }
SCENE(cloud_sea) {
  float3 o = float3(0, 1.45, 0), d = normalize(float3(p.x * 0.66, p.y * 0.66 - 0.10, 1)), L = normalize(float3(0.34, 0.085, 1)); float sd = max(dot(d, L), 0.0);
  float3 sky = mix(lin(0xffb070), lin(0x2c4f96), ss(-0.02, 0.62, d.y)); sky = mix(sky, lin(0xf2708a), exp(-pow((d.y - 0.13) * 7, 2)) * 0.5) + lin(0xffd08a) * (pow(sd, 26) * 0.75 + pow(sd, 900) * 5) + stars(p, 12, t) * ss(0.3, 0.9, p.y) * 0.4; float3 c = 0; float T = 1, z = 1.2;
  for (int i = 0; i < 74 && T > 0.02; i++) { float3 x = o + d * z; if (x.y > 0.95 && d.y > 0) break; float n = cl(x, t, 5); if (n > 0) { float s = cl(x + L * 0.30 + float3(0, 0.10, 0), t, 4); float lit = clamp(0.72 - s * 1.35, 0.0, 1.0); float3 k = mix(lin(0x5a4a86), lin(0xffc79a), lit) * 0.95 + lin(0xffe0b0) * pow(sd, 6) * lit * 0.9; k = mix(k, sky, 1 - exp(-z * 0.045)); float al = 1 - exp(-n * 2.6 * z * 0.05); c += T * al * k; T *= 1 - al; } z += 0.075 + z * 0.028; }
  return c + T * sky;
}

/// Ridges in the mist, one behind another.
SCENE(ridgelines) {
  float3 c = mix(lin(0xf7d9c4), lin(0x7fa3c7), ss(-0.2, 1.0, p.y)); float2 su = p - float2(0.65, 0.42); c += lin(0xffe9cf) * exp(-dot(su, su) * 2.2) * 0.5; c = mix(c, lin(0xfff3e2), fill(length(su) - 0.15, 0.006) * 0.9);
  for (int i = 0; i < 5; i++) { float2 b = su - float2(-0.9 + i * 0.11 + 0.05 * sin(TAU * t + i), -0.02 + 0.05 * abs(i - 2.0)); float fl = 0.010 * sin(TAU * (t * 4 + i * 0.3)); float d = abs(b.y - fl * abs(b.x) * 60 + abs(b.x) * 0.30) - 0.0035; c = mix(c, lin(0x3a4a5e), fill(max(d, abs(b.x) - 0.035), 0.003) * 0.8); }
  for (int l = 0; l < 8; l++) { float z = l / 7.0, s = mix(0.75, 1.5, z); float n = fbm(float2(p.x * s + l * 9.7, l * 2.0), 7); float h = mix(0.44, -0.92, z) + (n - 0.48) * mix(1.15, 0.85, z); if (l > 4) h += 0.028 * ss(0.5, 0.0, abs(fract(p.x * mix(26, 15, z)) - 0.5)) * vn(float2(floor(p.x * mix(26, 15, z)), l)) * 2.2; float d = p.y - h; float3 k = mix(lin(0xa9bcd0), lin(0x14283a), pow(z, 0.8)); k = mix(k, lin(0xf0cdb9), 0.22 * (1 - z)); float mist = ss(0.0, -0.42, d); k = mix(k, mix(lin(0xf3dccb), lin(0x6c8ba6), z), mist * mix(0.85, 0.55, z)); c = mix(c, k, fill(d, 0.003));
    float f = fbm(float2(p.x * 1.1 + l * 3.3, p.y * 4 + l), 5); float dr = 0.5 + 0.5 * sin(TAU * t + p.x * 1.5 + l * 1.7); c = mix(c, mix(lin(0xfbe8da), lin(0x9fb6c9), z), ss(0.42, 0.85, f * (0.82 + 0.3 * dr)) * ss(0.24, 0.0, abs(d + 0.13)) * 0.75); }
  return c;
}

/// The northern lights and the lake that shows them again.
static float3 lights(float2 p, float t) { float3 c = mix(lin(0x0d3346), lin(0x050a20), ss(-0.15, 0.85, p.y)) + stars(p, 13, t, 0.86) * ss(-0.05, 0.3, p.y);
  for (int k = 0; k < 3; k++) { float T = TAU * t + k * 2.1, x = p.x + 0.22 * sin(p.x * 1.3 + T) + 0.10 * sin(p.x * 2.9 - T); float foot = 0.20 + k * 0.17 + 0.16 * sin(p.x * (0.9 + k * 0.25) + k * 1.9 + 0.35 * sin(T)) + 0.10 * p.x * (k - 1); float y = p.y - foot;
    float fold = 0.25 + 0.75 * pow(0.5 + 0.5 * sin(x * (2.3 + k * 0.7) + k * 4 + 0.6 * sin(T)), 1.5); float ray = 0.45 + 0.55 * vn(float2(x * (17 + k * 7), 0.5 + 0.5 * sin(T))) + 0.5 * pow(vn(float2(x * 46 + k * 9, 3)), 3); float up = ss(-0.16 - 0.10 * ray, 0.05, y) * exp(-max(y, 0.0) * mix(3.6, 1.9, fold)); float3 g = mix(lin(0x3dffa2), lin(0x7a5cff), ss(0.10, 0.75, y)); g = mix(g, lin(0xff5fae), ss(0.55, 1.1, y) * 0.5); c += g * up * ray * fold * (0.62 - k * 0.13); }
  return c; }
SCENE(northern_lake) {
  float hz = -0.18; float3 c; float m = hz + 0.26 * fbm(float2(p.x * 1.1 + 3, 1), 6) - 0.07; float tr = hz + 0.11 * vn(float2(floor(p.x * 34), 2)) * (1 - abs(fract(p.x * 34) - 0.5) * 1.7) + 0.02;
  if (p.y > hz) { c = lights(p, t); c = mix(c, lin(0x0a2436) * (0.8 + fbm(p * 9, 4)), fill(p.y - m, 0.004)); c = mix(c, lin(0x020a10), fill(p.y - tr, 0.004)); }
  else { float dp = hz - p.y; float2 q = float2(p.x, hz + dp * 1.05); float z = 1 / (dp + 0.05); float r = (vn(float2(p.x * z * 0.9 + sin(TAU * t) * 0.6, z * 3.2 + cos(TAU * t) * 0.5)) - 0.5); q.x += r * 0.05 * (0.3 + dp); q.y += r * 0.11 * dp + 0.0; c = lights(q, t); float m2 = hz + 0.26 * fbm(float2(q.x * 1.1 + 3, 1), 6) - 0.05; c = mix(c, lin(0x0a2436), fill(q.y - m2, 0.01)); c = mix(c, lin(0x020a10), fill(q.y - hz - 0.05, 0.03)); c = c * 0.72 + lin(0x0c2c3c) * 0.25; c += lin(0x9affd8) * pow(clamp(r + 0.5, 0.0, 1.0), 9) * 0.25 * dp; }
  float rk = -0.90 + 0.22 * fbm(float2(p.x * 1.6 + 20, 4), 5) + 0.25 * ss(1.1, 2.6, abs(p.x)); c = mix(c, lin(0x02060b) + lin(0x2bd998) * 0.022 * fbm(p * float2(5, 12), 5), fill(p.y - rk, 0.005)); return c;
}

/// Open water at first light.
static float wave(float2 q, float t, int o) { float h = 0, k = 0.5; float2 d = float2(1, 0.3); float f = 0.8; for (int i = 0; i < o; i++) { float s = floor(1.0 + i * 0.7); float w = dot(q, d) * f + TAU * t * s * (i % 2 ? -1 : 1) + i * 1.9 + vn(q * f * 0.35 + i * 4) * 2.2; h += k * exp(sin(w) - 1); d = rot(d, 1.31); f *= 1.36; k *= 0.70; } return h; }
SCENE(open_sea) {
  float3 o = float3(0, 1.75, 0), d = normalize(float3(p.x * 0.7, p.y * 0.7 - 0.11, 1)), L = normalize(float3(-0.42, 0.13, 1)); float sd = max(dot(d, L), 0.0);
  float3 sky = mix(lin(0xffc79a), lin(0x4b86bd), ss(-0.02, 0.55, d.y)); float2 cp = d.xz / max(d.y + 0.06, 0.03); sky = mix(sky, mix(lin(0xff9e86), lin(0xfff0e0), ss(0.0, 0.5, d.y)), ss(0.47, 0.78, fbm(cp * float2(0.32, 0.5) + 2 + 0.05 * float2(cos(TAU * t), sin(TAU * t)), 6)) * 0.75 * ss(0.0, 0.10, d.y)); sky += lin(0xffd9a0) * (pow(sd, 22) * 0.55 + pow(sd, 1200) * 6); if (d.y > -0.002) return sky;
  float z = (o.y - 0.75) / -d.y; for (int i = 0; i < 60; i++) { float3 x = o + d * z; float h = x.y - wave(x.xz, t, 9) * 0.85; if (h < 0.0015 * z) break; z += h * 0.72; if (z > 70) break; } float3 x = o + d * z; float e = max(0.004 * z, 0.006); int n = z < 9 ? 20 : 12; float h0 = wave(x.xz, t, n); float3 N = normalize(float3(h0 - wave(x.xz + float2(e, 0), t, n), e / 0.85, h0 - wave(x.xz + float2(0, e), t, n))); N = normalize(mix(N, float3(0, 1, 0), 0.75 * min(1.0, sqrt(z * 0.012))));
  float3 r = reflect(d, N); r.y = abs(r.y); float fr = 0.03 + 0.97 * pow(1 - max(dot(N, -d), 0.0), 5); float rs = max(dot(r, L), 0.0); float3 rc = mix(lin(0xffbf94), lin(0x4b86bd), ss(0.0, 0.55, r.y)) + lin(0xffdca8) * (pow(rs, 300) * 7 + pow(rs, 30) * 0.7); float3 body = mix(lin(0x04283f), lin(0x1c8f96), ss(0.35, 1.35, h0)) * 0.55; float3 c = mix(body, rc, fr) + lin(0x54d6c4) * pow(ss(0.75, 1.65, h0), 2) * 0.12; return mix(c, mix(lin(0xffc79a), sky, 0.4), 1 - exp(-z * 0.022));
}

/// A storm a long way off.
/// How much cloud there is at a point of a storm: a tower, its anvil and its shelf, worn away by noise that is rounder than it is ragged.
static float cell(float3 x, float t, int o) {
  // Three towers of different heights grown together, the tallest pulled out to one side by the wind.
  float s = -9; float4 b[6] = { float4(0.55, 0.05, 0.92, 0.62), float4(-0.35, -0.10, 0.72, 0.40), float4(1.35, -0.12, 0.70, 0.38), float4(0.95, 0.52, 1.05, 0.26), float4(-1.0, -0.24, 0.55, 0.22), float4(0.35, 0.42, 0.50, 0.34) }; for (int i = 0; i < 6; i++) { float k = 1 - length((x - float3(b[i].xy, 0.12 * (i % 3 - 1))) / float3(b[i].zw, 0.62)); s = i ? -smin(-s, -k, 0.22) : k; } s = min(s, (x.y + 0.46) * 5);
  float w = TAU * t; float3 q = x * 2.7 + float3(0.10 * cos(w), 0.10 * sin(w), 3); float n = 0, a_ = 0.5; for (int i = 0; i < o; i++) { n += a_ * (1 - abs(2 * vn3(q) - 1)); q = q * 2.1 + float3(3.1, 7.7, 1.3); q.xy = rot(q.xy, 0.5); a_ *= 0.52; } return s * 1.15 + (n - 0.62) * 1.05;
}
static float3 storm(float2 p, float t, float fl, float fl2, thread float &cover) {
  cover = 0; if (p.y < -0.46) return 0; float T = 1; float3 c = 0, L = normalize(float3(-0.80, 0.34, 0.50)); float hi = ss(-0.45, 0.60, p.y), dz = 1.5 / 44;
  for (int i = 0; i < 44 && T > 0.02; i++) { float3 x = float3(p, 0.75 - (i + 0.5) * dz); float d = cell(x, t, 5) * ss(-0.44, -0.36, p.y); if (d <= 0) continue; float s = max(cell(x + L * 0.07, t, 4), 0.0) * 0.07 + max(cell(x + L * 0.18, t, 3), 0.0) * 0.13 + max(cell(x + L * 0.36, t, 2), 0.0) * 0.2; float lit = exp(-s * 9);
    float3 k = mix(lin(0x2a2d58), lin(0x7d79b0), 0.25 + 0.6 * hi) * 0.62 + mix(lin(0xc9546a), lin(0xffc994), hi) * lit * mix(0.45, 1.35, hi); float3 a = x - float3(0.15, -0.14, 0), b = x - float3(0.85, 0.40, 0); k += lin(0xcfc4ff) * (exp(-dot(a, a) * 9) * fl * 2.4 + exp(-dot(b, b) * 12) * fl2 * 2.2); float al = 1 - exp(-d * dz * 34); c += T * al * k; T *= 1 - al; }
  cover = 1 - T; return cover > 0 ? c / cover : 0;
}
SCENE(thunderhead) {
  float fl = pow(max(sin(TAU * t + 0.6), 0.0), 60) + 0.7 * pow(max(sin(TAU * t + 0.15), 0.0), 300), fl2 = pow(max(sin(TAU * t + 3.7), 0.0), 120); float3 c = mix(lin(0xf08a6c), lin(0x3a3f7c), ss(-0.62, 0.35, p.y)); c = mix(c, lin(0x0f1538), ss(0.2, 1.1, p.y)); c += lin(0xffb27a) * exp(-dot((p - float2(-1.7, -0.5)) * float2(0.6, 1.5), (p - float2(-1.7, -0.5)) * float2(0.6, 1.5)) * 2) * 0.35 + stars(p, 12, t) * ss(0.45, 1.0, p.y) * 0.8; c = mix(c, lin(0x7a4a72), ss(0.55, 0.75, fbm(p * float2(0.9, 5) + 8, 5)) * 0.35 * ss(0.4, -0.3, p.y));
  float rn = ss(0.40, 0.75, vn(float2(p.x * 22 + p.y * 5, p.y * 0.9))) * ss(-0.74, -0.45, p.y) * ss(-0.28, -0.40, p.y) * ss(1.15, 0.4, abs(p.x - 0.40)); c = mix(c, lin(0x3c3f6c) * (1 + fl), max(rn * 0.75, 0.55 * ss(1.25, 0.3, abs(p.x - 0.40)) * ss(-0.28, -0.42, p.y)));
  float bolt = 1e9, thin = 1e9; float2 A = float2(0.12, -0.36); for (int i = 0; i < 9; i++) { float2 B = A + float2((h11(i * 7.7 + 3) - 0.5) * 0.17, -0.046); bolt = min(bolt, seg(p, A, B)); if (i == 2 || i == 5) { float s = i == 2 ? 1 : -1; float2 C = B + float2(0.12 * s, -0.09); thin = min(thin, min(seg(p, B, C), seg(p, C, C + float2(0.03 * s, -0.10)))); } A = B; } float bf = ss(0.25, 0.6, fl) * step(p.y, -0.34); c += lin(0xe9e0ff) * bf * (exp(-bolt * 260) * 6 + exp(-thin * 420) * 3 + exp(-bolt * 14) * 0.5);
  float cov; float3 k = storm(p, t, fl, fl2, cov); c = mix(c, k, cov);
  float g = p.y + 0.74 - 0.06 * fbm(float2(p.x * 1.6, 1), 5); float tr = 0.035 * vn(float2(floor(p.x * 46), 4)) * (1 - 1.6 * abs(fract(p.x * 46) - 0.5)) * ss(0.4, 0.6, vn(float2(p.x * 2.2, 9))); c = mix(c, lin(0x0b0d1c) + lin(0x9f8fd8) * fl * 0.05, fill(g - tr, 0.004)); float2 hs = float2(p.x + 1.05, p.y + 0.665); c = mix(c, lin(0x07080f), fill(min(box(hs, float2(0.055, 0.03)), abs(hs.x) + abs(hs.y - 0.045) * 1.4 - 0.062), 0.003)); c += lin(0xffc870) * fill(box(hs - float2(0.012, -0.004), float2(0.010, 0.009)), 0.003) * 1.4; return c;
}

/// Dunes in the last hour, sand blowing from the crests.
static float dune(float2 q, int o) { float a_ = 0.8 * sin(q.x * 0.42 + q.y * 0.17 + 1.1 * sin(q.y * 0.23)); float k = q.y * 0.55 + a_; float s = fract(k / 2.4); float h = (s < 0.72 ? pow(s / 0.72, 1.45) : pow((1 - s) / 0.28, 0.9)) * (0.55 + 0.45 * vn(float2(q.x * 0.27, floor(k / 2.4) * 3.0))) * 1.25; h += vn(q * 0.5) * 0.25; if (o > 1) h += 0.010 * sin(q.y * 21 + 3.2 * sin(q.x * 1.7 + q.y) + q.x * 3); return h; }
SCENE(last_dune) {
  float3 o = float3(0, 2.35, 0), d = normalize(float3(p.x * 0.68, p.y * 0.68 - 0.15, 1)), L = normalize(float3(-0.86, 0.33, 0.30)); float3 sky = mix(lin(0xffb98a), lin(0x3f5fa0), ss(-0.05, 0.65, d.y)); sky = mix(sky, lin(0xe8788a), exp(-pow((d.y - 0.17) * 6.5, 2)) * 0.42); sky += stars(p, 12, t) * ss(0.4, 1.0, p.y) * 0.5; float2 mo = p - float2(0.95, 0.60); sky = mix(sky, lin(0xfff2df), max(fill(length(mo) - 0.095, 0.004) - fill(length(mo - float2(0.045, 0.025)) - 0.088, 0.004), 0.0));
  float z = 1.0; bool hit = false; for (int i = 0; i < 170; i++) { float3 x = o + d * z; float h = x.y - dune(x.xz, 1); if (h < 0.002 * z) { hit = true; break; } z += h * 0.42 + 0.003 * z; if (z > 46) break; } if (!hit) return sky; float3 x = o + d * z; float e = 0.006 + 0.0016 * z; int n = z < 16 ? 2 : 1; float3 N = normalize(float3(dune(x.xz - float2(e, 0), n) - dune(x.xz + float2(e, 0), n), 2 * e, dune(x.xz - float2(0, e), n) - dune(x.xz + float2(0, e), n)));
  float sh = 1, s = 0.12; for (int i = 0; i < 26; i++) { float3 y = x + L * s; float h = y.y - dune(y.xz, 1); sh = min(sh, 10 * h / s); s += clamp(h, 0.06, 0.6); if (sh < 0.01 || s > 9) break; } sh = clamp(sh, 0.0, 1.0); float df = max(dot(N, L), 0.0) * sh; float3 k = mix(lin(0xc8743f), lin(0xf0a868), vn(x.xz * 0.6)); float3 c = k * (df * float3(1.9, 1.35, 0.95) + mix(float3(0.13, 0.12, 0.30), float3(0.30, 0.24, 0.36), 0.5 + 0.5 * N.y) * 0.62); c += lin(0xffe2b0) * step(0.988, h21(floor(x.xz * 60))) * df * 0.5;
  float bl = fbm(float2(p.x * 1.6 - 0.0, p.y * 9 + 2), 4); float gust = 0.5 + 0.5 * sin(TAU * (t - p.x * 0.35)); c += lin(0xffcf9a) * ss(0.45, 0.8, bl) * gust * 0.14 * ss(2, 12, z); return mix(c, mix(lin(0xf0a07f), sky, 0.45), 1 - exp(-pow(z * 0.034, 1.6)));
}
