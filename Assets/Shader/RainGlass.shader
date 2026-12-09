// PatiFX / Rain Glass  (URP, transparent, refractive)
// For the window panes (Quads). Static droplets + running streaks bend the storm behind them,
// and catch the lightning when LightningStorm sets _StormFlash.
// Needs URP Asset > Opaque Texture: On.  Set Pane Aspect = pane height / pane width.
Shader "PatiFX/RainGlass"
{
    Properties
    {
        _Tint ("Glass Tint", Color) = (0.55, 0.6, 0.75, 1)           // #8C99BF
        _Darken ("Darken", Range(0, 1)) = 0.35
        _Aspect ("Pane Aspect (h / w)", Float) = 2
        _DropScale ("Drop Density", Float) = 14
        _Distort ("Refraction", Range(0, 0.1)) = 0.03
        _StreakSpeed ("Streak Speed", Float) = 0.25
        _Grime ("Grime", Range(0, 1)) = 0.3
        _FlashSpec ("Drop Flash Highlight", Range(0, 1)) = 0.15
    }

    SubShader
    {
        Tags { "Queue"="Transparent" "RenderType"="Transparent" "RenderPipeline"="UniversalPipeline" }
        ZWrite Off
        Cull Off

        Pass
        {
            Tags { "LightMode"="UniversalForward" }

            HLSLPROGRAM
            #pragma vertex Vert
            #pragma fragment Frag
            #pragma multi_compile_fog
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/DeclareOpaqueTexture.hlsl"

            CBUFFER_START(UnityPerMaterial)
                half4 _Tint;
                half _Darken, _Aspect, _DropScale, _Distort, _StreakSpeed, _Grime, _FlashSpec;
            CBUFFER_END
            float _StormFlash;   // global, set by LightningStorm.cs

            float Hash21(float2 p)
            {
                p = frac(p * float2(123.34, 456.21));
                p += dot(p, p + 45.32);
                return frac(p.x * p.y);
            }

            float Noise2(float2 x)
            {
                float2 i = floor(x), f = frac(x);
                f = f * f * (3.0 - 2.0 * f);
                return lerp(lerp(Hash21(i), Hash21(i + float2(1, 0)), f.x),
                            lerp(Hash21(i + float2(0, 1)), Hash21(i + float2(1, 1)), f.x), f.y);
            }

            struct Attributes { float4 positionOS : POSITION; float2 uv : TEXCOORD0; };
            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float2 uv         : TEXCOORD0;
                float  fogFactor  : TEXCOORD1;
            };

            Varyings Vert(Attributes v)
            {
                Varyings o;
                o.positionCS = TransformObjectToHClip(v.positionOS.xyz);
                o.uv = v.uv;
                o.fogFactor = ComputeFogFactor(o.positionCS.z);
                return o;
            }

            // static droplets: returns xy = refraction offset, z = mask
            float3 Drops(float2 uv)
            {
                float2 g = uv * float2(_DropScale, _DropScale * _Aspect);
                float2 id = floor(g), f = frac(g);
                float r = Hash21(id);
                float2 c = 0.25 + 0.5 * float2(Hash21(id + 7.1), Hash21(id + 3.7));
                float rad = 0.06 + 0.14 * r;
                float2 dv = (f - c) * float2(1.0, 1.25);
                float m = smoothstep(rad, rad * 0.55, length(dv)) * step(0.35, r);
                return float3(dv / rad * m, m);
            }

            // running streaks: a drop sliding down its column with a thin trail above it
            float3 Streaks(float2 uv, float t)
            {
                float cols = _DropScale * 0.35;
                float2 g = float2(uv.x * cols, uv.y);
                float id = floor(g.x);
                float h = Hash21(float2(id, 1.3));
                float x = frac(g.x) - 0.5 + (Noise2(float2(id, uv.y * 6.0)) - 0.5) * 0.25;
                float y = frac(uv.y + t * _StreakSpeed * (0.4 + h) + h);   // 0..1, moves down
                float head  = smoothstep(0.12, 0.0, length(float2(x * 1.0, (y - 0.15) * 4.0 * _Aspect)));
                float trail = smoothstep(0.05, 0.0, abs(x)) * smoothstep(0.15, 0.6, y) * (1.0 - y) * step(0.45, h);
                float m = saturate(head * step(0.45, h) + trail * 0.5);
                return float3(float2(x * 2.0, 0.3) * m, m);
            }

            half4 Frag(Varyings i) : SV_Target
            {
                float3 d = Drops(i.uv);
                float3 s = Streaks(i.uv, _Time.y);
                float2 offset = (d.xy + s.xy) * _Distort;

                float2 screenUV = GetNormalizedScreenSpaceUV(i.positionCS);
                half3 col = SampleSceneColor(screenUV + offset) * _Tint.rgb * (1.0 - _Darken);

                float grime = Noise2(i.uv * float2(3.0, 3.0 * _Aspect)) * Noise2(i.uv * 11.0);
                col *= 1.0 - grime * _Grime;

                float wet = saturate(d.z + s.z);
                col += wet * (0.01 + _StormFlash * _FlashSpec * half3(0.5, 0.6, 1.0));

                col = MixFog(col, i.fogFactor);
                return half4(col, 1);
            }
            ENDHLSL
        }
    }
}
