#version 460 core
// ════════════════════════════════════════════════════════════════════
//  Навбар үчүн "суюк айнек линза" шейдери (Telegram iOS стили)
//
//  Капсуланын (жумуру тик бурчтук) ичиндеги пикселдерди:
//    1) борборго карай чоңойтот (magnification),
//    2) четине жакындаган сайын сындырат / кысат (refraction),
//    3) кызыл/көк каналдарды бир аз бөлөт (chromatic aberration),
//    4) жеңил блюр + айнек пардасы (veil) кошот,
//    5) четине жука жарык чагылуусу (rim highlight) чийет.
//  Капсуланын сыртындагы пикселдер толук тунук (0) — ал жерде
//  түз (тирүү) катар көрүнөт.
// ════════════════════════════════════════════════════════════════════
precision highp float;

#include <flutter/runtime_effect.glsl>

// ── Uniform'дор: Dart'та ушул тартипте setFloat() менен толтурулат ──
uniform vec2 uSize;   // 0-1   сүрөттүн/катардын өлчөмү (logical px)
uniform vec4 uLens;   // 2-5   капсула: борбор (cx, cy) жана жарым өлчөм (hw, hh)
uniform vec4 uA;      // 6-9   x=чоңойтуу, y=чет калыңдыгы(px), z=сынуу күчү(px), w=chroma(px)
uniform vec4 uB;      // 10-13 x=блюр(px), y=rim жукалыгы(px), z=rim күчү, w=айнек пардасы
uniform vec4 uTint;   // 14-17 rgb=боёк түсү, a=боёк күчү
uniform vec4 uRim;    // 18-21 rgb=rim түсү, a=четиндеги көлөкө күчү (жарык теманы үчүн)
uniform sampler2D uTexture;   // иконка+тексттердин кэштелген сүрөтү

out vec4 fragColor;

// Жумуру тик бурчтуктун SDF'и (терс = ичинде)
float sdRoundBox(vec2 p, vec2 b, float r) {
  vec2 q = abs(p) - b + vec2(r);
  return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

// SDF'тин градиенти = четине перпендикуляр (сыртты көздөй) багыт
vec2 sdNormal(vec2 p, vec2 b, float r) {
  vec2 e = vec2(0.75, 0.0);
  vec2 g = vec2(
    sdRoundBox(p + e.xy, b, r) - sdRoundBox(p - e.xy, b, r),
    sdRoundBox(p + e.yx, b, r) - sdRoundBox(p - e.yx, b, r));
  return g / max(length(g), 1e-4);
}

vec4 tex(vec2 uv) {
  return texture(uTexture, clamp(uv, vec2(0.002), vec2(0.998)));
}

void main() {
  vec2 frag = FlutterFragCoord().xy;
  vec2 c    = uLens.xy;
  vec2 hs   = uLens.zw;
  vec2 p    = frag - c;
  float r   = min(hs.x, hs.y);              // толук "пилюля"

  float d = sdRoundBox(p, hs, r);
  float mask = 1.0 - smoothstep(-1.0, 0.6, d);   // жумшак (anti-alias) чет
  if (mask <= 0.0) {
    fragColor = vec4(0.0);
    return;
  }

  float e = -d;                                       // четинен ичкериге тереңдик (px)
  float bevel = max(uA.y, 1.0);
  float t = 1.0 - smoothstep(0.0, bevel, e);          // 1 = чет, 0 = ички борбор
  vec2 n = sdNormal(p, hs, r);

  // 1) Борбордук чоңойтуу
  vec2 q = c + p / uA.x;
  // 2) Четинде сынуу: четтен ары жактагы мазмунду кысып алып келет
  q += n * (t * t) * uA.z;

  vec2 uv = q / uSize;
  vec2 ca = n * (uA.w * t) / uSize;                   // 3) chroma — четине жакын гана

  vec4 sr = tex(uv + ca);
  vec4 sg = tex(uv);
  vec4 sb = tex(uv - ca);
  vec4 col = vec4(sr.r, sg.g, sb.b, (sr.a + sg.a + sb.a) / 3.0);

  // 4) Жеңил блюр: четине жакын күчтүүрөөк, борборунда дээрлик жок
  vec2 o = vec2(uB.x) * (0.35 + 0.65 * t) / uSize;
  vec4 bl = 0.25 * (tex(uv + vec2(o.x, 0.0)) + tex(uv - vec2(o.x, 0.0)) +
                    tex(uv + vec2(0.0, o.y)) + tex(uv - vec2(0.0, o.y)));
  col = mix(col, bl, 0.35 * (0.30 + 0.70 * t));

  // Айнектин өзү: ак парда + боёк (иконкалардын АСТЫНДА жатат)
  float veil = uB.w * (0.55 + 0.45 * t);
  vec4 base = vec4(vec3(veil), veil);
  float ta = uTint.a;
  base = vec4(uTint.rgb * ta, ta) + base * (1.0 - ta);
  vec4 outc = col + base * (1.0 - col.a);

  // 5) Четиндеги жарык чагылуусу (rim): жарык жогорку-сол жактан түшөт
  float band = 1.0 - smoothstep(0.0, uB.y, e);
  vec2 L = normalize(vec2(-0.55, -0.83));
  float lit = clamp(dot(n, L) * 0.5 + 0.5, 0.0, 1.0);
  float hl  = band * (0.18 + 0.82 * lit * lit) * uB.z;
  float hl2 = band * (1.0 - lit) * 0.22 * uB.z;       // каршы четинде бир аз чагылуу
  float rimA = clamp(hl + hl2, 0.0, 1.0);
  outc = vec4(outc.rgb + uRim.rgb * rimA, max(outc.a, rimA));

  // Жарык теманы үчүн: каршы четинде жука көлөкө (айнек көлөмү)
  float wide = 1.0 - smoothstep(0.0, uB.y * 3.0, e);
  float shade = uRim.a * wide * (1.0 - lit);
  outc = vec4(outc.rgb * (1.0 - shade), min(outc.a + shade * (1.0 - outc.a), 1.0));

  // Үстүнкү жеңил жалтыроо (gloss)
  float gloss = (1.0 - smoothstep(0.0, hs.y * 1.1, p.y + hs.y)) * 0.07;
  outc += vec4(vec3(gloss), gloss) * (1.0 - outc.a);

  outc.a   = clamp(outc.a, 0.0, 1.0);
  outc.rgb = min(outc.rgb, vec3(outc.a));             // premultiplied шартын сактайбыз
  fragColor = outc * mask;
}
