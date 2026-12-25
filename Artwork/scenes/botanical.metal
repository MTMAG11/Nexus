// Botanical
/// One leaf along +x from the origin, `l` long: distance outside, and in `v` how near a vein is.
static float leaf(float2 q, float l, float w, thread float &v) { float u = q.x / l; float half_ = w * pow(max(sin(PI * clamp(pow(clamp(u, 0.0, 1.0), 0.78), 0.0, 1.0)), 0.0), 0.8); float d = abs(q.y) - half_; if (u < 0 || u > 1) d = length(q - float2(clamp(q.x, 0.0, l), 0)); float r = fract((u * 11 - abs(q.y) / w * 2.1)); v = max(ss(0.012, 0.0, abs(q.y)), 0.75 * ss(0.16, 0.0, abs(r - 0.5)) * ss(0, 0.02, abs(q.y))); return d; }

/// A thicket of leaves with the sun behind some of them.
SCENE(understory) {
  float w = TAU * t; float2 L = float2(0.35, 0.55); float gl = exp(-dot((p - L) * float2(0.65, 0.9), (p - L) * float2(0.65, 0.9)) * 1.5); float3 c = mix(lin(0x0d3a34), lin(0xf2f4bd), gl);
  for (int l = 0; l < 4; l++) { float z = l / 3.0; int n = l == 3 ? 10 : 12; for (int i = 0; i < n; i++) { float h = h11(l * 31.0 + i * 7.3 + 1), k = h11(l * 11.0 + i * 3.1 + 5); bool top = (i & 1) == 1; float u = (i + 0.2 + 0.6 * h) / n * 2 - 1; float x0 = u * (a + 0.35); float2 base = float2(x0, top ? 1.18 : -1.18); float an = top ? -PI / 2 + u * 0.75 + (h - 0.5) * 0.9 : PI / 2 - u * 0.55 + (h - 0.5) * 1.0; an += 0.03 * sin(w + h * TAU) * (1 + z);
      float len = mix(1.25, 1.15, z) * (0.75 + 0.5 * k) * (0.66 + 0.5 * ss(0.1, 1.0, abs(u))); float2 q = rot(p - base, -an); float s = clamp(q.x / len, 0.0, 1.0); q.y += q.x * q.x * 0.30 * (k - 0.5) / len; float soft = mix(0.014, 0.004, z), d, v = 0; bool frond = (i + l) % 3 != 0;
      if (frond) { float env = len * 0.36 * pow(max(sin(PI * pow(clamp(s, 0.001, 1.0), 0.62)), 0.0), 0.7); float ay = abs(q.y); float m = 13; float r = (q.x - ay * 0.85) / len * m; float fr = abs(fract(r) - 0.5); float wd = 0.40 * (1 - 0.72 * ay / max(env, 1e-3)); d = max((fr - wd) * len / m * 0.75, ay - env); d = max(d, max(-q.x, q.x - len * 0.98)); d = min(d, max(ay - 0.008 * (1.3 - s), max(-q.x, q.x - len))); v = ss(0.10, 0.0, fr) * 0.8; }
      else d = leaf(q, len * 0.95, len * 0.21, v);
      float side = q.y > 0 ? 1.0 : 0.70; float3 g = mix(lin(0x8fc27a), lin(0x0b2a20), pow(z, 0.75)); g = mix(g, mix(lin(0x2f8f55), lin(0xa8cf4c), k), (1 - z) * 0.35 + 0.18 * h * z); float pl = exp(-dot(p - L, p - L) * 1.3); g *= side * (0.85 + 0.5 * v); g += lin(0xe6f07a) * pl * mix(0.50, 0.14, z) * side; if (l == 3) g *= 0.42; float m = fill(d, soft); c = mix(c * (1 - 0.18 * fill(d - 0.02, 0.05) * z), g, m); } 
    c = mix(c, lin(0xd9ecb0), gl * 0.20 * (1 - z)); }
  float2 s = rot(p - float2(0.9, 1.3), 0.95); c += lin(0xfff6c0) * pow(vn(float2(s.y * 4.5, 1)), 3) * ss(-2.6, 0.0, s.x) * (0.20 + 0.05 * sin(w)); for (int i = 0; i < 16; i++) { float h = h11(i + 2.0); float2 k = float2(h11(i + 5.0) * 2 * a - a + 0.08 * sin(TAU * (t + h)), h * 1.6 - 0.8 + 0.06 * cos(TAU * (t + h * 3))); c += lin(0xfff4c0) * 0.00006 / (dot(p - k, p - k) + 0.00006) * (0.5 + 0.5 * sin(TAU * (t * 2 + h))); }
  return c;
}

