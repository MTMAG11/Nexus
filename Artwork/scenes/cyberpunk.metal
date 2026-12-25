// Cyberpunk
static float glyph(float2 q, float seed) { float2 i = floor(q * float2(5, 7)); if (i.x < 0 || i.x > 4 || i.y < 0 || i.y > 6) return 0; float m = min(i.x, 4 - i.x); return step(0.45, h21(float2(m, i.y) + seed * 3.7)); }      // made-up signs, never letters
static float signs(float2 q, float n, float seed) { float k = floor(q.y * n); float2 c = float2(q.x, fract(q.y * n)); return q.y < 0 || q.y > 1 || q.x < 0 || q.x > 1 ? 0 : glyph((c - 0.12) / 0.76, k + seed); }

/// Down a street in the rain: walls full of windows and signs, and all of it again in the wet road.
static float3 street(float3 o, float3 d, float t, thread float &z) {
  float3 c = 0; float tw = 1e9; float side = d.x > 0 ? 1.0 : -1.0; tw = (side * 1.55 - o.x) / d.x; z = tw; float3 x = o + d * tw;
  if (tw > 60 || abs(d.x) < 1e-4) { z = 60; return mix(lin(0x1c0c3a), lin(0xe0408f), ss(0.42, -0.02, d.y)) * 0.42; }
  float b = floor(x.z / 3.1), bz = fract(x.z / 3.1), hb = 2.2 + 5.5 * h11(b * 2.3 + side * 9); float fog = exp(-tw * 0.05); float3 haze = mix(lin(0x1c0c3a), lin(0xe0408f), ss(0.42, -0.02, d.y)) * 0.42;
  if (x.y > hb) return haze;
  float2 w = float2(x.z * 3.1, x.y * 2.6), wi = floor(w), wf = fract(w); float on = step(0.80, h21(wi + side * 31)) * step(1.0, wi.y), pane = ss(0.12, 0.17, wf.x) * ss(0.88, 0.83, wf.x) * ss(0.2, 0.25, wf.y) * ss(0.85, 0.8, wf.y);
  float3 wc = mix(lin(0x2fd8ff), lin(0xffa04a), step(0.45, h21(wi + 4))); if (h21(wi + 8) > 0.82) wc = lin(0xff3fa8); float fl = h21(wi + 2) > 0.93 ? 0.5 + 0.5 * step(0.3, fract(t * 6 + h21(wi))) : 1;
  c = lin(0x141028) * (0.35 + 0.4 * fbm(x.zy * 2, 4)) + wc * pane * on * fl * (0.16 + 0.34 * h21(wi + 5)) * (0.55 + 0.45 * step(0.06, abs(wf.x - 0.5))) + lin(0x1f1a40) * pane * (1 - on) * 0.5; c *= 0.7 + 0.3 * ss(0.02, 0.05, bz);
  { float s = h11(b * 5.1 + side * 3); float zc = 0.20 + s * 0.25, yb = 0.80 + 0.7 * h11(s * 91); float2 q = float2((bz - zc) / 0.26, (x.y - yb) / 1.7); float3 sc = pal(s * 3.1, 0.55, 0.5, 1, float3(0.0, 0.35, 0.62)); sc = mix(sc, lin(0xff2f7d), step(0.6, h11(s * 17)));
    float pulse = 0.82 + 0.18 * sin(TAU * (t * (1 + floor(s * 3)) + s)); float g = signs(q, 3, floor(s * 50)); c += sc * g * 3.2 * pulse; float fr = box(q - 0.5, float2(0.56, 0.54)); c += sc * (exp(-abs(fr) * 26) * 1.6 + exp(-max(fr, 0.0) * 3.2) * 0.32) * pulse; }
  return mix(haze, c, fog);
}
SCENE(neon_alley) {
  float3 o = float3(0.12, 0.92, 0), d = normalize(float3(p.x * 0.80, p.y * 0.80 + 0.10, 1)); o.z = 1.9; float z; float3 c;
  if (d.y < 0) { float g = -o.y / d.y; float3 x = o + d * g; if (abs(x.x) > 1.55) c = street(o, d, t, z); else {
      float pud = ss(0.42, 0.62, fbm(x.xz * float2(1.5, 0.9), 4)); float rip = 0; for (int k = 0; k < 3; k++) { float2 q = x.xz * (3.2 + k) + k * 9.1, i = floor(q); float ph = fract(t * (2 + k) + h21(i)); float l = length(fract(q) - 0.5 - (h22(i) - 0.5) * 0.4); rip += sin((l - ph * 0.5) * 46) * exp(-abs(l - ph * 0.5) * 22) * (1 - ph); }
      float2 nn = (float2(vn(x.xz * 7), vn(x.xz * 7 + 9)) - 0.5) * mix(0.10, 0.012, pud) + rip * 0.012 * pud; float3 r = normalize(float3(d.x + nn.x, -d.y, d.z + nn.y)); float3 k = 0; for (int j = 0; j < 5; j++) { float3 rr = r; rr.y *= 1 + (j - 2) * 0.10 * (1.2 - pud); k += street(float3(x.x, 0, x.z), normalize(rr), t, z); } k /= 5;
      float fr = 0.22 + 0.78 * pow(1 + d.y, 5); c = lin(0x0a0714) + k * fr * mix(0.55, 1.35, pud); c = mix(c, lin(0xe0408f) * 0.26, 1 - exp(-g * 0.045)); } }
  else c = street(o, d, t, z);
  float rain = 0; for (int k = 0; k < 4; k++) { float s = 9 + k * 7; float2 q = float2(p.x + p.y * 0.07, p.y) * float2(s, s * 0.11); q.y += t * (3 + k) + h11(floor(q.x) + k) * 9; float2 f = fract(q); rain += step(0.86, h21(float2(floor(q.x), fmod(floor(q.y) + 60.0 * (3 + k), 3.0 + k)) + k * 3)) * ss(0.5, 0.46, abs(f.x - 0.5) + 0.42) * ss(0, 0.2, f.y) * ss(0.6, 0.3, f.y) / (1 + k * 0.5); }
  c += rain * lin(0xb9c8ff) * 0.20; float2 w = p - float2(0.02, -0.12); c += lin(0xff5fa8) * exp(-dot(w, w) * 7) * 0.24; return c;
}

