// Section 268c: CSP car rain on FRAME_MAIN, ported 1:1 from CSP's own source (acc-shaders-master/custom_objects/common/
// rainFX.hlsl, rainFX_consts.hlsl, rainFX_impl.hlsl; car path = RAINFX_USE_DROPS, no puddles mask, no wipers mask).
// CSP picks the wed_fx shader mode only for car KN5 materials (section 268b: neither the car tree nor the virtual car flag
// gives it to our KN5). The rain maps are generated at runtime by CSP (accRainMap_*), and the slot probe showed that
// what the car pass binds is still bound when the Lua callbacks draw: txRainDrops t27, txRainStreaks t28, txRainShadow
// t29, txRainTiny t30, _cbRainParams b5. So this reads CSP's own maps and parameters: same drops, same motion, same wind.
//
// In the car path CSP leaves the surface colour as it is (dimming 1, RAINFX_SHINY / RAINFX_REFLECTIVE return early) and
// _rainFx_water_impl() changes the final colour:  out = base * k + add   (k = lerp(1, occlusion, alpha * 0.8)).
// Pass 0 (BlendMultiply) writes k, pass 1 (BlendAdd) writes add. Not reproduced: LIGHTINGFX rain specular from dynamic
// lights (headlights etc.) and the per-vertex wetness of the car KN5 (replaced by car.bodyWetness, gRfxWetMap).
// 268d: rain parameters come from the latch (not b5 directly) and the rain space is the helmet frame.

Texture2D txRainDrops : register(t27);
Texture2D txRainStreaks : register(t28);
Texture2DArray<float> txRainShadow : register(t29);
Texture2D txRainTiny : register(t30);

// 268d: b5 is shared by many CSP shaders (particles, trees, wipers, weather sprites, instruments ...), so what is left in
// it when the Lua callback draws is often not the car's _cbRainParams (flicker by camera distance / angle). The
// latch pass (frameRainLatch.hlsl) checks that b5 is this car's rain params and copies them into txRfxLatch (8x1 float);
// this shader reads only the latch. Texel layout = the b5 registers 12..15 and 16..19 (extShadowTransformG).
static float2 extRotate0, extRotate1;
static float extRainMult, extStreamMult, extRotateMix, extCarWetness, extLatchFrame;
static float3 extDir0, extDir1;
static float4 extShadowG0, extShadowG1, extShadowG2, extShadowG3;
static float3 rainQSide, rainQUp, rainQLook;   // 268e: rain-space images of the car axes (airflow / inertia tilt)
void rfxLoadLatch() {
  float4 r12 = txRfxLatch.Load(int3(0, 0, 0)), r13 = txRfxLatch.Load(int3(1, 0, 0));
  float4 r14 = txRfxLatch.Load(int3(2, 0, 0)), r15 = txRfxLatch.Load(int3(3, 0, 0));
  extRotate0 = r12.xy; extRotate1 = r12.zw;
  extRainMult = r13.x; extStreamMult = r13.y; extRotateMix = r13.w;
  extDir0 = r14.xyz; extLatchFrame = r14.w;
  extDir1 = r15.xyz; extCarWetness = r15.w;
  extShadowG0 = txRfxLatch.Load(int3(4, 0, 0)); extShadowG1 = txRfxLatch.Load(int3(5, 0, 0));
  extShadowG2 = txRfxLatch.Load(int3(6, 0, 0)); extShadowG3 = txRfxLatch.Load(int3(7, 0, 0));
  rainQSide = txRfxLatch.Load(int3(8, 0, 0)).xyz; rainQUp = txRfxLatch.Load(int3(9, 0, 0)).xyz;
  rainQLook = txRfxLatch.Load(int3(10, 0, 0)).xyz;
}

// cbLighting (b2) fields under the template's names (same buffer, same offsets as CSP's cbLighting)
#define extSceneRain _pad5.z
#define extSceneWetness _pad5.w
#define extLODDistanceMult _pad12
#define extSpecularColor gSpecularColor
#define ksLightDirection gLightDirection

#define RIPPLE_START 0.4
#define RIPPLE_END 0.8
#define RAIN_UV_MAP_XZ 3.6        // 3 * 1.2 (RAINFX_USE_DROPS)
#define RAIN_UV_MAP_STREAK 3.0    // 2.5 * 1.2
#define RAIN_UV_TINY_XZ 2.0       // 5 * 0.4
#define RAIN_UV_TINY_STREAK 0.8   // 2 * 0.4

