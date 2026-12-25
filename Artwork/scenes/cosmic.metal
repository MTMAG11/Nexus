// Cosmic
static float3 nebula(float3 d, float t) { float n = fbm3(d * 2.4 + 3, 6), m = fbm3(d * 5 + 9 + n * 2, 5); return pow(n, 3) * (lin(0x5b3bd6) * 1.6 + lin(0xff5fa2) * m * 1.4) + pow(m * n, 3) * lin(0x39c5ff) * 6; }

/// Light bent round a black hole: rays are walked through its pull and gather the disc each time they cross it.
SCENE(event_horizon) {
  float3 o = float3(0, 0.62, -7.2), d = normalize(float3(p.x * 0.52 + 0.02, p.y * 0.52 - 0.085, 1)); d.xy = rot(d.xy, 0.16); o.xy = rot(o.xy, 0.16);
  float3 v = d, x = o, c = 0; float h2 = dot(cross(x, v), cross(x, v)), T = 1; bool in = false;
  for (int i = 0; i < 420; i++) {
    float r2 = dot(x, x), r = sqrt(r2), s = 0.055 * clamp(r * 0.55, 0.35, 2.0); if (r < 0.98) { in = true; break; } if (r > 16) break;
    v += -1.5 * h2 * x / (r2 * r2 * r) * s; float3 y = x + v * s;
    if (x.y * y.y < 0) { float3 q = mix(x, y, x.y / (x.y - y.y)); float R = length(q.xz); if (R > 2.3 && R < 6.6) {
      float ang = atan2(q.z, q.x), turn = t * TAU, f = (R - 2.3) / 4.3; float2 k = float2(cos(ang - turn), sin(ang - turn));      // the whole disc goes round once
      float n = fbm3(float3(k * 2.2, R * 3.2), 5) * 0.75 + 0.5 * vn(float2(R * 13, 2.7)); float dens = ss(0, 0.06, f) * pow(1 - f, 1.5) * (0.25 + 1.6 * n * n);
      float dop = 1 + 0.45 * dot(normalize(float3(-q.z, 0, q.x)), normalize(-v)); float3 e = mix(lin(0xfff0d0), lin(0xff7a1f), ss(0, 0.42, f)); e = mix(e, lin(0xa01808), ss(0.38, 1, f));
      c += T * e * dens * pow(dop, 2.4) * 2.4; T *= 1 - min(dens * 0.62, 0.9); } }
    x = y;
  }
  if (!in) { float3 k = normalize(v); c += T * (stars(float2(atan2(k.x, k.z), k.y) * 1.0, 34, t, 0.94) + nebula(k, t) * 0.35); }
  return c;
}

/// A banded giant with its rings, lit from the left; the rings and the planet throw shadows on each other.
SCENE(ringed_giant) {
  float3 o = float3(0, 0, -6), d = normalize(float3(p.x - 0.35, p.y, 3.0)), L = normalize(float3(-0.8, 0.35, -0.62)), n0 = normalize(float3(0.32, 0.94, -0.30)), c = stars(p, 13, t) + pow(fbm(p * 1.2 + 4, 6), 5) * lin(0x3d5bff) * 1.1 + pow(fbm(p * 1.5 + 9, 6), 5) * lin(0xc04cff) * 0.8;
  float b = dot(o, d), q = b * b - dot(o, o) + 1; float hit = q > 0 ? -b - sqrt(q) : 1e9;
  float tr = -dot(o, n0) / dot(d, n0); float3 r = o + d * tr; float R = length(r);
  float dens = ss(1.28, 1.34, R) * ss(2.35, 2.28, R) * (0.35 + 0.65 * vn(float2(R * 26, 1))) * (0.55 + 0.45 * vn(float2(R * 90, 5))) * (1 - 0.92 * ss(1.86, 1.88, R) * ss(1.96, 1.94, R));
  if (hit < 1e8) { float3 x = o + d * hit, n = x; float lat = dot(n, n0); float3 e1 = normalize(cross(n0, float3(0, 0, 1))), e2 = cross(n0, e1); float lon = atan2(dot(n, e2), dot(n, e1)) - t * TAU;
    float w = fbm3(float3(cos(lon) * 1.6, sin(lon) * 1.6, lat * 7), 5); float bnd = lat * 5.5 + (w - 0.5) * 1.1; float3 col = ramp4(vn(float2(bnd * 1.6, 3)), 0x8a5a3c, 0xe8c9a0, 0xc98d62, 0xf6e6cf); col = mix(col, lin(0xb5533a), ss(0.62, 0.72, vn(float2(bnd * 3, 9))) * 0.6);
    float dl = max(dot(n, L), 0.0); float ts = -dot(x, n0) / dot(L, n0); float rs = length(x + L * ts); float sh = ts > 0 ? 1 - 0.75 * ss(1.28, 1.34, rs) * ss(2.35, 2.28, rs) * (0.35 + 0.65 * vn(float2(rs * 26, 1))) : 1;
    c = col * (dl * sh * 1.7 + 0.012) + lin(0xffb27a) * pow(1 - max(dot(n, -d), 0.0), 4) * dl * 1.2; }
  else { float nr = -b, dd = length(o + d * nr); c += lin(0xffa86b) * exp(-(dd - 1) * 16) * ss(-0.4, 0.8, dot(normalize(o + d * nr), L)) * 0.7; }
  if (tr > 0 && tr < hit && dens > 0) { float bs = dot(r, L), qs = bs * bs - dot(r, r) + 1; float sh = qs > 0 && bs < 0 ? 0.05 : 1; float3 rc = mix(lin(0xe9d3b4), lin(0xa98a75), vn(float2(R * 14, 2))) * sh * 1.05; c = mix(c, rc, dens * 0.93); }
  return c;
}