/// Water lilies from above.
SCENE(lily_pond) {
  float2 wv = float2(loopn(p * 1.7, t, 0.35, 3), loopn(p * 1.7 + 40, t, 0.35, 3)) - 0.45; float3 c = mix(lin(0x06343a), lin(0x0f6a63), fbm(p * 1.2 + wv * 0.8, 4)); float ca = 1 - abs(2 * loopn(p * 3.2 + wv, t, 0.4, 3) - 0.92); c += lin(0x9ff0d8) * pow(clamp(ca, 0.0, 1.0), 16) * 0.09; c += lin(0xbfe8ff) * pow(fbm(p * float2(0.8, 1.6) + wv * 1.6 + 7, 4), 4) * 0.5;
  for (int i = 0; i < 26; i++) { float h = h11(i * 1.7 + 1), k = h11(i * 2.9 + 3); float2 o = float2(fract(i * 0.618 + 0.1) * 2 * (a + 0.3) - a - 0.3, h * 2.3 - 1.15) + 0.012 * float2(sin(TAU * (t + h)), cos(TAU * (t + k))); float R = 0.13 + 0.17 * k * k + 0.03; float2 q = rot(p - o, h * 6.28 + 0.03 * sin(TAU * (t + k))); float r = length(q), an = atan2(q.y, q.x); float notch = 0.18 * r / R; float d = max(r - R * (1 + 0.012 * sin(an * 9 + i)), notch * R - abs(an) * r * 0.9);
    c *= 1 - 0.55 * fill(length(p - o - float2(0.018, -0.03)) - R, 0.035); float3 g = ramp3(0.3 + 0.5 * h, 0x0f5a3a, 0x3f9a4a, 0x9cc455); float vein = ss(0.10, 0.0, abs(fract(an * 18 / TAU) - 0.5) * r / R * 0.5 + 0.02 * (1 - r / R)); g = g * (0.75 + 0.35 * r / R) + vein * lin(0xd5ee9a) * 0.10; g = mix(g, lin(0x8f3b46), ss(R * 0.90, R, r) * 0.55); g += 0.05 * ss(0.3, 0.9, dot(normalize(q + 1e-4), rot(float2(-0.6, 0.8), h * 6.28))) * ss(R * 0.4, R, r); c = mix(c, g, fill(d, 0.004)); }
  for (int f = 0; f < 4; f++) { float2 o = f == 0 ? float2(-0.95, 0.18) : f == 1 ? float2(0.78, -0.28) : f == 2 ? float2(1.75, 0.52) : float2(-2.05, -0.55); float R = f == 0 ? 0.36 : f == 1 ? 0.30 : 0.23; float2 q = p - o; float open = 1 + 0.025 * sin(TAU * t + f); c *= 1 - 0.5 * fill(length(q - float2(0.03, -0.05)) - R * 0.8, 0.12);
    for (int ring = 0; ring < 4; ring++) { int n = 9; for (int i = 0; i < n; i++) { float an = (i + ring * 0.5) / n * TAU + f; float2 k = rot(q, -an) ; float len = R * (1 - ring * 0.19) * open; float v; float d = leaf(k - float2(R * 0.04, 0), len, len * 0.25, v); float u = clamp(k.x / len, 0.0, 1.0); float3 pc = f % 2 ? mix(lin(0xffe9c8), lin(0xffffff), u) : mix(lin(0xffd9e6), lin(0xe8478f), pow(u, 1.5)); pc *= (0.62 + ring * 0.13) * (0.80 + 0.25 * ss(-1, 1, k.y / (len * 0.2))); float m = fill(d, 0.004); c = mix(c * (1 - 0.30 * fill(d - 0.012, 0.03) * (1 - m)), pc, m); } }
    float r = length(q); float st = 0.5 + 0.5 * sin(atan2(q.y, q.x) * 20); c = mix(c, mix(lin(0xffc21f), lin(0xff8a00), st), fill(r - R * 0.19, 0.008)); }
  return c;
}