static const float2 POISSON3[3] = { float2(0.03629144, -0.6729883), float2(0.2604943, 0.3819185), float2(-0.8276176, 0.1310216) };

float rfxRemap(float v, float a, float b, float c, float d) { return (v - a) / (b - a) * (d - c) + c; }
float rfxDot2(float2 v) { return dot(v, v); }

float3 remapNormal(float2 val, float3 up, float3 side, float3 nm) {
  float3 v = float3(val * 2 - 1, 0);
  v.z = sqrt(saturate(1 - rfxDot2(v.xy)));
  return v.x * side + v.y * up + v.z * nm;
}
float3 remapNormalB(float2 val, float3 up, float3 side, float3 nm, float boost) {
  float3 v = float3((val * 2 - 1) * boost, 0);
  v.z = sqrt(saturate(1 - rfxDot2(v.xy)));
  return v.x * side + v.y * up + v.z * nm;
}

float4 textureSampleVariation(Texture2D tx, float2 uv, float bias, float noiseMult) {
  float k = txNoise.Sample(samLinear, noiseMult * uv).x;
  float2 duvdx = ddx(uv) * bias;
  float2 duvdy = ddy(uv) * bias;
  float l = k * 8.0;
  float i = floor(l);
  float f = frac(l);
  float2 offa = sin(float2(3.0, 7.0) * (i + 0.0));
  float2 offb = sin(float2(3.0, 7.0) * (i + 1.0));
  float4 cola = tx.SampleGrad(samLinear, uv + offa, duvdx, duvdy);
  float4 colb = tx.SampleGrad(samLinear, uv + offb, duvdx, duvdy);
  return lerp(cola, colb, smoothstep(0.2, 0.8, f - 0.1 * dot(cola - colb, 1)));
}

float rfxRainShadow(float3 posG, float3 normalW) {
  if (gRfxUseShadow < 0.5) return 1;
  float4 q = float4(posG + normalW * 0.2, 1);
  float4 posH = float4(dot(q, extShadowG0), dot(q, extShadowG1), dot(q, extShadowG2), dot(q, extShadowG3));
  if (any(abs(posH.xy - 0.5) > 0.5)) return 1;
  if (posH.z >= 1) return 1;
  float sum = 0;
  [unroll] for (uint i = 0; i < 3; ++i)
    sum += txRainShadow.SampleCmpLevelZero(samShadow, float3(posH.xy + POISSON3[i] * 0.002, 0), posH.z);   // car: slice 0
  return sum / 3;
}

float4 rfxRipple(float2 rainUV, float3 normalW, float2x2 rot) {
  float4 v = textureSampleVariation(txRainDrops, rainUV, 1, 0.05);
  float3 dir0 = extDir0;
  float3 dir1 = extDir1;
  dir0.yz = mul(rot, dir0.yz);
  dir1.yz = mul(rot, dir1.yz);
  return float4(remapNormal(v.xy, -dir1, -dir0, normalW), v.w);
}

struct StreakMapping { float2 uv1; float2 uv2; float share; };
StreakMapping rfxStreakMapping(float3 posL, float3 normalW) {
  StreakMapping ret;
  posL *= RAIN_UV_MAP_STREAK;
  float2 normalH = normalize(normalW.xz);
  ret.uv1 = abs(normalH.y) < 0.7071 ? posL.zy : posL.xy;
  if (max(normalH.x, -normalH.y) > 0.7071) ret.uv1.x = -ret.uv1.x;
  float2 rainUVTilt = normalH.x * normalH.y < 0 ? 0.7071 : float2(0.7071, -0.7071);
  ret.uv2 = float2(dot(posL.xz, rainUVTilt), posL.y);
  ret.uv1 *= float2(1, -1);
  ret.uv2 *= float2(1, -1);
  if (normalH.y < 0) ret.uv2.x *= -1;
  ret.share = saturate(abs(dot(normalH, rainUVTilt * float2(-1, 1))) * 4 - 3);
  return ret;
}

float4 rfxStreak(float3 posL, float3 normalL, float3 normalW, float2x2 rot) {
  StreakMapping SM = rfxStreakMapping(posL, normalL);
  float4 streak = lerp(txRainStreaks.Sample(samLinear, SM.uv1), txRainStreaks.Sample(samLinear, SM.uv2), SM.share);
  float3 upBase = float3(0, 1, 0);
  upBase.yz = mul(rot, upBase.yz);
  float3 sideW = normalize(cross(normalW, upBase));
  float3 upW = normalize(cross(normalW, sideW));
  return float4(remapNormal(streak.xy, -upW, -sideW, normalW), streak.a);
}