/// Traffic in the air between towers, on four levels.
SCENE(sky_lanes) {
  float3 top = lin(0x0b1036), mid = lin(0x5a2a8c), low = lin(0xff7a6a); float3 c = mix(mix(low, mid, ss(-0.9, 0.05, p.y)), top, ss(0.0, 1.0, p.y)); float2 m = p - float2(0.85, 0.28); c += lin(0xffb0a0) * exp(-dot(m, m) * 3.5) * 0.35; c = mix(c, lin(0xffd2b8) * (1 - 0.25 * step(0.6, fract((m.y + 0.36) * 11)) * step(m.y, 0.0)), fill(length(m) - 0.36, 0.005) * 0.85);
  for (int l = 0; l < 6; l++) { float z = l / 5.0, s = mix(7.5, 1.7, z), sh = l * 13.7; float2 q = float2(p.x * s + sh, p.y); float i = floor(q.x), f = fract(q.x); float h = mix(0.42, -0.62, pow(z, 1.3)) + (h11(i + sh) - 0.5) * mix(0.75, 0.95, z); float wd = 0.36 + 0.12 * h11(i + 3 + sh); float dx = abs(f - 0.5) - wd, st = h11(i + 6 + sh);
    float d = max(dx / s, p.y - h); if (st > 0.45) d = min(d, max((abs(f - 0.5) - wd * 0.55) / s, p.y - h - 0.12)); if (st > 0.7) d = min(d, max((abs(f - 0.5) - 0.012) / s, p.y - h - 0.34)); float3 hz = mix(low, mid, ss(-0.9, 0.1, p.y)); float3 b = mix(hz * 0.8, lin(0x0a0820), pow(z, 0.55));
    float2 w = float2((f - 0.5) * s * 0 + q.x * mix(9, 11, z), p.y * mix(46, 17, z)), wi = floor(w), wf = fract(w); float on = step(0.66, h21(wi + sh)) * ss(0.15, 0.25, wf.x) * ss(0.85, 0.75, wf.x) * ss(0.25, 0.35, wf.y) * ss(0.8, 0.7, wf.y) * step(d, -0.012 / s);
    b += on * mix(lin(0x48e0ff), lin(0xffb36b), step(0.5, h21(wi + 9))) * mix(0.35, 1.1, z) * (h21(wi + 1) > 0.95 ? 0.4 + 0.6 * step(0.5, fract(t * 4)) : 1.0); b += lin(0xff3f9e) * exp(-abs(dx) * 60) * step(0.75, h11(i + 8 + sh)) * step(d, 0) * 1.1 * z; c = mix(c, b, fill(d, 0.003));
    if (l > 0 && l < 5) { float dir = l % 2 ? 1 : -1; for (int k = 0; k < 2; k++) { float y = 0.50 - l * 0.21 + k * 0.07 + 0.03 * sin(p.x * 1.3 + l); float u = p.x * mix(2.2, 0.9, z) * dir - t * (k + 1) * 1.0 + l * 0.37; float n = 3; float ii = floor(u * n), ff = fract(u * n); ii = fmod(ii + 60.0, n);      // three cars in every stretch, so a stretch is a loop
        float x = (ff - 0.5 - 0.0 * ii) / n / mix(2.2, 0.9, z); float dy = p.y - y; float sz = mix(0.004, 0.012, z); float body = exp(-(x * x / (sz * sz * 9) + dy * dy / (sz * sz))); float tail = ss(-0.34, 0, x) * step(x, 0) * exp(-dy * dy / (sz * sz * 0.35)); float3 cc = k ? lin(0xff4f6e) : lin(0x7fe9ff); c += cc * (body * 2.6 + tail * 0.75) * mix(0.5, 1, z); } } }
  return c;
}

