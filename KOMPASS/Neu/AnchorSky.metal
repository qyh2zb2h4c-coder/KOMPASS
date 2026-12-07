#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// 3.0 Anchor: Himmel fuer den Splash. Gewitterwolken (verwirbeltes Rauschen), die sich vom Anker
// aus aufloesen. Goldene Wolkenraender, Sonnenstrahlen, Blitzlicht. Alles selbst geschrieben.

static float aHash(float2 p) { return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453); }

static float aNoise(float2 p) {
    float2 i = floor(p), f = fract(p);
    float2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(aHash(i), aHash(i + float2(1, 0)), u.x),
               mix(aHash(i + float2(0, 1)), aHash(i + float2(1, 1)), u.x), u.y);
}

static float aFbm(float2 p) {
    float v = 0.0, a = 0.5;
    for (int i = 0; i < 4; i++) {
        v += a * aNoise(p);
        p = p * 2.03 + float2(1.7, 9.2);
        a *= 0.5;
    }
    return v;
}

[[ stitchable ]] half4 anchorSky(float2 pos, half4 color, float2 size, float t, float clr, float flash, float2 anchor, float sunVis) {
    float2 uv = pos / size;
    float aspect = size.x / size.y;
    float2 p = float2(uv.x * aspect, uv.y);

    // Wolken: verwirbeltes Rauschen, das langsam zieht
    float2 q = float2(aFbm(p * 2.2 + float2(0.0, t * 0.05)), aFbm(p * 2.2 + float2(5.2, -t * 0.04)));
    float c = aFbm(p * 2.6 + q * 1.6 + float2(t * 0.07, 0.0));
    float d0 = smoothstep(0.30, 0.64, c);

    // Loch um den Anker, waechst mit clr, ausgefranster Rand
    float2 ap = float2(anchor.x * aspect, anchor.y);
    float dist = length(p - ap);
    float rad = clr * clr * 0.40;
    float fray = aFbm(p * 5.0 + t * 0.15) * 0.28;
    float hole = smoothstep(rad - 0.10, rad + 0.06, dist + fray);
    float density = d0 * hole * (1.0 - smoothstep(0.85, 1.0, clr) * 0.25);

    // Himmel: Sturm oben fast schwarz, danach blau oben, Pfirsich am Horizont
    float3 stormSky = mix(float3(0.015, 0.02, 0.035), float3(0.05, 0.055, 0.08), uv.y);
    float3 clearSky = mix(float3(0.42, 0.62, 0.90), float3(1.0, 0.80, 0.62), uv.y * uv.y);
    float3 sky = mix(stormSky, clearSky, smoothstep(0.0, 1.0, clr));

    // Wolkenfarbe: dunkel im Sturm, warm angeleuchtet danach
    float3 cloudDark = (float3(0.13, 0.14, 0.19) + c * 0.30) * (0.65 + 0.6 * smoothstep(0.35, 0.8, c));
    float3 cloudLit = float3(1.0, 0.94, 0.88) - (1.0 - c) * 0.22;
    float3 cloud = mix(cloudDark, cloudLit, smoothstep(0.05, 0.7, clr));

    // Goldener Rand an der Kante des Lochs
    float edge = (1.0 - abs(hole * 2.0 - 1.0)) * smoothstep(0.02, 0.2, clr) * (1.0 - smoothstep(0.75, 1.0, clr));
    cloud += float3(1.0, 0.60, 0.22) * edge * 0.95;

    float3 col = mix(sky, cloud, density);

    // Sonnenstrahlen und Halo
    float2 sp = float2(0.5 * aspect, 0.14);
    float sd = length(p - sp);
    float ang = atan2(p.y - sp.y, p.x - sp.x);
    float rays = pow(max(0.0, aNoise(float2(ang * 5.0, t * 0.25))), 2.0) * smoothstep(0.9, 0.0, sd);
    float sunLight = smoothstep(0.15, 0.8, clr);
    col += float3(1.0, 0.86, 0.62) * rays * sunLight * 0.32 * (1.0 - density * 0.6);
    col += float3(1.0, 0.72, 0.42) * exp(-sd * 6.5) * sunVis * 0.75;

    // Blitz
    col += flash * float3(0.78, 0.83, 1.0) * (0.3 + 0.7 * density);
    return half4(half3(clamp(col, 0.0, 1.0)), 1.0);
}