float4 rfxRainMapSample(float3 posL, float3 normalL, float3 normalW, float2 rotate, float distance) {
  float2x2 rot = float2x2(rotate.y, -rotate.x, rotate.x, rotate.y);
  posL.yz = mul(rot, posL.yz);
  normalL.yz = mul(rot, normalL.yz);
  float2 rainUV = posL.xz * RAIN_UV_MAP_XZ;
  float4 ripple;
  [branch] if (normalL.y > RIPPLE_START) {
    ripple = rfxRipple(rainUV, normalW, rot);
    ripple.a *= saturate(rfxRemap(distance, 20, 30, 1, 0));
  } else {
    ripple = float4(normalW, 0);
  }
  float4 streak;
  [branch] if (normalL.y < RIPPLE_END && distance < 20) {
    streak = rfxStreak(posL, normalL, normalW, rot);
    streak.a *= saturate(rfxRemap(distance, 14, 20, 1, 0));
  } else {
    streak = float4(normalW, 0);
  }
  ripple.yz = mul(float2x2(rotate.y, rotate.x, -rotate.x, rotate.y), ripple.yz);
  return lerp(streak, ripple, saturate(rfxRemap(normalL.y, RIPPLE_START, RIPPLE_END, 0, 1)));
}

float4 rfxTinySample(float3 posL, float3 normalL, float3 normalW, out float tinyMask) {
  float mixParam = saturate(rfxRemap(abs(normalL.y), RIPPLE_START, RIPPLE_END, 0, 1));
  float4 ripple; float rippleTinyMask;
  [branch] if (mixParam > 0) {
    float4 r = txRainTiny.Sample(samLinear, posL.xz * RAIN_UV_TINY_XZ);
    ripple = float4(remapNormalB(r.xy, -extDir1, -extDir0, float3(0, 1, 0), 1.5), r.a);
    rippleTinyMask = r.z;
  } else { ripple = float4(normalW, 0); rippleTinyMask = 0; }
  float4 streak; float streakTinyMask;
  [branch] if (mixParam < 1) {
    StreakMapping SM = rfxStreakMapping(posL * RAIN_UV_TINY_STREAK, normalL);
    float4 s = lerp(txRainTiny.Sample(samLinear, SM.uv1), txRainTiny.Sample(samLinear, SM.uv2), SM.share);
    float3 sideW = normalize(cross(normalW, float3(0, 1, 0)));
    float3 upW = normalize(cross(normalW, sideW));
    streak = float4(remapNormalB(s.xy, upW, -sideW, normalW, 1.5), s.a);
    streakTinyMask = s.z;
  } else { streak = float4(normalW, 0); streakTinyMask = 0; }
  tinyMask = lerp(streakTinyMask, rippleTinyMask, mixParam);
  return lerp(streak, ripple, mixParam);
}

float rfxReflectance(float3 viewDir, float3 lightDir, float3 normalW, float specularExp) {
  float specularBase = saturate(dot(normalize(viewDir + lightDir), normalW));
  float lambert = saturate(dot(normalW, -ksLightDirection.xyz));
  return USE_LINEAR_COLOR_SPACE
    ? pow(specularBase, 2.2 * specularExp) * pow(lambert, 2.2)
    : pow(specularBase, specularExp) * lambert;
}