/// Blossom against a clear sky; the wind takes a few.
static float3 bloom(float2 q, float R, float seed, float3 c) { float an0 = seed * 6.28; for (int i = 0; i < 5; i++) { float2 k = rot(q, -(an0 + i * TAU / 5)); float2 e = (k - float2(R * 0.56, 0)) / float2(R * 0.50, R * 0.40); float d = (length(e) - 1) * R * 0.4; d = max(d, -(length(k - float2(R * 1.09, 0)) - R * 0.13)); float u = length(k) / R; float3 pc = mix(lin(0xf07aa8), lin(0xfff0f5), ss(0.12, 0.75, u)) * (0.88 + 0.12 * sin(k.y / R * 14)) ; float m = fill(d, 0.004); c = mix(c * (1 - 0.18 * fill(d - 0.01, 0.02) * (1 - m)), pc * (0.92 + 0.14 * h11(seed * 9 + i)), m); }
  float r = length(q); for (int i = 0; i < 9; i++) { float2 s = rot(float2(R * 0.32, 0), i * TAU / 9 + seed); c = mix(c, lin(0xc23a6a), fill(seg(q, 0, s) - R * 0.012, 0.003)); c = mix(c, lin(0xffc83d), fill(length(q - s) - R * 0.045, 0.003)); } return mix(c, lin(0xa82a58), fill(r - R * 0.07, 0.004)); }
SCENE(hanami) {
  float3 c = mix(lin(0xbfe3f5), lin(0x4f9fd8), ss(-1, 1, p.y)); c = mix(c, float3(1), ss(0.5, 0.85, fbm(p * float2(0.7, 1.5) + 3, 5)) * 0.55);
  for (int i = 0; i < 40; i++) { float2 o = float2(h11(i + 1.0) * 2 * (a + 0.2) - a - 0.2, 0.55 + h11(i + 9.0) * 0.6 - 0.3 * abs(sin(i * 1.0))); float R = 0.10 + 0.12 * h11(i + 4.0); c = mix(c, mix(lin(0xf7b6cf), lin(0xffe6ee), h11(i + 6.0)), ss(R, R * 0.35, length(p - o)) * 0.55); }
  float sw = 0.02 * sin(TAU * t); float2 br[7] = { float2(-2.9, 0.62), float2(-1.9, 0.42), float2(-0.95, 0.50), float2(-0.1, 0.22), float2(0.8, 0.30), float2(1.55, 0.06), float2(2.3, 0.12) };
  for (int i = 0; i < 6; i++) { float2 A = br[i] + float2(0, sw * i * 0.35), B = br[i + 1] + float2(0, sw * (i + 1) * 0.35); float d = seg(p + 0.02 * (vn(p * 9) - 0.5), A, B) - mix(0.055, 0.016, i / 6.0); c = mix(c, lin(0x3a221c) * (0.7 + 0.9 * vn(p * float2(9, 40))), fill(d)); float2 tw = B + float2(0.42, (i % 2 ? 0.34 : -0.40)); d = seg(p + 0.02 * (vn(p * 9) - 0.5), B, tw) - 0.012; c = mix(c, lin(0x4a2c22), fill(d)); }
  for (int i = 0; i < 34; i++) { int j = i % 6; float u = h11(i * 1.3 + 2); float2 A = br[j], B = br[j + 1]; float2 o = i % 3 == 0 ? mix(B, B + float2(0.42, (j % 2 ? 0.34 : -0.40)), u) : mix(A, B, u); o += (h22(float2(i, 3)) - 0.5) * float2(0.16, 0.24) + float2(0, sw * j * 0.35); c = bloom(p - o, 0.13 + 0.075 * h11(i + 30.0), h11(i + 12.0) + 0.02 * sin(TAU * (t + u)), c); }
  for (int i = 0; i < 16; i++) { float h = h11(i + 40.0), k = h11(i + 50.0); float y = fract(h * 3 + t); float2 o = float2(k * 2 * (a + 0.6) - a - 0.2 - y * 0.7 + 0.07 * sin(TAU * (t * 2 + h)), 1.15 - y * 2.3); float2 q = rot(p - o, TAU * (t * (i % 2 ? 1 : -1) + h)); float sq = 0.35 + 0.65 * abs(sin(TAU * (t + k))); float d = (length(q / float2(0.034, 0.024 * sq)) - 1) * 0.024; c = mix(c, mix(lin(0xffdbe7), lin(0xf59abb), h), fill(d)); }
  return c;
}

