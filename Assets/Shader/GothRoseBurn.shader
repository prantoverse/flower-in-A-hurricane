// PatiFX / Goth Rose Burn  (URP, Unity 2022.3 / Unity 6)
// Black velvet petals that burn from the outer edges inward with a flickering ember line.
// Defaults are already the intended look. Per mesh you only set Burn Center and Burn Radius.
Shader "PatiFX/GothRoseBurn"
{
    Properties
    {
        _BaseColor ("Petal Color", Color) = (0.07, 0.012, 0.04, 1)          // #12030A
        _SheenColor ("Velvet Sheen", Color) = (0.54, 0.06, 0.18, 1)         // #8A0F2E
        _SheenPower ("Sheen Tightness", Range(0.5, 8)) = 2.5
        _Smoothness ("Smoothness", Range(0, 1)) = 0.35
        _CharColor ("Char Color", Color) = (0.02, 0.008, 0.012, 1)          // #050203
        [HDR] _EmberColor ("Ember Color", Color) = (4, 0.9, 0.15, 1)
        [HDR] _EmberHot ("Ember Core", Color) = (8, 3.5, 1, 1)
        _Burn ("Burn Amount", Range(0, 1)) = 0.35
        _BurnCenter ("Burn Center (Object Space)", Vector) = (0, 0, 0, 0)
        _BurnRadius ("Burn Radius (Object Units)", Float) = 1
        _NoiseScale ("Noise Scale", Float) = 6
        _EdgeWidth ("Ember Width", Range(0.002, 0.2)) = 0.04
        _CharWidth ("Char Width", Range(0.002, 0.4)) = 0.15
        _FlickerSpeed ("Flicker Speed", Float) = 1.2
        _InnerHeat ("Inner Heat Glow", Range(0, 1)) = 0.35
    }

    SubShader
    {
        Tags { "RenderType"="Opaque" "Queue"="AlphaTest" "RenderPipeline"="UniversalPipeline" }

        HLSLINCLUDE
        #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"

        CBUFFER_START(UnityPerMaterial)
            half4 _BaseColor, _SheenColor, _CharColor, _EmberColor, _EmberHot;
            float4 _BurnCenter;
            half _SheenPower, _Smoothness, _Burn, _BurnRadius, _NoiseScale;
            half _EdgeWidth, _CharWidth, _FlickerSpeed, _InnerHeat;
        CBUFFER_END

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
            [unroll] for (int k = 0; k < 4; k++)
            {
                s += a * Noise3(p);
                p = p * 2.03 + float3(1.7, 9.2, 3.1);
                a *= 0.5;
            }
            return s;
        }

        // > 0 : petal survives.  0 .. EdgeWidth : glowing ember line.  < 0 : burnt away (clipped).
        float BurnField(float3 posOS, out float radial)
        {
            radial = saturate(length(posOS - _BurnCenter.xyz) / max(_BurnRadius, 1e-4));
            float t = _Time.y * _FlickerSpeed;
            float3 p = posOS * (_NoiseScale / max(_BurnRadius, 1e-4));
            float n = Fbm(p) * 0.8 + Fbm(p * 2.3 + float3(0, -t, t * 0.5)) * 0.2;
            float survive = (1.0 - radial) * 0.55 + n * 0.45;   // outer petals burn first
            return survive - _Burn * 0.75;
        }
        ENDHLSL

        Pass
        {
            Name "ForwardLit"
            Tags { "LightMode"="UniversalForward" }
            Cull Off

            HLSLPROGRAM
            #pragma target 3.5
            #pragma vertex Vert
            #pragma fragment Frag
            #pragma multi_compile _ _MAIN_LIGHT_SHADOWS _MAIN_LIGHT_SHADOWS_CASCADE
            #pragma multi_compile _ _ADDITIONAL_LIGHTS_VERTEX _ADDITIONAL_LIGHTS
            #pragma multi_compile_fragment _ _ADDITIONAL_LIGHT_SHADOWS
            #pragma multi_compile_fragment _ _SHADOWS_SOFT _SHADOWS_SOFT_LOW _SHADOWS_SOFT_MEDIUM _SHADOWS_SOFT_HIGH
            #pragma multi_compile _ _FORWARD_PLUS _CLUSTER_LIGHT_LOOP
            #pragma multi_compile_fog
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Lighting.hlsl"

            struct Attributes
            {
                float4 positionOS : POSITION;
                float3 normalOS   : NORMAL;
            };

            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float3 positionWS : TEXCOORD0;
                float3 normalWS   : TEXCOORD1;
                float3 positionOS : TEXCOORD2;
                float  fogFactor  : TEXCOORD3;
            };

            Varyings Vert(Attributes v)
            {
                Varyings o;
                VertexPositionInputs p = GetVertexPositionInputs(v.positionOS.xyz);
                o.positionCS = p.positionCS;
                o.positionWS = p.positionWS;
                o.normalWS   = TransformObjectToWorldNormal(v.normalOS);
                o.positionOS = v.positionOS.xyz;
                o.fogFactor  = ComputeFogFactor(p.positionCS.z);
                return o;
            }

            // Velvet: dark diffuse + soft spec + grazing-angle sheen tinted by every light.
            half3 Shade(Light light, half3 N, half3 V, half3 albedo, half NoV)
            {
                half3 L = light.direction;
                half ndl  = saturate(dot(N, L));
                half wrap = saturate((dot(N, L) + 0.5) / 1.5);
                half3 H = SafeNormalize(L + V);
                half spec = pow(saturate(dot(N, H)), exp2(10.0 * _Smoothness + 1.0)) * _Smoothness * 0.6;
                half3 sheen = _SheenColor.rgb * pow(1.0 - NoV, _SheenPower) * wrap;
                half atten = light.distanceAttenuation * light.shadowAttenuation;
                return (albedo * ndl + spec + sheen) * light.color * atten;
            }

            half4 Frag(Varyings i, bool isFront : SV_IsFrontFace) : SV_Target
            {
                float radial;
                float d = BurnField(i.positionOS, radial);
                clip(d);

                half3 N = normalize(i.normalWS);
                N = isFront ? N : -N;
                half3 V = GetWorldSpaceNormalizeViewDir(i.positionWS);
                half NoV = saturate(dot(N, V));

                half charMask = smoothstep(_EdgeWidth, _EdgeWidth + _CharWidth, d);
                half3 albedo = lerp(_CharColor.rgb, _BaseColor.rgb, charMask);

                Light mainLight = GetMainLight(TransformWorldToShadowCoord(i.positionWS));
                half3 col = Shade(mainLight, N, V, albedo, NoV);

                #if defined(_ADDITIONAL_LIGHTS)
                InputData inputData = (InputData)0;
                inputData.positionWS = i.positionWS;
                inputData.normalWS = N;
                inputData.viewDirectionWS = V;
                inputData.normalizedScreenSpaceUV = GetNormalizedScreenSpaceUV(i.positionCS);
                uint lightCount = GetAdditionalLightsCount();
                LIGHT_LOOP_BEGIN(lightCount)
                    Light l = GetAdditionalLight(lightIndex, i.positionWS, half4(1, 1, 1, 1));
                    col += Shade(l, N, V, albedo, NoV);
                LIGHT_LOOP_END
                #endif

                col += SampleSH(N) * albedo;

                // ember line + coal heart
                half e = 1.0 - smoothstep(0.0, _EdgeWidth, d);
                half flick = 0.8 + 0.4 * Noise3(i.positionOS * (20.0 / max(_BurnRadius, 1e-4)) + _Time.y * 6.0);
                col += lerp(_EmberColor.rgb, _EmberHot.rgb, e * e * e) * e * flick;
                col += _EmberColor.rgb * pow(1.0 - radial, 4.0) * _InnerHeat * 0.25 * flick;

                col = MixFog(col, i.fogFactor);
                return half4(col, 1);
            }
            ENDHLSL
        }

        Pass
        {
            Name "ShadowCaster"
            Tags { "LightMode"="ShadowCaster" }
            ZWrite On ZTest LEqual ColorMask 0 Cull Off

            HLSLPROGRAM
            #pragma vertex VertShadow
            #pragma fragment FragClip
            #pragma multi_compile_vertex _ _CASTING_PUNCTUAL_LIGHT_SHADOW
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Shadows.hlsl"

            float3 _LightDirection;
            float3 _LightPosition;

            struct A  { float4 positionOS : POSITION; float3 normalOS : NORMAL; };
            struct VS { float4 positionCS : SV_POSITION; float3 positionOS : TEXCOORD0; };

            VS VertShadow(A v)
            {
                VS o;
                float3 ws  = TransformObjectToWorld(v.positionOS.xyz);
                float3 nws = TransformObjectToWorldNormal(v.normalOS);
                #if _CASTING_PUNCTUAL_LIGHT_SHADOW
                    float3 ld = normalize(_LightPosition - ws);
                #else
                    float3 ld = _LightDirection;
                #endif
                float4 cs = TransformWorldToHClip(ApplyShadowBias(ws, nws, ld));
                #if UNITY_REVERSED_Z
                    cs.z = min(cs.z, UNITY_NEAR_CLIP_VALUE);
                #else
                    cs.z = max(cs.z, UNITY_NEAR_CLIP_VALUE);
                #endif
                o.positionCS = cs;
                o.positionOS = v.positionOS.xyz;
                return o;
            }

            half4 FragClip(VS i) : SV_Target
            {
                float r;
                clip(BurnField(i.positionOS, r));
                return 0;
            }
            ENDHLSL
        }

        Pass
        {
            Name "DepthOnly"
            Tags { "LightMode"="DepthOnly" }
            ZWrite On ColorMask R Cull Off

            HLSLPROGRAM
            #pragma vertex VertDepth
            #pragma fragment FragClip

            struct A  { float4 positionOS : POSITION; };
            struct VS { float4 positionCS : SV_POSITION; float3 positionOS : TEXCOORD0; };

            VS VertDepth(A v)
            {
                VS o;
                o.positionCS = TransformObjectToHClip(v.positionOS.xyz);
                o.positionOS = v.positionOS.xyz;
                return o;
            }

            half4 FragClip(VS i) : SV_Target
            {
                float r;
                clip(BurnField(i.positionOS, r));
                return 0;
            }
            ENDHLSL
        }
    }
}