float4 main(PS_IN pin) {
  float3 toCamera = normalize(pin.PosC);                    // CSP: camera -> point
  float3 normalW = normalize(pin.NormalW);
  if (dot(normalW, toCamera) > 0) normalW = -normalW;        // FRAME_MAIN is partly two-sided
  float3 posG = pin.PosC + gCameraPosition;

  rfxLoadLatch();
  // VS part (_rainFx_vs). 268d: the car pass uses car space (extTransform); on the helmet that slides with every head
  // movement, so the rain space here is the helmet's own frame, its axes matched to the car's side / up / look (Lua)
  // 268e: CSP's rain space is car space turned by the airflow / inertia tilt (extTransform rotation): the helmet
  // coordinates (in car axes) go through the same turn Q, so the streaks run with the motion as on the car
  float3 d = posG - gRfxOrigin;
  float3 c = float3(dot(d, gRfxAxX), dot(d, gRfxAxY), dot(d, gRfxAxZ));
  float3 cn = float3(dot(normalW, gRfxAxX), dot(normalW, gRfxAxY), dot(normalW, gRfxAxZ));
  // 268r: Q is not applied. The set that works is CSP's own driver-helmet set, whose rain space is the helmet frame;
  // c is already helmet-fixed, so Q (head vs car) applied twice made the drops slip with every head movement
  float3 posL = c;
  float3 normalL = normalize(cn);

  // _rainFx_occlusion: car KN5 per-vertex wetness x extCarWetness (2 = the car wetness map, doubled) -> car.bodyWetness
  float vao = clamp((extCarWetness == 2 ? 2 * gRfxWetMap : extCarWetness) * gRfxExposure, 0, 2);
  float waterMult = saturate(rfxRemap(vao, 0.2, 1, 0, 1));
  float wetnessBoost = saturate(rfxRemap(vao, 1, 2, 0, 1));
  posL *= 0.75;                                              // !FLAG_IS_TRACK_MATERIAL

  // _rainFx_rainMapDrops
  float alpha = 0;
  float3 rainNormal = normalW;
  float occlusion = 1;
  float distance = length(pin.PosC) * extLODDistanceMult;
  float distanceK = distance / (abs(normalW.y) > RIPPLE_START ? 30 : 20);
  [branch] if (distanceK <= 1 && extSceneRain + extSceneWetness > 0) {
    float rainShadow = lerp(rfxRainShadow(posG, normalW), 1, wetnessBoost);
    float bigMult = extRainMult * waterMult * rainShadow * saturate(extStreamMult) * saturate(extSceneRain * 10);
    float tinyMult = extRainMult * waterMult * saturate(rfxRemap(normalW.y, -0.95, -0.7, 0, 1));
    float4 mixed = rfxRainMapSample(posL, normalL, normalW, extRotate0, distance);
    [branch] if (extRotateMix) mixed = lerp(mixed, rfxRainMapSample(posL, normalL, normalW, extRotate1, distance), extRotateMix);
    bigMult *= saturate(normalW.y * 5 + 3);
    mixed.a = saturate(mixed.a * 4 - (1 - bigMult) * 6);
    float tinyMask;
    float4 tiny = rfxTinySample(posL, normalL, normalW, tinyMask);
    tiny.a *= saturate((tinyMult - tinyMask) * 20);
    tiny.a *= 1 - distanceK;
    mixed = lerp(tiny, mixed, mixed.a);
    alpha = mixed.a;
    rainNormal = normalize(lerp(normalW, mixed.xyz, alpha));
    float occlusionBase = dot(rainNormal, normalW);
    float occlusionOffset = (1 + dot(rainNormal, toCamera)) * 0.6;
    occlusion = pow(saturate(occlusionBase + occlusionOffset), 2);
  }
  // debug: green = drop mask, red = latch older than 30 frames (b5 not this car's lately), blue = wetness
  if (gRfxDebug > 0.5) return gRfxPass < 0.5 ? float4(1, 1, 1, 1)
    : float4(gRfxFrame - extLatchFrame > 30 ? 0.5 : 0, alpha, saturate(vao * 0.5) * 0.3, 1);
  if (alpha <= 0) return gRfxPass < 0.5 ? float4(1, 1, 1, 1) : float4(0, 0, 0, 1);

  // _rainFx_rainMap tail
  float3 diff = txRfxDiffuse.Sample(samLinearSimple, pin.Tex).rgb;
  float reflStrengthR = alpha * pow(saturate(1 - dot(rainNormal, -toCamera)), 2);
  float3 reflColorMult = lerp(1, saturate(lerp(dot(diff, 0.333), diff, 2)), 0.9);

  // _rainFx_water_impl (car drops branch): base' = (base + a1) * k + amb * (1 - k) + spec * alpha
  float k = lerp(1, occlusion, alpha * 0.8);
  if (gRfxPass < 0.5) return float4(k, k, k, 1);
  float3 reflDir = reflect(toCamera, rainNormal);
  float3 reflColor = txReflectionCubemap.SampleLevel(samLinearSimple, float3(-reflDir.x, reflDir.y, reflDir.z), 2).rgb;
  float shadow = getApproximateSceneShadow(pin.PosC) * saturate(dot(normalW, ksLightDirection.xyz) * -3);
  float3 specular = rfxReflectance(-toCamera, -ksLightDirection.xyz, rainNormal, 200) * shadow * 2 * extSpecularColor;
  float3 a1 = reflStrengthR * shadow * extSpecularColor * saturate(-dot(normalW, toCamera)) * 0.15 * reflColorMult
    + reflStrengthR * reflColor * 0.2;
  float3 add = a1 * k + gAmbientColor * reflColorMult * 0.03 * (1 - k) + specular * alpha;
  return float4(max(add, 0), 1);
}