/// A spiral of a hundred thousand suns, turning a little.
SCENE(spiral) {
  float2 q = rot(p - float2(0.15, 0.02), -0.42); q.y *= 2.05; float r = length(q), an = atan2(q.y, q.x), w = log(r + 0.05) * 3.1; float3 c = stars(p, 15, t) * 0.8;
  float turn = t * PI; float arm = 0.5 + 0.5 * cos(2 * (an - w) + 2 * turn), arm2 = 0.5 + 0.5 * cos(2 * (an - w) + 2 * turn - 0.7);      // two arms: half a turn is a whole one
  float dust = fbm(rot(q, -w * 0.5) * 5 + 3, 6), f = exp(-r * 1.55); float3 blue = lin(0x7fa6ff), pink = lin(0xff6fae), gold = lin(0xffd9a0);
  c += blue * pow(arm, 2.6) * f * (0.4 + dust * 1.7) * 1.5 + pink * pow(arm2, 10) * f * ss(0.45, 0.8, dust) * 2.6 + gold * exp(-r * 5.2) * 3.2 + gold * exp(-r * r * 90) * 3;
  c *= 1 - 0.72 * pow(arm2, 3) * ss(0.42, 0.7, fbm(q * 7 + 8, 5)) * ss(0.12, 0.4, r) * ss(1.7, 0.6, r);
  float2 g = q * 46, i = floor(g); float s = h21(i); c += (s > 0.86 ? 1.0 : 0.0) * exp(-dot(fract(g) - 0.5, fract(g) - 0.5) * 26) * f * (0.4 + arm) * mix(blue, gold, h21(i + 5)) * 3 * (0.7 + 0.3 * sin(TAU * (t * 2 + s * 40)));
  return c;
}

/// Curtains of gas with young stars in them.
SCENE(star_nursery) {
  float3 c = 0; float T = 1; float2 w = float2(cos(TAU * t), sin(TAU * t)) * 0.10;
  for (int i = 0; i < 26; i++) { float z = i / 26.0; float2 q = p * (1.05 + z * 0.8) + w * (1 - z) * 0.6; float n = fbm3(float3(q * 1.35, z * 1.9 + 2), 6), m = fbm3(float3(q * 2.8 + n * 1.6 + 5, z * 3), 5);
    float d = ss(0.47, 0.80, n * 0.72 + m * 0.42 - 0.10 * abs(p.y)); float3 e = mix(lin(0x1d6fb8), lin(0xff7a4d), ss(-0.7, 0.9, q.x * 0.55 + (m - 0.5) * 2.4)); e = mix(e, lin(0xffd9b0), pow(d, 3)); c += T * e * d * 0.42; T *= 1 - d * 0.30; }
  c += stars(p + 3, 11, t, 0.88) * (0.35 + T) * 1.6;
  for (int i = 0; i < 6; i++) { float2 s = float2(h11(i + 1.0) * 4.2 - 2.1, h11(i + 7.0) * 1.5 - 0.75), q = p - s; float l = length(q), k = 0.8 + 0.2 * sin(TAU * (t + h11(i + 3.0))); c += lin(0xcfe4ff) * k * (0.0022 / (l * l + 0.0006) * 0.32 + 0.0016 / (abs(q.x) + 0.004) * exp(-abs(q.y) * 60) * exp(-abs(q.x) * 7) + 0.0016 / (abs(q.y) + 0.004) * exp(-abs(q.x) * 60) * exp(-abs(q.y) * 7)); }
  return c;
}