/// Light coming down between old trees.
SCENE(cathedral_wood) {
  float2 sun = float2(0.35, 0.95); float3 c = mix(lin(0x1b3a2a), lin(0xe9f0a8), exp(-dot(p - sun, p - sun) * 0.62)); c *= 0.75 + 0.5 * fbm(p * 2.2 + 3, 5);
  for (int l = 0; l < 6; l++) { float z = l / 5.0, s = mix(4.2, 0.95, z); float2 q = float2(p.x * s + l * 5.3, p.y); float i = floor(q.x), f = fract(q.x) - 0.5; float h = h11(i + l * 7.0); float w = mix(0.10, 0.17, h); f += (h - 0.5) * 0.45 + 0.03 * sin(p.y * 2 + h * 9) - 0.0; float fl = exp(-(p.y + 1) * 3.2) * 0.10; float d = (abs(f) - w - fl) / s; float bark = fbm(float2((f / w) * 3 + i, p.y * 1.3 + l) * float2(2.2, 1), 4); float rim = ss(-w, w, f * sign(sun.x - p.x + 0.001)); float3 near = mix(lin(0x0d1a14), lin(0x4a4a2c), bark * 0.6 * rim + rim * 0.12); float3 far = mix(lin(0x86a878), lin(0xdfe8a0), exp(-dot(p - sun, p - sun))); float3 tc = mix(far * 0.75, near, pow(z, 0.55)); if (h > 0.18) c = mix(c, tc, fill(d, mix(0.012, 0.004, z)));
    float gy = mix(-0.42, -0.86, z) + 0.06 * fbm(float2(p.x * 2 + l * 3, 1), 3) ; float gd = p.y - gy - 0.05 * vn(float2(p.x * mix(40, 24, z) + l, 2)); float3 gc = mix(lin(0x7f9a58), lin(0x0c1f14), z * 0.95) * (0.8 + 0.6 * vn(p * float2(26, 60) + l)); c = mix(c, gc, fill(gd, 0.01));
    float2 r = p - sun; float an = atan2(r.x, -r.y); float ray = pow(vn(float2(an * 11 + l * 3, 0.5)), 2) * 1.2 + 0.5 * pow(vn(float2(an * 27 + l, 3)), 2); ray *= 0.75 + 0.25 * sin(TAU * t + l * 1.2 + an * 6); c += lin(0xf6f0a0) * ray * exp(-length(r) * 0.95) * ss(0.95, 0.5, abs(an)) * 0.13 * (1.3 - z); }
  for (int i = 0; i < 28; i++) { float h = h11(i + 3.0); float2 k = float2(h11(i + 7.0) * 2 * a - a + 0.07 * sin(TAU * (t + h)), h * 1.7 - 0.9 + 0.05 * cos(TAU * (t * (1 + i % 2) + h * 3))); c += lin(0xfff6b8) * 0.00007 / (dot(p - k, p - k) + 0.00006) * exp(-length(p - sun) * 0.6); }
  return c;
}