/// A turning figure of light over its projector.
SCENE(hologram) {
  float3 c = lin(0x05060f) + lin(0x0d2a4a) * exp(-dot(p * float2(0.5, 0.9), p * float2(0.5, 0.9)) * 1.4); float2 gp = p; if (p.y < -0.42) { float z = 0.34 / (-p.y - 0.36); float2 g = float2(p.x * z * 2.2, z * 2.2); float gr = ss(0.05, 0, abs(fract(g.x) - 0.5) - 0.0) + ss(0.05, 0, abs(fract(g.y + t) - 0.5)); c += lin(0x1fb8ff) * gr * 0.20 * exp(-z * 0.32); }
  float gl = step(0.97, h11(floor(t * 20) + floor(p.y * 14))) * 0.05; gp.x += gl; float3 o = float3(0, 0, -4.4), d = normalize(float3(gp.x, gp.y - 0.12, 2.35)); float3 acc = 0; float turn = TAU * t;
  for (int k = 0; k < 4; k++) { float R = 1.10 - k * 0.20; float3 n = float3(0, 1, 0); n.xy = rot(n.xy, 0.35 + k * 0.7 + (k % 2 ? turn : 0)); n.yz = rot(n.yz, 0.45 + k * 0.9 + (k % 2 ? 0 : turn)); n.xz = rot(n.xz, (k % 2 ? -1 : 1) * turn); float3 e1 = normalize(cross(n, float3(0.3, 0.2, 0.9))), e2 = cross(n, e1);
    float3 col = k % 2 ? lin(0xff4fd8) : lin(0x25d4ff); for (int m = 0; m < 180; m++) { float an = m / 180.0 * TAU; float3 x = (e1 * cos(an) + e2 * sin(an)) * R; float3 q = x - o; float z = dot(q, d); float l = length(q - d * z); bool dash = m % 6 < 4; acc += col * (dash ? 1.0 : 0.25) * exp(-l * l * 5200) * mix(1.3, 0.55, ss(3.4, 5.4, z)) * 0.9 + col * exp(-l * 24) * 0.0045; } }
  { float b = dot(o, d), q = b * b - dot(o, o) + 0.105; if (q > 0) for (int s = -1; s < 2; s += 2) { float3 x = o + d * (-b + s * sqrt(q)); x.xz = rot(x.xz, -turn); float3 g = normalize(x) * 0.324; float la = asin(g.y / 0.324) * 5 / PI * 2, lo = atan2(g.z, g.x) * 16 / TAU; float ln = ss(0.10, 0.02, abs(fract(la) - 0.5)) + ss(0.09, 0.02, abs(fract(lo) - 0.5)); acc += lin(0xbdf6ff) * (ln * 0.8 + 0.10 + 1.0 * pow(1 - sqrt(q) / 0.324, 3)) * (s < 0 ? 1.0 : 0.3); } }
  acc *= 0.72 + 0.28 * sin(p.y * 260 + t * TAU * 6); c += acc * 1.5; float2 b = p - float2(0, -0.80); c += lin(0x39d0ff) * exp(-abs(length(b * float2(0.55, 2.6)) - 0.42) * 42) * 1.8 + lin(0x39d0ff) * exp(-abs(length(b * float2(0.55, 2.6)) - 0.30) * 60) * 0.8;
  float cone = ss(0.62, 0.0, abs(p.x) - (p.y + 0.8) * 0.55) * ss(-0.82, -0.6, p.y) * ss(0.9, -0.6, p.y); c += lin(0x1fa8ff) * cone * 0.10 * (0.8 + 0.4 * vn(float2(p.x * 9, p.y * 3 - t * 0))); for (int i = 0; i < 26; i++) { float h = h11(i + 4.0), y = fract(h * 5 + t * (1 + i % 2)); float2 s = float2((h11(i + 8.0) - 0.5) * (0.6 + y * 1.6), -0.8 + y * 1.5); c += lin(0x7fe6ff) * 0.00006 / (dot(p - s, p - s) + 0.00004) * (1 - y); }
  return c;
}