/// The moment the sun is covered.
SCENE(totality) {
  float2 q = p - float2(0, 0.05); float r = length(q), an = atan2(q.y, q.x); float2 k = float2(cos(an), sin(an)); float3 c = stars(p, 14, t) * ss(0.7, 1.8, r) * 0.8 + mix(lin(0x070a18), lin(0x1a2a55), ss(1, -1, p.y)) * 0.5;
  float ray = fbm3(float3(k * 3.4, r * 0.55 - 3), 5), fine = fbm3(float3(k * 15, r * 0.9 + cos(TAU * t) * 0.12), 4); float R = 0.52, e = max(r - R, 0.0);
  float cor = exp(-e * 4.6) * (0.35 + 1.4 * pow(ray, 1.6)) + exp(-e * 1.75) * 0.55 * pow(ray * (0.55 + fine), 2.0) * 2.2; c += mix(lin(0xfff6e6), lin(0x9dc0ff), ss(0, 0.9, e)) * cor * 1.7;
  c += lin(0xff4a63) * exp(-e * 60) * pow(fbm3(float3(k * 5, 2 + sin(TAU * t) * 0.06), 4), 3) * 9; float disc = fill(r - R, 0.006); c = mix(c, lin(0x04050a) + lin(0x2a3550) * fbm(q * 5, 4) * 0.02, disc);
  float2 g = q - float2(0.367, 0.367); float gl = 0.75 + 0.25 * sin(TAU * t); c += lin(0xffffff) * gl * (0.006 / (dot(g, g) + 0.0016) * exp(-dot(g, g) * 9) + 0.004 / (abs(rot(g, 0.785).y) + 0.006) * exp(-length(g) * 4.5)); return c;
}

/// Dawn on an icy moon, with the planet it circles.
static float ice(float2 q, int o) { float h = 0, k = 1, w = 0; for (int i = 0; i < o; i++) { float n = 1 - abs(2 * vn(q) - 1); h += n * n * k; w += k; k *= 0.46; q = rot(q, 0.7) * 2.1 + 5.2; } return h / w; }
static float iceH(float2 q, int o) { return ice(q * 0.55, o) * 1.9 * ss(0.3, 5.0, q.y) + ice(q * 0.55 + 30, 3) * 0.22; }
SCENE(ice_moon) {
  float3 L = normalize(float3(0.85, 0.30, 0.12)), sky = mix(lin(0x050d22), lin(0x2f6fb8), pow(ss(0.9, -0.35, p.y), 2.0)), c = sky + stars(p, 13, t) * ss(-0.1, 0.6, p.y) * 0.9;
  float2 q = p - float2(-0.62, 0.40); float r = length(q); float3 n = float3(q / 0.52, 0); n.z = -sqrt(max(1 - dot(n.xy, n.xy), 0.0)); float lat = rot(n.xy, 0.35).y, bnd = fbm3(float3(n.x * 1.4 + 4, lat * 6, n.z), 5) + lat * 1.2;
  c = mix(c, ramp4(fract(bnd * 1.3), 0x2e6fb0, 0x8fd0e8, 0xf0f7ff, 0x4f8fd0) * max(dot(n, normalize(float3(0.9, 0.1, -0.25))), 0.0) * 1.2 + sky * 0.7, fill(r - 0.52, 0.005)); c += lin(0x8fc8ff) * exp(-max(r - 0.52, 0.0) * 13) * ss(-0.4, 0.6, q.x) * 0.3 * step(0.52, r);
  float3 o = float3(3.1, 1.02, 0), d = normalize(float3(p.x * 0.62, p.y * 0.62 - 0.06, 1)); float z = 0.4; bool hit = false;
  for (int i = 0; i < 150; i++) { float3 x = o + d * z; float h = x.y - iceH(x.xz, 5); if (h < 0.002 * z) { hit = true; break; } z += h * 0.42 + 0.002 * z; if (z > 16) break; }
  if (hit) { float3 x = o + d * z; float e = 0.0025 * z; float3 N = normalize(float3(iceH(x.xz - float2(e, 0), 8) - iceH(x.xz + float2(e, 0), 8), 2 * e, iceH(x.xz - float2(0, e), 8) - iceH(x.xz + float2(0, e), 8)));
    float sh = 1, s = 0.05; for (int i = 0; i < 22; i++) { float3 y = x + L * s; float h = y.y - iceH(y.xz, 4); sh = min(sh, 9 * h / s); s += clamp(h, 0.04, 0.4); if (sh < 0.01) break; } sh = clamp(sh, 0.0, 1.0);
    float df = max(dot(N, L), 0.0) * sh; float3 k = mix(lin(0x7fb4e6), lin(0xf2f9ff), ss(0.35, 0.9, N.y)); float3 col = k * (df * float3(1.7, 1.32, 1.05) + float3(0.09, 0.17, 0.34) * (0.5 + 0.5 * N.y)); float sp = pow(max(dot(reflect(d, N), L), 0.0), 40) * sh;
    col += sp * 1.1 + step(0.985, h21(floor(x.xz * 70))) * pow(max(sin(TAU * (t + h21(floor(x.xz * 70) + 3))), 0.0), 8) * df * 2; c = mix(col, sky * 1.25, 1 - exp(-pow(z * 0.085, 1.7))); }
  for (int i = 0; i < 22; i++) { float h = h11(i + 2.0); float2 s = float2(fract(h * 7 + t * (1 + i % 2)) * 2 * (a + 0.2) - a - 0.2, h11(i + 9.0) * 1.7 - 1 + 0.05 * sin(TAU * (t + h))); c += lin(0xe6f6ff) * 0.00004 / (dot(p - s, p - s) + 0.00005); }
  return c;
}
