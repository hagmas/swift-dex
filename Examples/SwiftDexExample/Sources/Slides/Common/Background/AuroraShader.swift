/// The aurora's shader, compiled as the app starts: a `.metal` file would need
/// Xcode's Metal toolchain, a download of its own, to build the example.
let auroraShader = """
    #include <metal_stdlib>
    using namespace metal;

    static float hash(float2 p) {
        p = fract(p * float2(123.34, 456.21));
        p += dot(p, p + 45.32);
        return fract(p.x * p.y);
    }

    static float noise(float2 p) {
        float2 i = floor(p), f = fract(p);
        float2 u = f * f * f * (f * (f * 6 - 15) + 10);
        return mix(mix(hash(i), hash(i + float2(1, 0)), u.x),
                   mix(hash(i + float2(0, 1)), hash(i + float2(1, 1)), u.x), u.y);
    }

    static float3 along(float t, float3 a, float3 b, float3 c, float3 d) {
        t = clamp(t, 0.0, 1.0) * 3;
        return t < 1 ? mix(a, b, t) : t < 2 ? mix(b, c, t - 1) : mix(c, d, t - 2);
    }

    static float3 aurora(float2 position, float2 size, float time, float progress) {
        float2 uv = position / size;
        float x = uv.x * size.x / size.y;

        float3 glow = along(progress, float3(0.05, 0.20, 0.62), float3(0.26, 0.14, 0.66),
                            float3(0.58, 0.12, 0.36), float3(0.66, 0.26, 0.08));
        // The colour a third of the deck further on, or back once near its end.
        float ahead = progress < 0.6 ? progress + 0.4 : progress - 0.45;
        float3 other = along(ahead, float3(0.05, 0.20, 0.62), float3(0.26, 0.14, 0.66),
                             float3(0.58, 0.12, 0.36), float3(0.66, 0.26, 0.08));
        float3 edge = along(progress, float3(0.45, 0.78, 1.00), float3(0.74, 0.62, 1.00),
                            float3(1.00, 0.62, 0.66), float3(1.00, 0.76, 0.46));

        float3 color = float3(0.018, 0.019, 0.030);
        for (int i = 0; i < 4; i++) {
            float n = float(i);
            // The ribbon's height, bent twice so that it folds rather than waves.
            float bend = noise(float2(x * 0.7 + n * 7.3 + time * 0.020, time * 0.030 + n + progress * 2));
            float y = 0.72 + 0.085 * n + 0.34 * (bend - 0.5)
                + 0.06 * sin(x * 2.1 + bend * 5 + time * 0.05 + n * 1.7);
            float d = uv.y - y;
            // Sharp above, soft below: light catching the top of a fold.
            float soft = d > 0 ? exp(-d * 6.5) : exp(d * 22);
            float lit = smoothstep(0.25, 0.85, noise(float2(x * 1.3 - time * 0.035 + n * 3.1, n * 5 + time * 0.02)));
            // The light along the fold is uneven: bright and thin where the
            // fold is tight, dim and wide where it is loose, with finer
            // glints passing over it the other way.
            float tight = smoothstep(0.2, 0.8, noise(float2(x * 3.6 + time * 0.050 + n * 4.7, n * 9 + time * 0.040)));
            float glint = noise(float2(x * 11.0 - time * 0.130 + n * 6.1, n * 3 - time * 0.060));
            float line = exp(-abs(d) * mix(34.0, 170.0, tight)) * (0.22 + 1.5 * tight) * (0.45 + 1.1 * glint);
            // Two strands that leave the fold, and come back to it.
            float strands = 0;
            for (int j = 0; j < 2; j++) {
                float m = n * 2 + float(j);
                float away = smoothstep(0.3, 0.85, noise(float2(x * (1.7 + 0.8 * float(j)) - time * 0.035 + m * 8.3, m * 2 + time * 0.040)));
                float shine = smoothstep(0.25, 0.8, noise(float2(x * 4.6 + time * 0.080 + m * 1.9, m * 7 - time * 0.050)));
                strands += exp(-abs(d - away * (0.050 + 0.045 * float(j))) * 170) * smoothstep(0.05, 0.3, away) * shine;
            }
            // Folds seen edge on, in the light that hangs below.
            float hang = noise(float2(x * 9.0 + d * 5.0 - time * 0.060 + n * 5.3, n * 4 + time * 0.050));
            soft *= 1 + 0.45 * (hang - 0.5) * smoothstep(0.0, 0.10, d);
            // A second colour drifts through the first, as in a film of oil.
            float drift = smoothstep(0.35, 0.75, noise(float2(x * 0.8 + time * 0.015 + n * 2.3, uv.y * 2.2 + n)));
            color += mix(glow, other, drift) * soft * (0.13 + 0.52 * lit);
            color += mix(edge, float3(1.0, 0.86, 0.74), drift * 0.5) 
                * (line * (0.07 + lit * lit) + strands * (0.12 + 0.55 * lit)) * 0.42;
        }
        // Dark where the words are.
        color *= mix(0.25, 1.0, smoothstep(0.30, 0.85, uv.y));
        color = color / (1 + 0.55 * color);
        float grain = hash(floor(position) + 0.5) - 0.5;
        color += grain * (0.014 + 0.30 * dot(color, float3(0.33)));
        return max(color, 0);
    }

    struct Uniforms {
        float2 size;
        float time;
        float progress;
    };

    vertex float4 auroraVertex(uint id [[vertex_id]]) {
        // One triangle that covers the whole view.
        return float4(id == 1 ? 3 : -1, id == 2 ? 3 : -1, 0, 1);
    }

    fragment float4 auroraFragment(float4 position [[position]], constant Uniforms &u [[buffer(0)]]) {
        return float4(aurora(position.xy, u.size, u.time, u.progress), 1);
    }
    """