/// Between the racks of a machine that never sleeps.
SCENE(data_core) {
  float3 o = float3(0, 0, t * 1.0), d = normalize(float3(p.x * 0.8, p.y * 0.8, 1)); d.xy = rot(d.xy, 0.10 * sin(TAU * t)); float3 c = 0; float T = 1;
  for (int b = 0; b < 3; b++) { float tx = (sign(d.x) * 1.25 - o.x) / d.x, ty = (sign(d.y) * 0.72 - o.y) / d.y; bool wall = tx < ty; float z = min(tx, ty); float3 x = o + d * z; float fog = exp(-z * 0.13) * T; float2 u = wall ? float2(x.z, x.y) : float2(x.z, x.x); float3 e = 0;
    if (wall) { float2 g = u * float2(2, 9), i = floor(g), f = fract(g); i.x = fmod(i.x, 2); float bx = ss(0.04, 0.08, f.x) * ss(0.96, 0.92, f.x) * ss(0.1, 0.2, f.y) * ss(0.9, 0.8, f.y); e = lin(0x0d1a2c) * (0.6 + bx * 0.9); float2 lg = float2(f.x * 12, f.y * 3), li = floor(lg), lf = fract(lg) - 0.5; float h = h21(i * 7 + li + 3); float blink = step(0.35, fract(t * (1 + floor(h * 4)) + h * 7)); float led = step(0.62, h) * exp(-dot(lf, lf) * 16) * step(li.y, 1.5) * step(0.5, li.y); e += led * blink * mix(lin(0x20e6c0), lin(0xff4fa0), step(0.90, h21(li + i))) * 3.4 * bx;
      float bar = ss(0.03, 0.0, abs(f.x - 0.02)); e += lin(0x2f7dff) * bar * 1.3; float pulse = exp(-pow(fract(u.x * 0.5 - t * 1.0 + floor(u.y * 9) * 0.21) - 0.5, 2) * 200) * ss(0.10, 0.04, f.y); e += lin(0x5ff0ff) * pulse * 3; }
    else { float ln = exp(-abs(abs(u.y) - 0.42) * 34); e = lin(0x0a1120) + ln * lin(d.y > 0 ? 0xb9d4ff : 0x7a3dff) * (d.y > 0 ? 2.6 : 1.5) * (0.6 + 0.4 * step(0.12, fract(u.x))); float2 g = u * 2; e += lin(0x2b4a7d) * (ss(0.03, 0, abs(fract(g.x) - 0.5) - 0.0) + ss(0.03, 0, abs(fract(g.y) - 0.5))) * 0.35; }
    c += e * fog; if (wall || d.y > 0) break; T *= 0.42; o = x + float3(0, 0.001, 0); d.y = -d.y; d = normalize(d + float3((vn(x.xz * 14) - 0.5) * 0.03, 0, 0)); }
  c += lin(0x3f7dff) * exp(-dot(p, p) * 3.6) * 0.75; return c;
}