/// Every seed at the golden angle from the last.
SCENE(dahlia) {
  float2 q = p - float2(0.35, -0.05); float3 c = mix(lin(0x3c0f2e), lin(0x0f0716), ss(0.2, 2.2, length(q))); float br = 0.02 * sin(TAU * t);
  for (int i = 260; i >= 3; i--) { float f = i / 260.0, r = pow(f, 0.62) * (1.22 + br), an = i * 2.39996323 + 0.10 * sin(TAU * t) * (1 - f); float2 o = float2(cos(an), sin(an)) * r; float2 k = rot(q - o * 0.62, -an); float len = 0.10 + 0.34 * pow(f, 0.7), w = len * 0.30; if (abs(k.y) > w * 1.8 || k.x > len * 1.2 || k.x < -len * 0.7) continue;
    float u = (k.x + len * 0.35) / (len * 1.35); float half_ = w * pow(max(sin(PI * pow(clamp(u, 0.0, 1.0), 1.25)), 0.0), 0.75); float d = u < 0 || u > 1 ? 0.05 : abs(k.y) - half_; float m = fill(d, 0.004); float3 pc = ramp4(f * 0.8 + 0.22 * u, 0x7a0f3a, 0xe0356b, 0xff8a5c, 0xffe3a8); pc *= 0.38 + 0.75 * ss(-0.1, 1.0, u) - 0.28 * pow(abs(k.y) / max(half_, 1e-3), 2.0) * (k.y > 0 ? 1.0 : 0.3); pc += lin(0xfff0d0) * ss(0.86, 1.0, u) * 0.16; c = mix(c * (1 - 0.42 * fill(d - 0.014, 0.03) * (1 - m) * step(0, u) * step(u, 1.0)), pc, m); }
  return c * (1 - 0.25 * ss(0.8, 2.6, length(q)));
}

/// Grass and poppies when the wind goes over them.
SCENE(meadow) {
  float3 c = mix(lin(0xffd9a0), lin(0x6fa8d8), ss(-0.35, 1.0, p.y)); float2 su = p - float2(-1.15, 0.18); c += lin(0xfff0c0) * (exp(-dot(su, su) * 2.4) * 0.8 + fill(length(su) - 0.13, 0.01) * 1.2); c = mix(c, float3(1.0, 0.93, 0.86), ss(0.5, 0.8, fbm(p * float2(0.6, 2.4) + 8, 5)) * 0.45 * ss(-0.1, 0.4, p.y));
  for (int l = 0; l < 3; l++) { float d = p.y - (-0.12 - l * 0.12 + 0.20 * fbm(float2(p.x * (0.7 + l * 0.3) + l * 7, 1), 4)); c = mix(c, mix(lin(0x9db98a), lin(0x4f8a45), l / 2.0) * (0.85 + 0.3 * vn(p * float2(30, 50))), fill(d, 0.006)); }
  for (int l = 0; l < 7; l++) { float z = l / 6.0, s = mix(38, 9, z), base = mix(-0.42, -1.18, z), ht = mix(0.16, 0.86, z); float x0 = p.x * s + l * 11.3; for (int k = -2; k <= 2; k++) { float i = floor(x0) + k, h = h11(i * 1.3 + l * 9), hh = ht * (0.55 + 0.65 * h); float u = (p.y - base) / hh; if (u < 0 || u > 1.12) continue; float wx = (i + 0.5 + (h11(i + 4) - 0.5) * 0.9 - l * 11.3) / s; float gust = sin(TAU * t - wx * 2.2 + l * 0.4) * 0.6 + sin(TAU * t * 2 - wx * 5 + h * 4) * 0.22; float bend = (0.24 * gust + (h - 0.5) * 0.7 + 0.12) * hh * u * u; float d = abs(p.x - wx - bend) - mix(0.006, 0.020, z) * (1 - u * 0.85); 
      float3 g = mix(mix(lin(0x7fa84f), lin(0x1f4a22), z), lin(0xd9e27a), u * u * 0.65) * (0.7 + 0.5 * h); bool fl = h11(i * 2.7 + l) > (l > 4 ? 0.70 : 0.84); if (u < 1) c = mix(c, fl ? g * 0.8 : g, fill(d, 0.003)); if (fl) { float2 o = float2(wx + (0.24 * gust + (h - 0.5) * 0.7 + 0.12) * hh, base + hh); float2 q = p - o; float R = mix(0.018, 0.085, z); float e = length(q * float2(0.85, 1.25)) - R * (1 + 0.10 * sin(atan2(q.y, q.x) * 5 + h * 9)); float3 fc = h11(i + 77) > 0.25 ? mix(lin(0xff3a24), lin(0xb0121a), ss(0.3, -0.6, q.y / R)) : lin(0x8f7bff); fc *= 0.85 + 0.35 * vn(q / R * 4 + i); c = mix(c, fc, fill(e, 0.004)); c = mix(c, lin(0x1a0d14), fill(length(q - float2(0, R * 0.1)) - R * 0.24, 0.005) * step(0.25, h11(i + 77))); } } }
  return c;
}
