// Section 268d/268e/268i: latch CSP's car _cbRainParams (b5) into a 17x1 float canvas, only when b5 is this car's.
// b5 is shared (particles, trees, wipers, weather sprites, instruments ...): at a Lua callback it holds whatever drew
// last. The car pass's extTransform maps camera-relative positions into the car's rain space. 268e: that rain space
// is not plain car space: its rotation carries the airflow / inertia tilt (the flow direction), so the check must not
// require car up = rain +Y. It is this car's when
//   - the images of the car's side / up / look (world) under extTransform are orthogonal and of equal length, and
//   - the car origin (camera-relative, main camera) maps near the rain-space origin,
// and the wind values look sane (unit rotations and directions). Otherwise the texel is discarded: the canvas keeps
// the last good values. Texels: 0 = b5 reg 12 (extRotate0, extRotate1), 1 = reg 13 (rainMult, streamMult, heatingK,
// rotateMix), 2 = (extDir0, frame), 3 = (extDir1, extCarWetness), 4..7 = regs 16..19 (extShadowTransformG),
// 8..10 = rain-space images of car side / up / look (Q, with the transform's scale), 11 = diagnostics
// (tilt of rain +Y from car up in degrees, car origin offset in m, rotate0 angle, rotate1 angle in degrees).

cbuffer _cbRainParamsLatch : register(b5) {
  float4 rT0, rT1, rT2, rT3;    // extTransform
  float4 rM0, rM1, rM2, rM3;    // extMaskTransformG
  float4 rW0, rW1, rW2, rW3;    // extCarWetnessTransformC
  float4 r12;                    // extRotate0, extRotate1
  float4 r13;                    // extRainMult, extStreamMult, extRainHeatingK, extRotateMix
  float4 r14;                    // extDir0, extCarWetness
  float4 r15;                    // extDir1, extPuddleAmount
  float4 rS0, rS1, rS2, rS3;    // extShadowTransformG
}

float3 rfxImage(float3 v) { return float3(dot(v, rT0.xyz), dot(v, rT1.xyz), dot(v, rT2.xyz)); }

float4 main(PS_IN pin) {
  float3 tSide = rfxImage(gRfxCarSide);
  float3 tUp = rfxImage(gRfxCarUp);
  float3 tLook = rfxImage(gRfxCarLook);
  // 268j: with CSP "Origin shift" one of the Lua positions can be in shifted graphics space (F6: offset = |originShift|,
  // 307 m), so the car origin is tried as is and shifted both ways; the closest counts
  float3 tPos = 1e9;
  [unroll] for (int k = -1; k <= 1; ++k) {
    float4 q = float4(gRfxCarPosC + k * gRfxOriginShift, 1);
    float3 tp = float3(dot(q, rT0), dot(q, rT1), dot(q, rT2));
    if (length(tp) < length(tPos)) tPos = tp;
  }
  float scale = length(tUp);
  float ls = length(tSide), ll = length(tLook);
  // 268f: each check is a bit
  float sc = max(scale, 1e-6);
  uint fail = 0;
  if (!(scale > 0.01 && scale < 100)) fail |= 1;
  if (!(abs(ls / sc - 1) < 0.03 && abs(ll / sc - 1) < 0.03)) fail |= 2;
  if (!(abs(dot(tSide, tUp)) < 0.03 * sc * sc && abs(dot(tUp, tLook)) < 0.03 * sc * sc
    && abs(dot(tSide, tLook)) < 0.03 * sc * sc)) fail |= 4;
  // 268k: in F6 the last car rain draw before our hooks can be a pass with another camera: extTransform is this
  // object's but camera-relative to that camera. The rain values are per object, not per camera, so the set is also
  // taken when its rotation matches within gRfxOrientMin (0.9995, ~1.8 deg; 268r)
  float3 nS = tSide / max(ls, 1e-6), nU = tUp / sc, nL = tLook / max(ll, 1e-6);
  bool orientMatch = abs(nS.x) > gRfxOrientMin && nU.y > gRfxOrientMin && abs(nL.z) > gRfxOrientMin;
  bool originOk = length(tPos) / sc < gRfxMaxOffset;
  if (!originOk && !orientMatch) fail |= 8;
  if (!(abs(length(r12.xy) - 1) < 0.05 && abs(length(r12.zw) - 1) < 0.05)) fail |= 16;
  if (!(r13.x >= 0 && r13.x < 100 && r13.y >= 0 && r13.y < 100 && r13.w >= 0 && r13.w <= 1)) fail |= 32;
  if (!(all(isfinite(r13)) && all(isfinite(rS0)) && all(isfinite(rS3)) && all(isfinite(rT3))
    && all(isfinite(r14)) && all(isfinite(r15)))) fail |= 64;
  // 268h: the car has more than one rain-param set: the body (unit extDir0/1, streamMult > 0, origin offset 0) and
  // objects without running water (extDir0/1 = 0, streamMult 0, offset ~0.7 m). The latter switch the streaks off
  // (bigMult x saturate(extStreamMult)), so only the set with flow directions is taken
  if (!(length(r14.xyz) > 0.5 && length(r15.xyz) > 0.5)) fail |= 128;
  if (fail != 0) discard;
  // 268i: 17 texels; 12..16 = the frame each hook last took b5 (track.opaque, root.opaque, track.transparent,
  // root.transparent, smoke): only this try's own texel is written
  uint i = (uint)min(pin.Tex.x * 17, 16.99);
  if (i >= 12) {
    if (i - 12 == (uint)(gRfxTagIdx + 0.5)) return float4(gRfxFrame, 0, 0, 0);
    discard;
  }
  if (i == 0) return r12;
  if (i == 1) return r13;
  if (i == 2) return float4(r14.xyz, gRfxFrame);
  if (i == 3) return float4(r15.xyz, r14.w);
  if (i == 4) return rS0;
  if (i == 5) return rS1;
  if (i == 6) return rS2;
  if (i == 7) return rS3;
  // 268q: Q is stored normalized (the rain-space scale of a car set is 1; a scaled helmet set is not)
  bool useQ = originOk || orientMatch;
  if (i == 8) return float4(useQ ? nS : float3(1, 0, 0), 0);
  if (i == 9) return float4(useQ ? nU : float3(0, 1, 0), 0);
  if (i == 10) return float4(useQ ? nL : float3(0, 0, 1), 0);
  return float4(degrees(acos(saturate(tUp.y / scale))), length(tPos) / scale,
    degrees(atan2(r12.x, r12.y)), degrees(atan2(r12.z, r12.w)));
}