/// A city through a window it has rained on.
static float3 bokeh(float2 p, float t) { float3 c = mix(lin(0x0a0a20), lin(0x3a1454), ss(0.9, -0.8, p.y)); for (int i = 0; i < 34; i++) { float h = h11(i + 1.0); float2 s = float2(h11(i * 3.1 + 2) * 5.6 - 2.8, -0.75 + pow(h11(i * 5.3 + 4), 1.6) * 1.25); float r = 0.07 + 0.14 * h11(i + 20.0), d = length(p - s); float3 k = i % 4 == 0 ? lin(0xff2f86) : i % 4 == 1 ? lin(0x24c8ff) : i % 4 == 2 ? lin(0xffa040) : lin(0x8a5bff); float pu = 0.8 + 0.2 * sin(TAU * (t * (1 + i % 3) + h)); c += k * (ss(r, r - 0.022, d) * (0.45 + 0.55 * ss(r * 0.55, r, d)) + exp(-d * 5) * 0.10) * 0.95 * pu; } return c; }
SCENE(wet_glass) {
  float2 off = 0; float edge = 0, wet = 0; for (int k = 0; k < 3; k++) { float s = 2.6 + k * 2.1; float2 q = float2(p.x * s * 1.5 + k * 5.3, p.y * s * 0.42), i = floor(q); float col = i.x, spd = 1 + floor(h11(col + k * 7) * 2); q.y += t * spd + h11(col * 3.3 + k) * 5; i = floor(q); float2 f = fract(q) - 0.5; float n = h21(float2(col, k)); if (h21(float2(col, k + 3)) < 0.45) continue;
      float wob = sin(p.y * 7 + n * 40) * 0.12; float2 g = float2((f.x - (n - 0.5) * 0.4 - wob) / 1.5, (f.y + 0.24) / 0.42); float d = length(g * float2(1, g.y > 0 ? 0.75 : 1.1)); float drop = ss(0.115, 0.095, d); float tr = ss(0.055, 0.02, abs(g.x)) * ss(0.0, 0.1, g.y) * ss(1.7, 0.2, g.y); off += (drop * g * 5.2 + tr * float2(g.x * 5, 0)) * 0.36; wet = max(wet, max(drop, tr * 0.7)); edge += drop * pow(clamp(dot(normalize(g + 1e-4), normalize(float2(-0.5, 0.8))), 0.0, 1.0), 6) * ss(0.05, 0.1, d); }
  for (int k = 0; k < 2; k++) { float2 q = p * (11 + k * 9), i = floor(q), f = fract(q) - 0.5 - (h22(i + k) - 0.5) * 0.5; float r = 0.10 + 0.24 * h21(i + 9), d = length(f); float m = step(0.45, h21(i + 4)) * ss(r, r - 0.06, d) * (1 - wet); off += m * f * 1.5; wet = max(wet, m * 0.9); edge += m * ss(r * 0.4, r, d) * ss(0.0, 0.3, f.y) * 0.5; }
  float3 c = mix(bokeh(p, t) * 0.82 + lin(0x8f9fd0) * 0.035, bokeh(p * 1.02 - off * 1.5, t) * 1.45, wet); return c + edge * float3(0.7, 0.8, 1.0) * 0.55;
}

