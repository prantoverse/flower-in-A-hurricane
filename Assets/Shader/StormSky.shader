// PatiFX / Storm Sky  (URP skybox)
// Assign as Lighting > Environment > Skybox Material.
// Drifting layered storm clouds that light up from inside when LightningStorm sets _StormFlash.
Shader "PatiFX/StormSky"
{
    Properties
    {
        _Top ("Zenith", Color) = (0.01, 0.012, 0.03, 1)              // #030308
        _Horizon ("Horizon", Color) = (0.05, 0.06, 0.14, 1)          // #0D0F24
        _Cloud ("Cloud", Color) = (0.08, 0.09, 0.18, 1)              // #14172E
        [HDR] _CloudLit ("Cloud Lit by Lightning", Color) = (1.2, 1.35, 2.2, 1)
        _Scale ("Cloud Scale", Float) = 2.5
        _Cover ("Coverage", Range(0, 1)) = 0.5
        _Speed ("Drift Speed", Float) = 0.015
    }

    SubShader
    {
        Tags { "Queue"="Background" "RenderType"="Background" "PreviewType"="Skybox" "RenderPipeline"="UniversalPipeline" }
        Cull Off
        ZWrite Off

        Pass
        {
            HLSLPROGRAM
            #pragma vertex Vert
            #pragma fragment Frag
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"

            CBUFFER_START(UnityPerMaterial)
                half4 _Top, _Horizon, _Cloud, _CloudLit;
                half _Scale, _Cover, _Speed;
            CBUFFER_END
            float _StormFlash;   // global, set by LightningStorm.cs

            float Hash31(float3 p)
            {
                p = frac(p * 0.3183099 + 0.1);
                p *= 17.0;
                return frac(p.x * p.y * p.z * (p.x + p.y + p.z));
            }

            float Noise3(float3 x)
            {
                float3 i = floor(x);
                float3 f = frac(x);
                f = f * f * (3.0 - 2.0 * f);
                return lerp(lerp(lerp(Hash31(i),                   Hash31(i + float3(1, 0, 0)), f.x),
                                 lerp(Hash31(i + float3(0, 1, 0)), Hash31(i + float3(1, 1, 0)), f.x), f.y),
                            lerp(lerp(Hash31(i + float3(0, 0, 1)), Hash31(i + float3(1, 0, 1)), f.x),
                                 lerp(Hash31(i + float3(0, 1, 1)), Hash31(i + float3(1, 1, 1)), f.x), f.y), f.z);
            }

            float Fbm(float3 p)
            {
                float a = 0.5, s = 0.0;
                [unroll] for (int k = 0; k < 5; k++)
                {
                    s += a * Noise3(p);
                    p = p * 2.03 + float3(1.7, 9.2, 3.1);
                    a *= 0.5;
                }
                return s;
            }

            struct Attributes { float4 positionOS : POSITION; };
            struct Varyings   { float4 positionCS : SV_POSITION; float3 dir : TEXCOORD0; };

            Varyings Vert(Attributes v)
            {
                Varyings o;
                o.positionCS = TransformObjectToHClip(v.positionOS.xyz);
                o.dir = v.positionOS.xyz;
                return o;
            }

            half4 Frag(Varyings i) : SV_Target
            {
                float3 d = normalize(i.dir);
                float h = d.y;
                half3 col = lerp(_Horizon.rgb, _Top.rgb, saturate(h * 1.5));

                float t = _Time.y * _Speed;
                float2 uv = d.xz / max(h + 0.15, 0.08) * _Scale * 0.3;
                float n  = Fbm(float3(uv + float2(t, t * 0.4), t * 2.0));
                float n2 = Fbm(float3(uv * 2.2 - float2(t * 1.6, 0), 5.0 + t));
                float dens = smoothstep(_Cover - 0.25, _Cover + 0.2, n * 0.75 + n2 * 0.35);
                dens *= saturate(h * 3.0 + 0.6);

                col = lerp(col, _Cloud.rgb * (0.6 + 0.8 * n2), dens);
                col += _CloudLit.rgb * _StormFlash * (dens * (0.4 + n) + 0.08);
                return half4(col, 1);
            }
            ENDHLSL
        }
    }
}