/// The tower that carries every message, above the smog.
SCENE(signal_tower) {
  float3 c = mix(lin(0x12b0a8), lin(0x07122e), ss(-0.7, 0.75, p.y)) * 0.85 + stars(p, 12, t) * ss(0.1, 0.9, p.y) * 0.7; float2 q = p - float2(0.45, 0); float3 g = lin(0x5dfff0);
  for (int k = 0; k < 4; k++) { float ph = fract(t + k * 0.25); float r = ph * 2.4; float d = abs(length((q - float2(0, 0.52)) * float2(1, 1.25)) - r); c += g * (exp(-d * 60) * 0.65 + exp(-d * 9) * 0.10) * pow(1 - ph, 1.6); }
  for (int l = 0; l < 3; l++) { float z = l / 2.0; float2 u = float2(p.x * mix(6, 2.6, z) + l * 9.1, 0); float h = mix(-0.28, -0.72, z) + 0.42 * h11(floor(u.x)) * mix(0.8, 1.1, z); float d = p.y - h; float2 w = float2(p.x * mix(60, 30, z), p.y * mix(44, 24, z)); float3 b = mix(lin(0x0f6f78), lin(0x030818), 0.35 + z * 0.65); b += step(0.80, h21(floor(w) + l)) * ss(0.2, 0.3, fract(w.x)) * ss(0.2, 0.3, fract(w.y)) * mix(lin(0xffd27a), lin(0xff5fa0), step(0.7, h21(floor(w) + 5))) * mix(0.3, 0.9, z); c = mix(c, b, fill(d, 0.003));
    float fog = fbm(float2(p.x * 1.3 + l * 4 , p.y * 3 + l), 5) ; float dr = 0.5 + 0.5 * sin(TAU * t + p.x * 2 + l); c += lin(0x22d0c8) * fog * ss(0.30, 0.0, abs(p.y - h + 0.02)) * 0.42 * (0.75 + 0.25 * dr); }
  float wd = mix(0.17, 0.012, pow(clamp((q.y + 1) / 1.52, 0.0, 1.0), 0.6)); float tower = 1e9; float e = abs(abs(q.x) - wd); tower = min(tower, e - 0.007); float st = fract((q.y + 1) * 7 / (1.2 + 0 * q.y)); float2 cell = float2(q.x / wd, st); tower = min(tower, max(min(abs(cell.x - (cell.y * 2 - 1)), abs(cell.x + (cell.y * 2 - 1))) * wd - 0.0045, abs(q.x) - wd)); tower = max(tower, q.y - 0.52); tower = min(tower, max(abs(q.x) - 0.0045, q.y - 0.80));
  for (int k = 0; k < 3; k++) tower = min(tower, rbox(q - float2(0, 0.12 + k * 0.17), float2(0.085 - k * 0.018, 0.012), 0.004)); c = mix(c, lin(0x02040c), fill(tower, 0.003)); float bl = pow(0.5 + 0.5 * cos(TAU * t * 2), 6); for (int k = 0; k < 3; k++) { float2 s = q - float2(0, 0.80 - k * 0.34); float l = dot(s, s); c += lin(0xff2f4f) * bl * (0.0006 / (l + 0.0001) * 0.5 + exp(-l * 60) * 0.35); }
  return c;
}
