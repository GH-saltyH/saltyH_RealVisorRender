// chunks: ['RDEF', 'ISGN', 'OSGN', 'SHEX', 'STAT']
// res samLinear type=3 dim=0 bind=0 count=1
// res samShadow type=3 dim=0 bind=1 count=1
// res samLinearSimple type=3 dim=0 bind=5 count=1
// res samLinearBorder0 type=3 dim=0 bind=6 count=1
// res samLinearBorder1 type=3 dim=0 bind=7 count=1
// res samLinearClamp type=3 dim=0 bind=8 count=1
// res txDiffuse type=2 dim=4 bind=0 count=1
// res txNormal type=2 dim=4 bind=1 count=1
// res txMaps type=2 dim=4 bind=2 count=1
// res txDetail type=2 dim=4 bind=3 count=1
// res txDamage type=2 dim=4 bind=4 count=1
// res txDust type=2 dim=4 bind=5 count=1
// res txDamageMask type=2 dim=4 bind=6 count=1
// res txStickers type=2 dim=4 bind=7 count=1
// res txStickersMaps type=2 dim=4 bind=8 count=1
// res txCube type=2 dim=9 bind=13 count=1
// res txShadowArray type=2 dim=5 bind=14 count=1
// res txCloudShadow type=2 dim=4 bind=15 count=1
// res txAO type=2 dim=4 bind=17 count=1
// res txNoise type=2 dim=4 bind=20 count=1
// res txColorShadow type=2 dim=4 bind=22 count=1
// res txRainDrops type=2 dim=4 bind=27 count=1
// res txRainStreaks type=2 dim=4 bind=28 count=1
// res txRainShadow type=2 dim=5 bind=29 count=1
// res txRainTiny type=2 dim=4 bind=30 count=1
// res cbCamera type=0 dim=0 bind=0 count=1
// res cbPerObject type=0 dim=0 bind=1 count=1
// res cbLighting type=0 dim=0 bind=2 count=1
// res cbShadowMaps type=0 dim=0 bind=3 count=1
// res cbMaterial type=0 dim=0 bind=4 count=1
// res _cbRainParams type=0 dim=0 bind=5 count=1
// res _cbExtLighting type=0 dim=0 bind=7 count=1
// res _cbColorAmbientOcclusion type=0 dim=0 bind=13 count=1
// cbuffer cbMaterial size=240
//    +0 ksAmbient (4)
//    +4 ksDiffuse (4)
//    +8 ksSpecular (4)
//    +12 ksSpecularEXP (4)
//    +16 ksEmissive (12) unused
//    +28 ksAlphaRef (4) unused
//    +32 extFlags (4)
//    +36 extExtraSharpLocalReflections (4) unused
//    +40 fresnelC (4)
//    +44 fresnelEXP (4)
//    +48 fresnelMaxLevel (4)
//    +52 isAdditive (4)
//    +64 damageZones (16)
//    +80 extColoredReflection (4) unused
//    +84 extColoredReflectionNorm (4) unused
//    +88 extColoredBaseReflection (4) unused
//    +92 useDetail (4)
//    +96 detailUVMultiplier (4)
//    +100 shadowBiasMult (4)
//    +104 dirt (4)
//    +108 sunSpecular (4)
//    +112 sunSpecularEXP (4)
//    +116 extClearCoatSpecular (4)
//    +128 extClearCoatTint (12)
//    +140 extClearCoatThickness (4)
//    +144 extClearCoatIntensity (4)
//    +148 extClearCoatIOR (4)
//    +152 extClearCoarMask (4)
//    +156 extStickersMode_uint (4)
//    +160 extSpecColor (12)
//    +172 extPearlSpecular (4)
//    +176 extColoredSpecular (4)
//    +180 stAmbientSpec (4)
//    +184 stAmbientEXP (4)
//    +188 extCarPaintFlags_uint (4)
//    +192 extEffectsMask (4)
//    +196 extFlakesK (4)
//    +200 extColoredReflections (4)
//    +204 extDiffuseSmoothnessFrom (4)
//    +208 extDiffuseSmoothnessTo (4)
//    +212 extNormalizeAO (4)
//    +216 extSecondaryReflectionLayer (4)
//    +220 seasonAutumn (4) unused
//    +224 seasonWinter (4) unused
// cbuffer cbCamera size=320
//    +0 ksView_base (64) unused
//    +64 ksProjection_base (64) unused
//    +128 ksMVPInverse (64) unused
//    +192 ksCameraPosition (12)
//    +204 extCameraTangent (4) unused
//    +208 ksNearPlane (4) unused
//    +212 ksFarPlane (4) unused
//    +216 ksFOV (4) unused
//    +220 ksDofFactor (4) unused
//    +224 extScreenSize (16)
//    +240 ksViewProjPrev (64) unused
//    +304 extAltCameraPosition (12)
//    +316 extAltCameraThreshold (4)
// cbuffer cbPerObject size=80
//    +0 ksWorld (64) unused
//    +64 vaoSecondaryMix (4) unused
//    +68 perObjAmbientMultiplier (4)
//    +72 extMotionStencil (4) unused
//    +76 _cbPerObject_pad0 (4) unused
// cbuffer cbLighting size=528
//    +0 ksLightDirection (16)
//    +16 ksAmbientColor_sky0 (16)
//    +32 ksLightColor (16)
//    +48 ksHorizonColor (16)
//    +64 ksZenithColor (16)
//    +80 ksExposure (4) unused
//    +84 ksScreenWidth (4) unused
//    +88 ksScreenHeight (4) unused
//    +92 ksFogLinear (4) unused
//    +96 ksFogBlend (4) unused
//    +100 ksFogColor (12)
//    +112 ksCloudCover (4) unused
//    +116 ksCloudCutoff (4) unused
//    +120 ksCloudColor (4) unused
//    +124 ksCloudOffset (4) unused
//    +128 ksMinExposure (4) unused
//    +132 ksMaxExposure (4) unused
//    +136 ksDofFocus (4) unused
//    +140 ksDofRange (4) unused
//    +144 ksSaturation (4) unused
//    +148 ksGameTime (4) unused
//    +152 extSceneRain (4)
//    +156 extSceneWetness (4)
//    +160 extSceneWater (4) unused
//    +164 extFrameTime (4) unused
//    +168 extVaoMode (4)
//    +172 extMSAA (4) unused
//    +176 extFogConstantPiece (4) unused
//    +180 extFogBacklitMult (4)
//    +184 extFogBacklitExp (4)
//    +188 extFogExp (4) unused
//    +192 extAdditionalAmbientColor (12)
//    +204 extPhotoElBoost_mirageMult (4) unused
//    +208 extAdditionalAmbientDir (12)
//    +220 extAdditionalAmbient_mix (4)
//    +224 extBaseAmbient (12)
//    +236 extLODDistanceMult (4)
//    +240 extSpecularColor (12)
//    +252 extSunSpecularMult (4)
//    +256 extWindVel (8) unused
//    +264 extWindSpeed (4) unused
//    +268 extWindWave (4) unused
//    +272 extWindSpeedPrev (4) unused
//    +276 extWindWavePrev (4) unused
//    +280 extGlowBrightness_extForceEmissive (4) unused
//    +284 extLambertGamma_inner (4)
//    +288 extEmissiveMults (16) unused
//    +304 extIBLAmbient (4)
//    +308 extIBLAmbientBaseThreshold (4)
//    +312 extIBLAmbientBrightness (4)
//    +316 extIBLAmbientSaturation (4)
//    +320 extVAOMult (4) unused
//    +324 extVAOAdd (4) unused
//    +328 extVAOExp (4) unused
//    +332 extCloudShadowOpacity (4)
//    +336 extCloudShadowMatrix (64)
//    +400 p_extCPLDir (12)
//    +412 p_extCPLFactor (4)
//    +416 extDirLook (12) unused
//    +428 extFogAtmosphere (4)
//    +432 extDirUp (12) unused
//    +444 extPad_screenMode_frameNum_A2COffset (4) unused
//    +448 extSceneOffset (12) unused
//    +460 extTiltBias_extGrassFx12RangeInv (4) unused
//    +464 extWindWater (8) unused
//    +472 extFresnelGamma (4)
//    +476 _extPad (4) unused
//    +480 ksAmbientColor_sky1 (12)
//    +492 ksAmbientColor_sky1_mix (4)
//    +496 extExtraAoAmbientColor (12)
//    +508 extExtraAoAmbientColor_exp (4)
//    +512 extWindVelPrev (8) unused
//    +520 _extPad_actuallyEmpty (8) unused
// cbuffer cbShadowMaps size=240
//    +0 ksShadowMatrix0 (64) unused
//    +64 bias (12) unused
//    +76 pixelSize (4)
//    +80 shadowR1 (4)
//    +84 shadowPos (12)
//    +96 shadowR2 (4)
//    +100 shadowsTransitionWeight (12)
//    +112 shadowsMatrixModifier1A (12)
//    +124 reflectionsTweak (4)
//    +128 shadowsMatrixModifier1M (12)
//    +140 shadowReflectionOcclusion (4)
//    +144 shadowsMatrixModifier2A (12)
//    +156 extShadowsOpacityMult (4)
//    +160 shadowsMatrixModifier2M (12)
//    +172 realTextureSize (4)
//    +176 shadowsMatrixModifier3A (12)
//    +188 realTextureSizeSqr2 (4) unused
//    +192 shadowsMatrixModifier3M (12)
//    +204 sceneShadowOpacity (4)
//    +208 shadowsBias (16)
//    +224 shadowsDistanceSqrInv (16)
// cbuffer _cbColorAmbientOcclusion size=80
//    +0 extCaoBias (4)
//    +4 _extCaoPad (12) unused
//    +16 extCaoUV (64)
// cbuffer _cbRainParams size=1168
//    +0 extTransform (64) unused
//    +64 extMaskTransformG (64) unused
//    +128 extCarWetnessTransformC (64) unused
//    +192 extRotate0 (8)
//    +200 extRotate1 (8)
//    +208 extRainMult (4)
//    +212 extStreamMult (4)
//    +216 extRainHeatingK (4) unused
//    +220 extRotateMix (4)
//    +224 extDir0 (12)
//    +236 extCarWetness (4) unused
//    +240 extDir1 (12)
//    +252 extPuddleAmount (4) unused
//    +256 extShadowTransformG (64)
//    +320 extReliefTransformW (64) unused
//    +384 extPuddleIndex (784) unused
// cbuffer _cbExtLighting size=15408
//    +0 gNoLightAt (32)
//    +32 gNoLightEdgeA (8)
//    +40 gNoLightEdgeB (8)
//    +48 gLightBVHNodeData (5120)
//    +5168 gLightsData (10240)
// ISGN | SV_POSITION0 r0 sv1 maskf; TEXCOORD0 r1 sv0 mask7; TEXCOORD21 r1 sv0 mask8; TEXCOORD1 r2 sv0 mask7; TEXCOORD22 r2 sv0 mask8; TEXCOORD2 r3 sv0 mask3; TEXCOORD20 r3 sv0 mask4; TEXCOORD8 r3 sv0 mask8; TEXCOORD3 r4 sv0 maskf; TEXCOORD6 r5 sv0 mask7; OCCLUSION0 r5 sv0 mask8; TEXCOORD7 r6 sv0 mask7; COLOR0 r7 sv0 mask1; POSITION2 r8 sv0 mask7; NORMAL2 r9 sv0 mask7
// OSGN | SV_Target0 r0 sv0 maskf
ps_5_0
dcl_globalFlags 0x1
dcl_immediateConstantBuffer { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0.0362914, -0.672988, 0.673966, 0, 0.260494, 0.381918, 0.462298, 0, -0.827618, 0.131022, 0.837925, 0 }
dcl_constantbuffer cb4[14]
dcl_constantbuffer cb0[20]
dcl_constantbuffer cb1[5]
dcl_constantbuffer cb2[32]
dcl_constantbuffer cb3[15]
dcl_constantbuffer cb13[4]
dcl_constantbuffer cb5[19]
dcl_constantbuffer cb7[963] dynamicIndexed
dcl_sampler s0
dcl_sampler s1 comparison
dcl_sampler s5
dcl_sampler s6
dcl_sampler s7
dcl_sampler s8
dcl_resource_texture2d (float) t0
dcl_resource_texture2d (float) t1
dcl_resource_texture2d (float) t2
dcl_resource_texture2d (float) t3
dcl_resource_texture2d (float) t4
dcl_resource_texture2d (float) t5
dcl_resource_texture2d (float) t6
dcl_resource_texture2d (float) t7
dcl_resource_texture2d (float) t8
dcl_resource_texturecube (float) t13
dcl_resource_texture2darray (float) t14
dcl_resource_texture2d (float) t15
dcl_resource_texture2d (float) t17
dcl_resource_texture2d (float) t20
dcl_resource_texture2d (float) t22
dcl_resource_texture2d (float) t27
dcl_resource_texture2d (float) t28
dcl_resource_texture2darray (float) t29
dcl_resource_texture2d (float) t30
dcl_input_ps_siv v0.xy sv1
dcl_input_ps linear v1.xyz
dcl_input_ps linear v1.w
dcl_input_ps linear v2.xyz
dcl_input_ps linear v2.w
dcl_input_ps linear v3.xy
dcl_input_ps linear v3.z
dcl_input_ps linear v3.w
dcl_input_ps linear v4.xyz
dcl_input_ps linear v5.xyz
dcl_input_ps linear v5.w
dcl_input_ps linear v6.xyz
dcl_input_ps linear centroid v7.x
dcl_input_ps linear v8.xyz
dcl_input_ps linear v9.xyz
dcl_output o0
dcl_temps 40
dcl_indexableTemp x0[4], 4
dp3 r0.x, v2.xyzx, v2.xyzx
rsq r0.y, r0.x
mul r1.xyz, r0.yyyy, v2.xyzx
dp3 r0.z, v1.xyzx, v1.xyzx
rsq r0.z, r0.z
mul r2.xyz, r0.zzzz, v1.xyzx
dp3 r0.w, v5.xyzx, v5.xyzx
rsq r0.w, r0.w
mul r3.xyz, r0.wwww, v5.xyzx
dp3 r0.w, v6.xyzx, v6.xyzx
rsq r0.w, r0.w
mul r4.xyz, r0.wwww, v6.xyzx
eq r5.xyz, cb2[10].zzzz, l(3, 4, 5, 0)
movc r0.w, r5.x, l(1), v7.x
mul r5.xw, v0.xxxy, cb0[14].zzzw
sample_l r6, r5.xwxx, t17, s0, l(0)
add r7.y, -r6.x, l(1)
min r1.w, r0.w, r7.y
mad_sat r3.w, r1.w, l(3), l(-1)
dp3 r4.w, r2.xyzx, cb2[0].xyzx
mov r8.xyz, v2.xyzx
mov r8.w, l(1)
dp4 r9.x, r8, cb2[21]
dp4 r9.y, r8, cb2[22]
sample_l r5.x, r9.xyxx, t15, s8, l(0)
mad_sat r5.x, -r5.x, cb2[20].w, l(1)
dp3 r5.w, r2.xyzx, -cb2[0].xyzx
mul r5.w, r5.w, l(50)
max r5.w, r5.w, l(0)
mad r8.xyz, v4.xyzx, cb3[8].xyzx, cb3[7].xyzx
mad r9.xyz, v4.xyzx, cb3[10].xyzx, cb3[9].xyzx
mad r10.xyz, v4.xyzx, cb3[12].xyzx, cb3[11].xyzx
lt r7.zw, |v4.xxxy|, l(0, 0, 1, 1)
and r6.x, r7.w, r7.z
lt r7.zw, |r8.xxxy|, l(0, 0, 1, 1)
and r7.z, r7.w, r7.z
lt r11.xy, |r9.xyxx|, l(1, 1, 0, 0)
and r7.w, r11.y, r11.x
lt r11.xy, |r10.xyxx|, l(1, 1, 0, 0)
and r8.w, r11.y, r11.x
movc r8.w, r8.w, l(3), l(-1)
movc r7.w, r7.w, l(2), r8.w
movc r7.z, r7.z, l(1), r7.w
movc r6.x, r6.x, l(0), r7.z
ieq r7.z, r6.x, l(-1)
if_nz r7.z
min r7.z, r3.w, r5.w
mul r7.z, r5.x, r7.z
else 
add r7.w, cb4[6].y, l(1)
add r8.w, -|r4.w|, l(1)
mul r8.w, r8.w, r8.w
max r8.w, r8.w, l(0.1)
mul r7.w, r7.w, r8.w
mov x0[0].xyz, v4.xyzx
mov x0[1].xyz, r8.xyzx
mov x0[2].xyz, r9.xyzx
mov x0[3].xyz, r10.xyzx
mov r8.xyz, x0[r6.x].xyzx
dp4 r8.w, cb3[13], icb[r6.x]
itof r9.z, r6.x
mad r8.z, -r7.w, r8.w, r8.z
mad r10.xy, r8.xyxx, l(0.5, -0.5, 0, 0), l(0.5, 0.5, 0, 0)
mad r10.xy, r10.xyxx, cb3[10].wwww, l(0.5, 0.5, 0, 0)
round_ni r10.zw, r10.xxxy
add r10.xy, -r10.zwzz, r10.xyxx
add r10.zw, r10.zzzw, l(0, 0, -0.5, -0.5)
mul r11.xy, r10.zwzz, cb3[4].wwww
mul_sat r8.w, r8.z, l(40)
add r9.w, -r8.z, l(1)
mul_sat r9.w, r9.w, l(40)
mul r8.w, r8.w, r9.w
mul r8.w, r8.w, cb3[9].w
mad r11.zw, -r10.yyyx, l(0, 0, 3, 3), l(0, 0, 4, 4)
mad r12.xy, r10.xyxx, l(3, 3, 0, 0), l(1, 1, 0, 0)
mad r12.zw, -r10.xxxy, l(0, 0, 2, 2), l(0, 0, 3, 3)
div r12.zw, r12.zzzw, r11.wwwz
add r13.xy, r10.xyxx, l(3, 3, 0, 0)
div r10.xy, r10.xyxx, r12.xyxx
add r14.xw, r12.zzzw, l(-2, 0, 0, -2)
mul r14.yz, r13.yyxy, l(0, 0.142857, 0.142857, 0)
add r13.xy, r10.xyxx, l(2, 2, 0, 0)
mul r9.w, r11.z, r11.w
mul r15, r14.xwzw, cb3[4].wwww
mad r9.xy, r10.zwzz, cb3[4].wwww, r15.xyxx
sample_c_lz r10.x, r9.xyzx, t14.xxxx, s1, r8.z
mul r12.zw, r11.zzzw, l(0, 0, 7, 7)
mad r9.xy, r10.zwzz, cb3[4].wwww, r15.zwzz
sample_c_lz r10.y, r9.xyzx, t14.xxxx, s1, r8.z
mul r10.y, r10.y, r12.z
mad r9.w, r9.w, r10.x, r10.y
mul r10.xy, r11.zwzz, r12.xyxx
mov r13.zw, r14.wwwy
mul r15, r13.xzxw, cb3[4].wwww
mad r9.xy, r10.zwzz, cb3[4].wwww, r15.xyxx
sample_c_lz r11.z, r9.xyzx, t14.xxxx, s1, r8.z
mad r9.w, r10.x, r11.z, r9.w
mul r16, r14.xyzy, cb3[4].wwww
mad r9.xy, r10.zwzz, cb3[4].wwww, r16.xyxx
sample_c_lz r10.x, r9.xyzx, t14.xxxx, s1, r8.z
mad r9.w, r12.w, r10.x, r9.w
mad r9.xy, r10.zwzz, cb3[4].wwww, r16.zwzz
sample_c_lz r10.x, r9.xyzx, t14.xxxx, s1, r8.z
mad r9.w, r10.x, l(49), r9.w
mul r11.zw, r12.xxxy, l(0, 0, 7, 7)
mad r9.xy, r10.zwzz, cb3[4].wwww, r15.zwzz
sample_c_lz r10.x, r9.xyzx, t14.xxxx, s1, r8.z
mad r9.w, r11.z, r10.x, r9.w
mov r14.y, r13.y
mul r14, r14.xyzy, cb3[4].wwww
mad r9.xy, r10.zwzz, cb3[4].wwww, r14.xyxx
sample_c_lz r10.x, r9.xyzx, t14.xxxx, s1, r8.z
mad r9.w, r10.y, r10.x, r9.w
mad r9.xy, r10.zwzz, cb3[4].wwww, r14.zwzz
sample_c_lz r10.x, r9.xyzx, t14.xxxx, s1, r8.z
mad r9.w, r11.w, r10.x, r9.w
mul r10.x, r12.y, r12.x
mad r9.xy, r13.xyxx, cb3[4].wwww, r11.xyxx
sample_c_lz r8.z, r9.xyzx, t14.xxxx, s1, r8.z
mad r8.z, r10.x, r8.z, r9.w
mad r8.z, r8.z, l(0.00694444), l(-1)
mad r8.z, r8.w, r8.z, l(1)
max r8.x, |r8.y|, |r8.x|
dp4 r8.y, cb3[14], icb[r6.x]
mad_sat r8.y, r0.x, r8.y, l(-1)
mad_sat r8.x, r8.x, l(5), l(-4)
ine r8.w, r6.x, l(3)
ne r9.x, l(0, 0, 0, 0), r8.y
and r8.w, r8.w, r9.x
if_nz r8.w
iadd r8.w, r6.x, l(1)
mov r9.xyz, x0[r8.w].xyzx
add r9.w, -r8.x, l(1)
dp3 r6.x, cb3[6].yzwy, icb[r6.x].xyzx
max r10.x, |r9.y|, |r9.x|
add r10.x, -r10.x, l(1)
max r10.x, r10.x, l(0)
mul r10.x, r8.x, r10.x
mul r10.y, r8.y, r10.x
mad r6.x, r9.w, r6.x, r10.x
div r6.x, r10.y, r6.x
ne r9.w, l(0, 0, 0, 0), r6.x
if_nz r9.w
dp4 r9.w, cb3[13], icb[r8.w]
itof r10.z, r8.w
mad r7.w, -r7.w, r9.w, r9.z
mad r9.xy, r9.xyxx, l(0.5, -0.5, 0, 0), l(0.5, 0.5, 0, 0)
mad r9.xy, r9.xyxx, cb3[10].wwww, l(0.5, 0.5, 0, 0)
round_ni r9.zw, r9.xxxy
add r9.xy, -r9.zwzz, r9.xyxx
add r9.zw, r9.zzzw, l(0, 0, -0.5, -0.5)
mul r11.xy, r9.zwzz, cb3[4].wwww
mul_sat r8.w, r7.w, l(40)
add r10.w, -r7.w, l(1)
mul_sat r10.w, r10.w, l(40)
mul r8.w, r8.w, r10.w
mul r8.w, r8.w, cb3[9].w
mad r11.zw, -r9.yyyx, l(0, 0, 3, 3), l(0, 0, 4, 4)
mad r12.xy, r9.xyxx, l(3, 3, 0, 0), l(1, 1, 0, 0)
mad r12.zw, -r9.xxxy, l(0, 0, 2, 2), l(0, 0, 3, 3)
div r12.zw, r12.zzzw, r11.wwwz
add r13.xy, r9.xyxx, l(3, 3, 0, 0)
div r9.xy, r9.xyxx, r12.xyxx
add r14.xw, r12.zzzw, l(-2, 0, 0, -2)
mul r14.yz, r13.yyxy, l(0, 0.142857, 0.142857, 0)
add r13.xy, r9.xyxx, l(2, 2, 0, 0)
mul r9.x, r11.z, r11.w
mul r15, r14.xwzw, cb3[4].wwww
mad r10.xy, r9.zwzz, cb3[4].wwww, r15.xyxx
sample_c_lz r9.y, r10.xyzx, t14.xxxx, s1, r7.w
mul r12.zw, r11.zzzw, l(0, 0, 7, 7)
mad r10.xy, r9.zwzz, cb3[4].wwww, r15.zwzz
sample_c_lz r10.w, r10.xyzx, t14.xxxx, s1, r7.w
mul r10.w, r10.w, r12.z
mad r9.x, r9.x, r9.y, r10.w
mul r11.zw, r11.zzzw, r12.xxxy
mov r13.zw, r14.wwwy
mul r15, r13.xzxw, cb3[4].wwww
mad r10.xy, r9.zwzz, cb3[4].wwww, r15.xyxx
sample_c_lz r9.y, r10.xyzx, t14.xxxx, s1, r7.w
mad r9.x, r11.z, r9.y, r9.x
mul r16, r14.xyzy, cb3[4].wwww
mad r10.xy, r9.zwzz, cb3[4].wwww, r16.xyxx
sample_c_lz r9.y, r10.xyzx, t14.xxxx, s1, r7.w
mad r9.x, r12.w, r9.y, r9.x
mad r10.xy, r9.zwzz, cb3[4].wwww, r16.zwzz
sample_c_lz r9.y, r10.xyzx, t14.xxxx, s1, r7.w
mad r9.x, r9.y, l(49), r9.x
mul r12.zw, r12.xxxy, l(0, 0, 7, 7)
mad r10.xy, r9.zwzz, cb3[4].wwww, r15.zwzz
sample_c_lz r9.y, r10.xyzx, t14.xxxx, s1, r7.w
mad r9.x, r12.z, r9.y, r9.x
mov r14.y, r13.y
mul r14, r14.xyzy, cb3[4].wwww
mad r10.xy, r9.zwzz, cb3[4].wwww, r14.xyxx
sample_c_lz r9.y, r10.xyzx, t14.xxxx, s1, r7.w
mad r9.x, r11.w, r9.y, r9.x
mad r10.xy, r9.zwzz, cb3[4].wwww, r14.zwzz
sample_c_lz r9.y, r10.xyzx, t14.xxxx, s1, r7.w
mad r9.x, r12.w, r9.y, r9.x
mul r9.y, r12.y, r12.x
mad r10.xy, r13.xyxx, cb3[4].wwww, r11.xyxx
sample_c_lz r7.w, r10.xyzx, t14.xxxx, s1, r7.w
mad r7.w, r9.y, r7.w, r9.x
mad r7.w, r7.w, l(0.00694444), l(-1)
mad r7.w, r8.w, r7.w, l(1)
add r7.w, -r8.z, r7.w
mad r8.z, r6.x, r7.w, r8.z
endif 
else 
mad r6.x, r8.y, r8.x, l(-0.9)
mul r6.x, r6.x, l(10)
max r6.x, r6.x, l(0)
add r3.w, r3.w, -r8.z
mad r8.z, r6.x, r3.w, r8.z
endif 
min r3.w, r5.w, r8.z
mul r7.z, r3.w, r5.x
endif 
add r8.xyz, -cb0[12].xyzx, cb0[19].xyzx
lt r3.w, v0.x, cb0[19].w
and r5.x, r3.w, l(1)
mad r8.xyz, r8.xyzx, r5.xxxx, v2.xyzx
add r9.xyz, r8.xyzx, -cb3[5].yzwy
dp3 r5.x, r9.xyzx, r9.xyzx
mad_sat r5.x, r5.x, cb3[5].x, cb3[6].x
add r5.w, r5.x, l(-1)
mad r5.w, cb3[12].w, r5.w, l(1)
sample r9, v3.xyxx, t6, s0
sample r10, v3.xyxx, t4, s0
dp4 r6.x, r9, cb4[4]
max r6.x, r6.x, v2.w
mul_sat r7.w, r10.w, r6.x
sample r9, v3.xyxx, t0, s0
sample r11, v3.xyxx, t2, s0
max r8.w, r9.z, r9.y
max r8.w, r8.w, r9.x
max r8.w, r8.w, l(0.05)
add r8.w, r8.w, l(-1)
mad r8.w, cb4[13].y, r8.w, l(1)
div r9.xyz, r9.xyzx, r8.wwww
and r12.xy, cb4[11].wwww, l(4, 2, 0, 0)
movc r6.x, r12.x, l(1), r6.x
sample r13, v3.xyxx, t1.xwyz, s5
mad r12.xzw, r13.xxwz, l(2, 0, 2, 2), l(-1, 0, -1, -1)
dp3 r10.w, r12.xzwx, r12.xzwx
rsq r10.w, r10.w
mul r12.xzw, r10.wwww, r12.xxzw
mul r14.xyz, r2.xyzx, r12.zzzz
mad r3.xyz, r3.xyzx, r12.xxxx, r14.xyzx
mad r3.xyz, r4.xyzx, r12.wwww, r3.xyzx
dp3 r4.x, r3.xyzx, r3.xyzx
rsq r4.x, r4.x
mad r3.xyz, r3.xyzx, r4.xxxx, -r2.xyzx
mad r14.xyz, r6.xxxx, r3.xyzx, r2.xyzx
ne r3.x, l(0, 0, 0, 0), cb4[5].w
if_nz r3.x
and r3.x, cb4[11].w, l(1)
if_nz r3.x
mul r3.xy, v3.xyxx, cb4[6].xxxx
mul r4.xy, r3.xyxx, l(0.05, 0.05, 0, 0)
sample r3.z, r4.xyxx, t20.yzxw, s0
deriv_rtx_coarse r4.xy, r3.xyxx
mul r4.xy, r4.xyxx, l(0.8, 0.8, 0, 0)
deriv_rty_coarse r3.xy, r3.xyxx
mul r3.xyz, r3.xyzx, l(0.8, 0.8, 8, 0)
round_ni r4.z, r3.z
frc r3.z, r3.z
mul r12.xz, r4.zzzz, l(3, 0, 7, 0)
sincos r12.xz, null, r12.xxzx
add r4.z, r4.z, l(1)
mul r13.zw, r4.zzzz, l(0, 0, 3, 7)
sincos r13.zw, null, r13.zzzw
mad r12.xz, v3.xxyx, cb4[6].xxxx, r12.xxzx
sample_d r15, r12.xzxx, t3, s0, r4.xyxx, r3.xyxx
mad r12.xz, v3.xxyx, cb4[6].xxxx, r13.zzwz
sample_d r16, r12.xzxx, t3, s0, r4.xyxx, r3.xyxx
add r17, r15, -r16
dp4 r3.x, r17, l(1, 1, 1, 1)
mad r3.x, -r3.x, l(0.1), r3.z
add r3.x, r3.x, l(-0.2)
mul_sat r3.x, r3.x, l(1.66667)
mad r3.y, r3.x, l(-2), l(3)
mul r3.x, r3.x, r3.x
mul r3.x, r3.x, r3.y
add r16, -r15, r16
mad r15, r3.xxxx, r16, r15
else 
mul r3.xy, v3.xyxx, cb4[6].xxxx
sample_b r15, r3.xyxx, t3, s0, l(-0.5)
endif 
add r3.x, -r9.w, l(1)
mad r16, r15, r9, -r9
mad r9, r3.xxxx, r16, r9
add r3.x, -r9.w, l(1)
add r3.y, r15.w, l(-1)
mad r13.x, r3.x, r3.y, l(1)
else 
mov r13.x, l(1)
endif 
and r3.xy, cb4[9].wwww, l(64, 63, 0, 0)
mul r4.y, r13.y, r13.x
mov r4.x, l(1)
movc r3.xz, r3.xxxx, r4.xxyx, r13.yyxy
add r4.xy, -r3.zzzz, l(1, 4, 0, 0)
mad r4.x, cb4[12].y, r4.x, r3.z
mul r11.x, r4.x, r11.x
if_nz r3.y
mov r13.x, v3.z
mov r13.y, v1.w
sample r15, r13.xyxx, t7, s0
add r12.xzw, -r9.xxyz, r15.xxyz
mad r12.xzw, r15.wwww, r12.xxzw, r9.xxyz
and r4.xz, cb4[9].wwww, l(2, 0, 4, 0)
add r3.y, -r9.w, l(1)
mad r3.y, r15.w, r3.y, r9.w
movc r9.w, r4.x, r3.y, r9.w
if_nz r4.z
sample r13, r13.xyxx, t8, s0
add r13.xyz, -r11.xyzx, r13.xyzx
mad r11.xyz, r13.wwww, r13.xyzx, r11.xyzx
endif 
else 
mov r12.xzw, r9.xxyz
endif 
mul_sat r3.y, v5.w, l(1.25)
and r13, cb4[2].xxxx, l(16, 512, 8192, 2048)
sqrt r4.x, r0.x
mul r4.z, r4.x, cb2[14].w
lt r6.x, l(0.4), |r2.y|
movc r6.x, r6.x, l(30), l(20)
div r6.x, r4.z, r6.x
lt r10.w, l(1), r6.x
if_nz r10.w
mov r15.xyz, r2.xyzx
mov r16.xy, l(0, 0, 0, 0)
mov r10.w, cb2[9].w
else 
dp3 r15.w, v9.xyzx, v9.xyzx
rsq r15.w, r15.w
mul r17.xyz, r15.wwww, v9.xyzx
add r18.xyz, v2.xyzx, cb0[12].xyzx
add r19.xy, v5.wwww, l(-1, -0.2, 0, 0)
mul_sat r15.w, r19.y, l(1.25)
mov_sat r19.x, r19.x
movc r18.w, r13.x, l(0.5), l(0.75)
mul r20.xyz, r18.wwww, v8.xzyx
mad r18.xyz, r2.xyzx, l(0.2, 0.2, 0.2, 0), r18.xyzx
mov r18.w, l(1)
dp4 r21.x, r18, cb5[16]
dp4 r21.y, r18, cb5[17]
dp4 r18.x, r18, cb5[18]
add r18.yz, r21.xxyx, l(0, -0.5, -0.5, 0)
lt r18.yz, l(0, 0.5, 0.5, 0), |r18.yyzy|
or r18.y, r18.z, r18.y
lt r18.z, r18.x, l(1)
if_nz r18.z
movc r22.z, r13.x, l(1), l(0)
mov r18.zw, l(0, 0, 0, 0)
loop 
uge r19.y, r18.w, l(3)
breakc_nz r19.y
mad r22.xy, icb[r18.w + 4].xyxx, l(0.002, 0.002, 0, 0), r21.xyxx
sample_c_lz r19.y, r22.xyzx, t29.xxxx, s1, r18.x
add r18.z, r18.z, r19.y
iadd r18.w, r18.w, l(1)
endloop 
mul r18.x, r18.z, l(0.333333)
else 
mov r18.x, l(1)
endif 
movc r18.x, r18.y, l(1), r18.x
add r18.y, -r18.x, l(1)
mad r18.x, r19.x, r18.y, r18.x
mul r15.w, r15.w, cb5[13].x
mul r18.x, r18.x, r15.w
mov_sat r18.y, cb5[13].y
mul r18.x, r18.y, r18.x
mul_sat r18.y, cb2[9].z, l(1000)
mul r18.x, r18.y, r18.x
mad r18.y, v1.y, r0.z, l(0.95)
mul_sat r18.y, r18.y, l(4)
and r18.z, cb4[2].x, l(1024)
mul r19, cb5[12].yxxy, l(1, -1, -1, 1)
dp2 r21.y, r19.yxyy, r20.yzyy
dp2 r20.w, cb5[12].yxyy, r20.yzyy
dp2 r18.w, r19.xyxx, r17.yzyy
dp2 r17.w, cb5[12].xyxx, r17.yzyy
mul r22.xy, r20.xwxx, l(3.6, 3.6, 0, 0)
lt r22.z, l(0.4), r18.w
if_nz r22.z
mul r22.zw, r20.xxxw, l(0, 0, 0.18, 0.18)
sample r22.z, r22.zwzz, t20.yzxw, s0
deriv_rtx_coarse r23.xy, r22.xyxx
deriv_rty_coarse r22.xy, r22.xyxx
mul r22.z, r22.z, l(8)
round_ni r22.w, r22.z
frc r22.z, r22.z
mul r23.zw, r22.wwww, l(0, 0, 3, 7)
sincos r23.zw, null, r23.zzzw
add r22.w, r22.w, l(1)
mul r24.xy, r22.wwww, l(3, 7, 0, 0)
sincos r24.xy, null, r24.xyxx
mad r23.zw, r20.xxxw, l(0, 0, 3.6, 3.6), r23.zzzw
sample_d r25, r23.zwzz, t27, s0, r23.xyxx, r22.xyxx
mad r23.zw, r20.xxxw, l(0, 0, 3.6, 3.6), r24.xxxy
sample_d r23, r23.zwzz, t27, s0, r23.xyxx, r22.xyxx
add r24, -r23, r25
dp4 r22.x, r24, l(1, 1, 1, 1)
mad r22.x, -r22.x, l(0.1), r22.z
add r22.x, r22.x, l(-0.2)
mul_sat r22.x, r22.x, l(1.66667)
mad r22.y, r22.x, l(-2), l(3)
mul r22.x, r22.x, r22.x
mul r22.x, r22.x, r22.y
add r22.yzw, -r25.xxyw, r23.xxyw
mad r22.xyz, r22.xxxx, r22.yzwy, r25.xywx
dp2 r23.y, r19.xyxx, cb5[14].yzyy
dp2 r23.z, cb5[12].xyxx, cb5[14].yzyy
dp2 r24.y, r19.xyxx, cb5[15].yzyy
dp2 r24.z, cb5[12].xyxx, cb5[15].yzyy
mov r24.x, cb5[15].x
mov r23.x, cb5[14].x
mad r19.xy, r22.xyxx, l(2, 2, 0, 0), l(-1, -1, 0, 0)
dp2 r22.x, r19.xyxx, r19.xyxx
add r22.x, -r22.x, l(1)
max r22.x, r22.x, l(0)
sqrt r22.x, r22.x
mul r24.xyz, -r24.xyzx, r19.yyyy
mad r23.xyz, r19.xxxx, -r23.xyzx, r24.xyzx
mad r23.xyz, r22.xxxx, r2.yzxy, r23.yzxy
mad r19.x, r4.x, cb2[14].w, l(-20)
mad_sat r19.x, r19.x, l(-0.1), l(1)
mul r23.w, r19.x, r22.z
mov r22.xy, r23.zwzz
mov r10.w, l(0)
else 
mov r2.w, l(0)
mov r22.xy, r2.xwxx
mov r23.xy, r2.yzyy
mov r10.w, cb2[9].w
endif 
lt r2.w, r18.w, l(0.8)
lt r4.z, r4.z, l(20)
and r2.w, r2.w, r4.z
if_nz r2.w
mov r21.zw, r20.xxxw
mul r24.xyz, r21.zywz, l(3, 3, 3, 0)
dp2 r2.w, r17.xwxx, r17.xwxx
rsq r2.w, r2.w
mul r19.xy, r2.wwww, r17.xwxx
lt r2.w, |r19.y|, l(0.7071)
movc r25.yz, r2.wwww, r24.zzyz, r24.xxyx
max r2.w, -r19.y, r19.x
lt r2.w, l(0.7071), r2.w
movc r25.x, r2.w, -r25.y, r25.y
mul r2.w, r19.y, r19.x
lt r2.w, r2.w, l(0)
movc r26, r2.wwww, l(0.7071, 0.7071, -0.7071, 0.7071), l(0.7071, -0.7071, -0.7071, -0.7071)
dp2 r21.x, r24.xzxx, r26.xyxx
mul r21.zw, r25.xxxz, l(0, 0, 1, -1)
mul r24.yz, r21.xxyx, l(0, 1, -3, 0)
lt r2.w, r19.y, l(0)
movc r24.x, r2.w, -r21.x, r24.y
dp2 r2.w, r19.xyxx, r26.zwzz
mad_sat r2.w, |r2.w|, l(4), l(-3)
sample r21.xyz, r21.zwzz, t28.xywz, s0
sample r24.xyz, r24.xzxx, t28.xywz, s0
add r24.xyz, -r21.xyzx, r24.xyzx
mad r21.xyz, r2.wwww, r24.xyzx, r21.xyzx
mov r24.xy, cb5[12].yxyy
mov r24.z, l(0)
mul r25.xyz, r2.zxyz, r24.xyzx
mad r24.xyz, r2.yzxy, r24.yzxy, -r25.xyzx
dp3 r2.w, r24.xyzx, r24.xyzx
rsq r2.w, r2.w
mul r24.xyz, r2.wwww, r24.xyzx
mul r25.xyz, r2.zxyz, r24.yzxy
mad r25.xyz, r2.yzxy, r24.zxyz, -r25.xyzx
dp3 r2.w, r25.xyzx, r25.xyzx
rsq r2.w, r2.w
mul r25.xyz, r2.wwww, r25.xyzx
mad r19.xy, r21.xyxx, l(2, 2, 0, 0), l(-1, -1, 0, 0)
dp2 r2.w, r19.xyxx, r19.xyxx
add r2.w, -r2.w, l(1)
max r2.w, r2.w, l(0)
sqrt r2.w, r2.w
mul r21.xyw, -r25.xyxz, r19.yyyy
mad r21.xyw, r19.xxxx, -r24.xyxz, r21.xyxw
mad r24.xyz, r2.wwww, r2.xyzx, r21.xywx
mad r2.w, r4.x, cb2[14].w, l(-14)
mad_sat r2.w, r2.w, l(-0.166667), l(1)
mul r24.w, r2.w, r21.z
else 
mov r24.xyz, r2.xyzx
mov r24.w, l(0)
endif 
dp2 r22.z, cb5[12].yxyy, r23.xyxx
dp2 r22.w, r19.zwzz, r23.xyxx
add r2.w, r18.w, l(-0.4)
mul_sat r2.w, r2.w, l(2.5)
add r19, r22.xzwy, -r24
mad r19, r2.wwww, r19, r24
ne r2.w, l(0, 0, 0, 0), cb5[13].w
if_nz r2.w
mul r21, cb5[12].wzzw, l(1, -1, -1, 1)
dp2 r22.w, r21.yxyy, r20.yzyy
dp2 r22.y, cb5[12].wzww, r20.yzyy
dp2 r2.w, r21.xyxx, r17.yzyy
dp2 r23.y, cb5[12].zwzz, r17.yzyy
mov r22.z, r20.x
mul r23.zw, r22.zzzy, l(0, 0, 3.6, 3.6)
lt r17.w, l(0.4), r2.w
if_nz r17.w
mul r24.xy, r22.zyzz, l(0.18, 0.18, 0, 0)
sample r17.w, r24.xyxx, t20.yzwx, s0
deriv_rtx_coarse r24.xy, r23.zwzz
deriv_rty_coarse r23.zw, r23.zzzw
mul r17.w, r17.w, l(8)
round_ni r18.w, r17.w
frc r17.w, r17.w
mul r24.zw, r18.wwww, l(0, 0, 3, 7)
sincos r24.zw, null, r24.zzzw
add r18.w, r18.w, l(1)
mul r25.xy, r18.wwww, l(3, 7, 0, 0)
sincos r25.xy, null, r25.xyxx
mad r24.zw, r22.zzzy, l(0, 0, 3.6, 3.6), r24.zzzw
sample_d r26, r24.zwzz, t27, s0, r24.xyxx, r23.zwzz
mad r24.zw, r22.zzzy, l(0, 0, 3.6, 3.6), r25.xxxy
sample_d r24, r24.zwzz, t27, s0, r24.xyxx, r23.zwzz
add r25, -r24, r26
dp4 r18.w, r25, l(1, 1, 1, 1)
mad r17.w, -r18.w, l(0.1), r17.w
add r17.w, r17.w, l(-0.2)
mul_sat r17.w, r17.w, l(1.66667)
mad r18.w, r17.w, l(-2), l(3)
mul r17.w, r17.w, r17.w
mul r17.w, r17.w, r18.w
add r24.xyz, -r26.xywx, r24.xywx
mad r24.xyz, r17.wwww, r24.xyzx, r26.xywx
dp2 r25.y, r21.xyxx, cb5[14].yzyy
dp2 r25.z, cb5[12].zwzz, cb5[14].yzyy
dp2 r26.y, r21.xyxx, cb5[15].yzyy
dp2 r26.z, cb5[12].zwzz, cb5[15].yzyy
mov r26.x, cb5[15].x
mov r25.x, cb5[14].x
mad r21.xy, r24.xyxx, l(2, 2, 0, 0), l(-1, -1, 0, 0)
dp2 r17.w, r21.xyxx, r21.xyxx
add r17.w, -r17.w, l(1)
max r17.w, r17.w, l(0)
sqrt r17.w, r17.w
mul r24.xyw, -r26.xyxz, r21.yyyy
mad r24.xyw, r21.xxxx, -r25.xyxz, r24.xyxw
mad r25.xyz, r17.wwww, r2.yzxy, r24.ywxy
mad r17.w, r4.x, cb2[14].w, l(-20)
mad_sat r17.w, r17.w, l(-0.1), l(1)
mul r25.w, r17.w, r24.z
mov r24.xy, r25.zwzz
mov r10.w, l(0)
else 
mov r24.x, r2.x
mov r24.y, l(0)
mov r25.xy, r2.yzyy
endif 
lt r17.w, r2.w, l(0.8)
and r4.z, r4.z, r17.w
if_nz r4.z
mul r26.xyz, r22.zwyz, l(3, 3, 3, 0)
mov r23.x, r17.x
dp2 r4.z, r23.xyxx, r23.xyxx
rsq r4.z, r4.z
mul r21.xy, r4.zzzz, r23.xyxx
lt r4.z, |r21.y|, l(0.7071)
movc r23.yz, r4.zzzz, r26.zzyz, r26.xxyx
max r4.z, -r21.y, r21.x
lt r4.z, l(0.7071), r4.z
movc r23.x, r4.z, -r23.y, r23.y
mul r4.z, r21.y, r21.x
lt r4.z, r4.z, l(0)
movc r27, r4.zzzz, l(0.7071, 0.7071, -0.7071, 0.7071), l(0.7071, -0.7071, -0.7071, -0.7071)
dp2 r22.x, r26.xzxx, r27.xyxx
mul r22.yz, r23.xxzx, l(0, 1, -1, 0)
mul r23.yz, r22.xxwx, l(0, 1, -3, 0)
lt r4.z, r21.y, l(0)
movc r23.x, r4.z, -r22.x, r23.y
dp2 r4.z, r21.xyxx, r27.zwzz
mad_sat r4.z, |r4.z|, l(4), l(-3)
sample r22.xyz, r22.yzyy, t28.xywz, s0
sample r23.xyz, r23.xzxx, t28.xywz, s0
add r23.xyz, -r22.xyzx, r23.xyzx
mad r22.xyz, r4.zzzz, r23.xyzx, r22.xyzx
mov r23.xy, cb5[12].wzww
mov r23.z, l(0)
mul r26.xyz, r2.zxyz, r23.xyzx
mad r23.xyz, r2.yzxy, r23.yzxy, -r26.xyzx
dp3 r4.z, r23.xyzx, r23.xyzx
rsq r4.z, r4.z
mul r23.xyz, r4.zzzz, r23.xyzx
mul r26.xyz, r2.zxyz, r23.yzxy
mad r26.xyz, r2.yzxy, r23.zxyz, -r26.xyzx
dp3 r4.z, r26.xyzx, r26.xyzx
rsq r4.z, r4.z
mul r26.xyz, r4.zzzz, r26.xyzx
mad r21.xy, r22.xyxx, l(2, 2, 0, 0), l(-1, -1, 0, 0)
dp2 r4.z, r21.xyxx, r21.xyxx
add r4.z, -r4.z, l(1)
max r4.z, r4.z, l(0)
sqrt r4.z, r4.z
mul r22.xyw, -r26.xyxz, r21.yyyy
mad r22.xyw, r21.xxxx, -r23.xyxz, r22.xyxw
mad r23.xyz, r4.zzzz, r2.xyzx, r22.xywx
mad r4.x, r4.x, cb2[14].w, l(-14)
mad_sat r4.x, r4.x, l(-0.166667), l(1)
mul r23.w, r4.x, r22.z
else 
mov r23.xyz, r2.xyzx
mov r23.w, l(0)
endif 
dp2 r24.z, cb5[12].wzww, r25.xyxx
dp2 r24.w, r21.zwzz, r25.xyxx
add r2.w, r2.w, l(-0.4)
mul_sat r2.w, r2.w, l(2.5)
add r21, -r23, r24.xzwy
mad r21, r2.wwww, r21, r23
add r21, -r19, r21
mad r19, cb5[13].wwww, r21, r19
endif 
mad_sat r2.w, r2.y, l(5), l(3)
mad r2.w, -r18.x, r2.w, l(1)
mul r2.w, r2.w, l(6)
movc r2.w, r18.z, l(-6), -r2.w
mad_sat r19.w, r19.w, l(4), r2.w
add r2.w, |r17.y|, l(-0.4)
mul_sat r2.w, r2.w, l(2.5)
lt r4.x, l(0), r2.w
if_nz r4.x
add r4.xz, r20.xxyx, r20.xxyx
sample r21, r4.xzxx, t30.zxyw, s0
mad r4.xz, r21.yyzy, l(2, 0, 2, 0), l(-1, 0, -1, 0)
mul r4.xz, r4.xxzx, l(1.5, 0, 1.5, 0)
dp2 r17.y, r4.xzxx, r4.xzxx
add r17.y, -r17.y, l(1)
max r17.y, r17.y, l(0)
sqrt r17.y, r17.y
mul r18.xzw, r4.zzzz, -cb5[15].xxyz
mad r18.xzw, r4.xxxx, -cb5[14].xxyz, r18.xxzw
mad r22.xyz, r17.yyyy, l(0, 1, 0, 0), r18.xzwx
mov r22.w, r21.w
else 
mov r22.xyz, r2.xyzx
mov r22.w, l(0)
mov r21.x, l(0)
endif 
lt r4.x, r2.w, l(1)
if_nz r4.x
mul r18.xzw, r20.xxzy, l(2.4, 0, 2.4, 2.4)
dp2 r4.x, r17.xzxx, r17.xzxx
rsq r4.x, r4.x
mul r4.xz, r4.xxxx, r17.xxzx
lt r17.x, |r4.z|, l(0.7071)
movc r17.yz, r17.xxxx, r18.wwzw, r18.xxzx
max r17.w, -r4.z, r4.x
lt r17.w, l(0.7071), r17.w
movc r17.x, r17.w, -r17.y, r17.y
mul r17.y, r4.z, r4.x
lt r17.y, r17.y, l(0)
movc r23, r17.yyyy, l(0.7071, 0.7071, -0.7071, 0.7071), l(0.7071, -0.7071, -0.7071, -0.7071)
dp2 r20.y, r18.xwxx, r23.xyxx
mul r17.xy, r17.xzxx, l(1, -1, 0, 0)
mul r24.yz, r20.yyzy, l(0, 1, -2.4, 0)
lt r17.z, r4.z, l(0)
movc r24.x, r17.z, -r20.y, r24.y
dp2 r4.x, r4.xzxx, r23.zwzz
mad_sat r4.x, |r4.x|, l(4), l(-3)
sample r17, r17.xyxx, t30, s0
sample r20, r24.xzxx, t30, s0
add r20, -r17, r20
mad r17, r4.xxxx, r20.zxyw, r17.zxyw
mul r18.xzw, r2.zzxy, l(1, 0, 0, 0)
mad r18.xzw, r2.yyzx, l(0, 0, 0, 1), -r18.xxzw
dp2 r4.x, r18.xwxx, r18.xwxx
rsq r4.x, r4.x
mul r18.xzw, r4.xxxx, r18.xxzw
mul r20.xyz, r2.zxyz, r18.zwxz
mad r20.xyz, r2.yzxy, r18.wxzw, -r20.xyzx
dp3 r4.x, r20.xyzx, r20.xyzx
rsq r4.x, r4.x
mul r20.xyz, r4.xxxx, r20.xyzx
mad r4.xz, r17.yyzy, l(2, 0, 2, 0), l(-1, 0, -1, 0)
mul r4.xz, r4.xxzx, l(1.5, 0, 1.5, 0)
dp2 r17.y, r4.xzxx, r4.xzxx
add r17.y, -r17.y, l(1)
max r17.y, r17.y, l(0)
sqrt r17.y, r17.y
mul r20.xyz, r20.xyzx, r4.zzzz
mad r18.xzw, r4.xxxx, -r18.xxzw, r20.xxyz
mad r20.xyz, r17.yyyy, r2.xyzx, r18.xzwx
mov r20.w, r17.w
else 
mov r20.xyz, r2.xyzx
mov r20.w, l(0)
mov r17.x, l(0)
endif 
add r4.x, -r17.x, r21.x
mad r4.x, r2.w, r4.x, r17.x
add r17, -r20, r22
mad r17, r2.wwww, r17, r20
mad r2.w, r15.w, r18.y, -r4.x
mul_sat r2.w, r2.w, l(20)
mul r2.w, r2.w, r17.w
add r4.x, -r6.x, l(1)
mul r17.w, r2.w, r4.x
add r18, -r17, r19
mad r16, r19.wwww, r18.wxyz, r17.wxyz
mad r17.xyz, -v1.xyzx, r0.zzzz, r16.yzwy
mad r17.xyz, r16.xxxx, r17.xyzx, r2.xyzx
dp3 r0.z, r17.xyzx, r17.xyzx
rsq r0.z, r0.z
mul r15.xyz, r0.zzzz, r17.xyzx
dp3 r0.z, r15.xyzx, r2.xyzx
dp3 r2.w, r15.xyzx, r1.xyzx
add r2.w, r2.w, l(1)
mad_sat r0.z, r2.w, l(0.6), r0.z
mul r16.y, r0.z, r0.z
endif 
mov_sat r0.z, r2.y
mad r0.z, r0.z, l(0.5), l(0.5)
div r2.w, r3.y, r0.z
min r2.w, r2.w, l(1)
mul_sat r4.xz, r10.wwww, l(10, 0, 100, 0)
add r3.y, -r4.x, l(1)
mad r0.z, r0.z, r3.y, r4.x
mul r0.z, r0.z, r2.w
mul r2.w, r4.z, l(5)
mad r3.y, r4.z, l(4), l(1)
div r2.w, r2.w, r3.y
mul r0.z, r0.z, r2.w
mad r0.z, r0.z, l(-0.35), l(1)
movc r17.w, r13.y, r0.z, l(1)
dp3 r0.z, r15.xyzx, -r1.xyzx
add_sat r0.z, -r0.z, l(1)
mul r0.z, r0.z, r0.z
mul r0.z, r0.z, r16.x
dp3 r2.w, r12.xzwx, l(0.333, 0.333, 0.333, 0)
add r18.xyz, -r2.wwww, r12.xzwx
mad_sat r18.xyz, r18.xyzx, l(2, 2, 2, 0), r2.wwww
add r18.xyz, r18.xyzx, l(-1, -1, -1, 0)
mad r18.xyz, r18.xyzx, l(0.9, 0.9, 0.9, 0), l(1, 1, 1, 0)
lt r2.w, l(0), r7.w
add r10.xyz, r10.xyzx, -r12.xzwx
mad r10.xyz, r7.wwww, r10.xyzx, r12.xzwx
movc r10.xyz, r2.wwww, r10.xyzx, r12.xzwx
sample r19, v3.xyxx, t5, s0
lt r2.w, cb4[6].z, l(0)
add_sat r3.y, r19.w, r19.w
mul r20.w, r3.y, -cb4[6].z
mad r20.xyz, r19.wwww, l(0.2, 0.2, 0.2, 0), l(0.8, 0.8, 0.8, 0)
mov r17.x, r19.w
mov r17.y, l(1)
mul r21, r17.wwwy, r17.wwwx
mov r17.xyz, r19.xyzx
mul r17, r17, r21
mul r17.w, r17.w, cb4[6].z
movc r17, r2.wwww, r20, r17
add r12.xzw, -r10.xxyz, r17.xxyz
mad r10.xyz, r17.wwww, r12.xzwx, r10.xyzx
add r2.w, -r7.w, l(1)
mad_sat r3.y, -r17.w, l(10), l(1)
add r3.x, r3.x, l(-1)
mad r3.x, r7.w, r3.x, l(1)
mul r2.w, r2.w, r3.y
mul r2.w, r3.x, r2.w
mul r11.x, r2.w, r11.x
add r3.x, -r17.w, l(1)
ne r3.y, l(0, 0, 0, 0), cb4[12].x
eq r4.x, cb4[12].x, l(2)
add r4.z, -r9.w, l(1)
movc r4.x, r4.x, r9.w, r4.z
movc r3.y, r3.y, r4.x, l(1)
mul r3.y, r3.x, r3.y
ne r4.x, l(0, 0, 0, 0), cb4[9].z
eq r6.x, cb4[9].z, l(2)
movc r4.z, r6.x, r9.w, r4.z
movc r4.x, r4.x, r4.z, l(1)
mul r3.x, r3.x, r4.x
mul r4.x, r3.x, cb4[9].x
movc r4.z, r12.y, r11.z, l(1)
mul r4.x, r4.z, r4.x
dp3 r4.z, r14.xyzx, -r1.xyzx
mov_sat r6.x, r4.z
div r7.w, l(1, 1, 1, 1), cb4[9].y
dp3 r9.w, r1.xyzx, r14.xyzx
mul r10.w, r7.w, r7.w
mad r12.x, -r9.w, r9.w, l(1)
mad r10.w, -r10.w, r12.x, l(1)
sqrt r12.x, r10.w
mad r12.x, r7.w, r9.w, r12.x
ge r10.w, r10.w, l(0)
mul r12.xzw, r14.xxyz, r12.xxxx
mad r12.xzw, r7.wwww, r1.xxyz, -r12.xxzw
and r12.xzw, r10.wwww, r12.xxzw
dp3_sat r7.w, r14.xyzx, -r12.xzwx
max r7.w, r7.w, l(0.001)
div r7.w, l(1, 1, 1, 1), r7.w
mul r7.w, r7.w, -cb4[8].w
mul r7.w, r7.w, l(1.4427)
exp r7.w, r7.w
add r7.w, r7.w, l(-1)
mad r7.w, r4.x, r7.w, l(1)
add r12.xz, cb4[9].yyyy, l(-1, 0, 1, 0)
div r10.w, r12.x, r12.z
mul r12.x, r10.w, r10.w
mad r10.w, -r10.w, r10.w, l(1)
add r6.x, -r6.x, l(1)
mul r12.z, r6.x, r6.x
mul r12.z, r12.z, r12.z
mul r6.x, r6.x, r12.z
mad r6.x, r10.w, r6.x, r12.x
mul r4.x, r4.x, r6.x
ne r6.x, l(0, 0, 0, 0), cb4[13].x
max r10.w, r9.z, r9.y
max r10.w, r9.x, r10.w
add r12.x, r10.w, -cb4[12].w
add r12.z, -cb4[12].w, cb4[13].x
div_sat r12.x, r12.x, r12.z
add r12.z, -r12.x, l(1)
mad r12.xzw, r12.zzzz, l(0.2, 0, 0.07, 0.8), r12.xxxx
min r12.xzw, r12.xxzw, l(1, 0, 1, 1)
mul r12.xzw, r11.xxyz, r12.xxzw
movc r11.xyz, r6.xxxx, r12.xzwx, r11.xyzx
add_sat r12.xz, -r9.yyxy, r9.xxyx
mov r17.xz, cb4[10].wwww
mov r17.y, l(1)
mul r17.xyz, r12.xxxx, r17.xyzx
mov r19.xz, l(0, 0, 0.4, 0)
mov r19.y, cb4[10].w
mad r17.xyz, r17.xyzx, r19.xyzx, r9.xyzx
mul r6.x, r12.z, cb4[10].w
mad r12.xzw, r6.xxxx, l(0.4, 0, 0, 0.2), r17.xxyz
mul r6.x, r9.x, l(3)
mad_sat r6.x, r9.z, l(3), -r6.x
mul r6.x, r6.x, cb4[10].w
mad r9.xyz, r6.xxxx, l(0.1, 0.4, 0, 0), r12.xzwx
mul_sat r6.x, r10.w, l(5)
mul r6.x, r6.x, |cb4[11].x|
max r6.x, r6.x, -cb4[11].x
mad r9.xyz, r9.xyzx, l(2, 2, 2, 0), l(-1, -1, -1, 0)
mad r9.xyz, r6.xxxx, r9.xyzx, l(1, 1, 1, 0)
mul r6.x, r3.y, cb4[12].y
mad r12.xz, r3.zzzz, l(0.8, 0, 0.5, 0), l(-0.2, 0, 0.5, 0)
mad r3.z, r6.x, r12.x, l(1)
mul r3.z, r3.z, r11.y
min r6.x, r0.w, r8.w
min r7.x, r7.y, r6.x
mul r12.xw, r7.xxxy, r5.wwww
mad r9.xyz, r9.xyzx, cb4[10].xyzx, l(-1, -1, -1, 0)
mul r17.xyz, r3.yyyy, r9.xyzx
mad r19.xyz, r3.yyyy, r9.xyzx, l(1, 1, 1, 0)
if_nz r13.z
movc r20.xyz, r3.wwww, cb0[19].xyzx, cb0[12].xyzx
add r20.xyz, r20.xyzx, v2.xyzx
mad r13.yz, v4.xxyx, l(0, 0.5, -0.5, 0), l(0, 0.5, 0.5, 0)
sample_l r21.xyz, r13.yzyy, t22, s7, l(0)
mul r21.xyz, r7.zzzz, r21.xyzx
mov r20.w, l(1)
dp4 r22.x, r20, cb13[1]
dp4 r22.y, r20, cb13[2]
dp4 r3.w, r20, cb13[3]
sample_l r5.w, r22.xyxx, t22, s6, l(2)
add_sat r3.w, r3.w, -r5.w
mad r3.w, r3.w, l(8), cb13[0].x
mov_sat r5.w, -r14.y
mad r3.w, r5.w, r3.w, r3.w
sample_l r20.xyz, r22.xyxx, t22, s7, r3.w
mul r20.xyz, r12.xxxx, r20.xyzx
else 
mov r21.xyz, r7.zzzz
mov r20.xyz, r12.xxxx
endif 
mul r20.xyz, r20.xyzx, cb1[4].yyyy
mad_sat r3.w, r14.y, l(0.25), l(0.75)
dp3_sat r5.w, r14.xyzx, cb2[13].xyzx
mul r6.x, r0.x, cb2[13].w
mad r7.x, r0.x, cb2[13].w, l(1)
div r6.x, r6.x, r7.x
add r6.x, -r6.x, l(1)
mul r5.w, r5.w, r6.x
min r22.xyz, r3.wwww, r20.xyzx
mul r3.w, r0.x, cb2[30].w
mad r0.x, r0.x, cb2[30].w, l(1)
div r0.x, r3.w, r0.x
mad r23.xyz, cb2[30].xyzx, r0.xxxx, cb2[1].xyzx
mad r23.xyz, cb2[12].xyzx, r5.wwww, r23.xyzx
add r0.x, -r0.x, l(1)
mul r24.xyz, r0.xxxx, cb2[31].xyzx
mov_sat r25.xyz, r20.xyzx
log r25.xyz, r25.xyzx
mul r25.xyz, r25.xyzx, cb2[31].wwww
exp r25.xyz, r25.xyzx
mul r24.xyz, r24.xyzx, r25.xyzx
mad r22.xyz, r23.xyzx, r22.xyzx, r24.xyzx
ge r0.x, cb2[10].z, l(-100)
max r23.xyz, r22.xyzx, l(0, 0, 0, 0)
movc r22.xyz, r0.xxxx, r23.xyzx, r22.xyzx
mad r22.xyz, r12.wwww, cb2[14].xyzx, r22.xyzx
if_z r13.x
eq r0.x, cb2[10].z, l(-101)
movc r23.xyz, r0.xxxx, l(1, 1, 1, 0), r22.xyzx
mov r14.w, -r14.x
sample_l r24.xyz, r14.wyzw, t13, s5, l(15)
mul r25.xyz, r23.xyzx, cb2[19].yyyy
dp3 r0.x, r24.xyzx, l(0.333, 0.333, 0.333, 0)
add r24.xyz, -r0.xxxx, r24.xyzx
mad r24.xyz, cb2[19].wwww, r24.xyzx, r0.xxxx
mul r24.xyz, r24.xyzx, cb2[19].zzzz
max r24.xyz, r24.xyzx, r25.xyzx
mad r20.xyz, r24.xyzx, r20.xyzx, -r23.xyzx
mad r22.xyz, cb2[19].xxxx, r20.xyzx, r23.xyzx
endif 
mul r20.xyz, r22.xyzx, cb4[0].xxxx
dp3 r0.x, r14.xyzx, -cb2[0].xyzx
mov_sat r3.w, r0.x
log r3.w, r3.w
mul r3.w, r3.w, cb2[17].w
exp r3.w, r3.w
mul_sat r0.x, r0.x, l(10)
mul r0.x, r0.x, r3.w
mul r21.xyz, r0.xxxx, r21.xyzx
mul r22.xyz, cb4[0].yyyy, cb2[2].xyzx
mul r0.x, r11.x, cb4[0].z
mad r3.w, r3.z, cb4[0].w, l(1)
mul r5.w, r3.z, r11.z
mul r5.w, r5.w, cb4[6].w
mad r6.x, r3.z, cb4[7].x, l(1)
mad r23.xyz, -v2.xyzx, r0.yyyy, -cb2[0].xyzx
dp3 r7.x, r23.xyzx, r23.xyzx
rsq r7.x, r7.x
mul r23.xyz, r7.xxxx, r23.xyzx
dp3_sat r7.x, r23.xyzx, r14.xyzx
mul r24.xyz, r21.xyzx, cb2[15].xyzx
max r12.xw, r3.wwww, l(1, 0, 0, 0.1)
log r3.w, r7.x
mul r7.x, r3.w, r12.x
exp r7.x, r7.x
mul r0.x, r0.x, r7.x
mul r25.xyz, r19.xyzx, r0.xxxx
mul r25.xyz, r24.xyzx, r25.xyzx
max r25.xyz, r25.xyzx, l(0, 0, 0, 0)
add r0.x, r9.w, r9.w
mad r26.xyz, r14.xyzx, -r0.xxxx, r1.xyzx
dp3 r0.x, r26.xyzx, r26.xyzx
rsq r0.x, r0.x
mul r27, r0.xxxx, r26.yxyz
mad_sat r0.x, r27.x, l(0.5), l(0.5)
log r0.x, r0.x
mul r0.x, r0.x, cb4[11].z
exp r0.x, r0.x
mul r0.x, r0.x, cb4[11].y
mov r26.w, -r26.x
sample_l r28.xyz, r26.wyzw, t13, s5, l(5.5)
mul r28.xyz, r0.xxxx, r28.xyzx
mad r29.xyz, r7.wwww, r17.xyzx, l(1, 1, 1, 0)
mul r28.xyz, r28.xyzx, r29.xyzx
mad r25.xyz, r28.xyzx, r3.yyyy, r25.xyzx
max r13.yz, r6.xxxx, l(0, 1, 0.1, 0)
mul r0.x, r3.w, r13.y
exp r0.x, r0.x
mul r0.x, r5.w, r0.x
mul r0.x, r0.x, cb2[15].w
ne r3.w, l(0, 0, 0, 0), cb4[7].y
eq r5.w, cb4[7].y, l(2)
movc r28.xyz, r5.wwww, cb4[8].xyzx, l(1, 1, 1, 0)
movc r28.xyz, r3.wwww, r28.xyzx, r19.xyzx
mul r28.xyz, r0.xxxx, r28.xyzx
mul r24.xyz, r24.xyzx, r28.xyzx
mad r24.xyz, r24.xyzx, r3.xxxx, r25.xyzx
add r0.x, -r16.x, l(1)
mul r24.xyz, r0.xxxx, r24.xyzx
mad r20.xyz, r22.xyzx, r21.xyzx, r20.xyzx
mul r21.xyz, r10.xyzx, r20.xyzx
mul r21.xyz, r7.wwww, r21.xyzx
mad r0.x, -r4.x, cb4[3].x, l(1)
mul r20.xyz, r20.xyzx, cb4[8].xyzx
add r3.x, -r7.w, l(1)
mul r20.xyz, r3.xxxx, r20.xyzx
mad r20.xyz, r21.xyzx, r0.xxxx, r20.xyzx
movc r0.x, r13.x, l(1), l(0)
mad_sat r3.x, r0.w, l(2), r0.x
min r3.x, r7.y, r3.x
mul r3.w, r3.x, r5.x
mul r7.xyw, r11.xxxx, r19.xyxz
mul r19.xyz, r7.xywx, cb4[0].zzzz
mul r7.xyw, r7.xyxw, cb4[6].wwww
mul r4.x, r16.x, r16.x
dp2 r4.x, r4.xxxx, r16.yyyy
add r21.xyz, r8.xyzx, -cb7[1].xyzx
dp3 r5.x, r21.xyzx, r21.xyzx
mad_sat r5.x, r5.x, cb7[2].w, -cb7[2].z
dp3 r5.w, r10.xyzx, l(1, 1, 1, 0)
dp3 r6.x, r10.xyzx, l(0.2125, 0.7154, 0.0721, 0)
add r21.xyz, r8.xyzx, -cb7[0].xyzx
dp3 r8.w, r21.xyzx, r21.xyzx
mad_sat r8.w, r8.w, cb7[2].y, -cb7[2].x
add_sat r8.w, r8.w, cb7[0].w
mov r21.w, l(1)
mov r22.xyz, l(0, 0, 0, 0)
mov r25.xyz, l(0, 0, 0, 0)
mov r28.xyz, l(0, 0, 0, 0)
mov r29.xyz, l(0, 0, 0, 0)
mov r11.xy, l(0.001, 0.001, 0, 0)
mov r13.xy, l(0.001, 0.001, 0, 0)
mov r9.w, l(0)
loop 
add r16.zw, -r8.xxxz, cb7[r9.w + 3].xxxy
f16tof32 r30.x, cb7[r9.w + 3].z
ushr r10.w, cb7[r9.w + 3].z, l(16)
f16tof32 r30.y, r10.w
lt r16.zw, |r16.zzzw|, r30.xxxy
and r10.w, r16.w, r16.z
if_nz r10.w
ubfe r10.w, l(3), l(27), cb7[r9.w + 3].w
switch r10.w
case l(1)
call label[0]
break 
case l(2)
call label[1]
break 
case l(3)
call label[2]
break 
default 
call label[3]
break 
endswitch 
iadd r9.w, r9.w, l(1)
else 
and r9.w, l(1023), cb7[r9.w + 3].w
mov r30.xyz, r22.xyzx
mov r31.xyz, r25.xyzx
mov r32.xyz, r28.xyzx
mov r33.xyz, r29.xyzx
mov r16.zw, r11.xxxy
mov r34.xy, r13.xyxx
endif 
if_z r9.w
mov r22.xyz, r30.xyzx
mov r25.xyz, r31.xyzx
mov r28.xyz, r32.xyzx
mov r29.xyz, r33.xyzx
mov r11.xy, r16.zwzz
mov r13.xy, r34.xyxx
break 
endif 
mov r22.xyz, r30.xyzx
mov r25.xyz, r31.xyzx
mov r28.xyz, r32.xyzx
mov r29.xyz, r33.xyzx
mov r11.xy, r16.zwzz
mov r13.xy, r34.xyxx
endloop 
dp3 r0.y, r27.yzwy, cb2[25].xyzx
add r5.x, -cb2[25].w, l(1)
mul r0.y, r0.y, r0.y
add r5.w, -r5.x, l(1)
mad r0.y, r0.y, r5.w, r5.x
mul r21.xyz, r0.yyyy, r25.xyzx
dp3 r5.x, r21.xyzx, r19.xyzx
dp3 r5.w, r21.xyzx, l(1, 1, 1, 0)
dp3 r6.x, r19.xyzx, l(1, 1, 1, 0)
mad r5.w, r5.w, r6.x, l(0.0001)
div r5.x, r5.x, r5.w
dp3 r5.w, r19.xyzx, l(0.2125, 0.7154, 0.0721, 0)
div_sat r6.x, r11.x, r11.y
mad r25.xyz, r5.xxxx, r5.wwww, -r19.xyzx
mad r19.xyz, r6.xxxx, r25.xyzx, r19.xyzx
mad r19.xyz, r21.xyzx, r19.xyzx, r22.xyzx
mul r21.xyz, r0.yyyy, r28.xyzx
dp3 r5.x, r21.xyzx, r7.xywx
dp3 r5.w, r21.xyzx, l(1, 1, 1, 0)
dp3 r6.x, r7.xywx, l(1, 1, 1, 0)
mad r5.w, r5.w, r6.x, l(0.0001)
div r5.x, r5.x, r5.w
dp3 r5.w, r7.xywx, l(0.2125, 0.7154, 0.0721, 0)
div_sat r6.x, r13.x, r13.y
mad r13.xyz, r5.xxxx, r5.wwww, -r7.xywx
mad r7.xyw, r6.xxxx, r13.xyxz, r7.xyxw
mad r7.xyw, r21.xyxz, r7.xyxw, r19.xyxz
mul r13.xyz, r4.xxxx, r29.xyzx
mad r7.xyw, r13.xyxz, l(0.2, 0.2, 0, 0.2), r7.xyxw
mad r7.xyw, r3.wwww, r7.xyxw, r20.xyxz
mul r6.xyz, r3.xxxx, r6.yzwy
add_sat r0.x, r0.x, r0.w
mul r13.xyz, r0.xxxx, r6.xyzx
mul r13.xyz, r13.xyzx, cb4[0].yyyy
mad r7.xyw, r13.xyxz, r10.xyxz, r7.xyxw
movc r5.xzw, r5.zzzz, r14.xxyz, r7.xxyw
movc r5.xyz, r5.yyyy, v7.xxxx, r5.xzwx
ne r0.w, l(0, 0, 0, 0), cb4[3].y
movc r0.w, r0.w, r2.w, l(1)
mul r2.w, r0.w, cb4[3].x
movc r3.x, r13.w, cb4[7].x, cb4[0].w
mul r3.x, r3.x, r3.z
mad r7.xyw, cb4[12].zzzz, r17.xyxz, l(1, 1, 0, 1)
max r7.xyw, r7.xyxw, l(0, 0, 0, 0)
mul r3.y, r3.y, l(0.7)
mad r3.yzw, r3.yyyy, r9.xxyz, l(0, 1, 1, 1)
mul r3.yzw, r3.yyzw, r12.zzzz
mul r3.yzw, r3.yyzw, cb4[13].zzzz
ne r4.x, l(0, 0, 0, 0), cb3[8].w
mad r8.xyz, r26.xyzx, cb3[8].wwww, r8.xyzx
add r8.xyz, r8.xyzx, -cb3[5].yzwy
dp3 r5.w, r8.xyzx, r8.xyzx
mad_sat r5.w, r5.w, cb3[5].x, cb3[6].x
movc r5.w, r4.x, r5.w, l(1)
mul r7.xyw, r0.yyyy, r7.xyxw
mul r3.yzw, r0.yyyy, r3.yyzw
add_sat r4.z, -r4.z, l(1)
eq r8.xyz, cb4[3].yyyy, l(0, 2, 1, 0)
max r6.w, cb4[2].w, l(1)
movc r6.w, r8.x, r6.w, cb4[2].w
log r4.z, r4.z
mul r4.z, r4.z, r6.w
exp r4.z, r4.z
mad r4.z, cb4[2].z, r0.w, r4.z
mad r6.w, -cb4[3].x, r0.w, r4.z
mad_sat r6.w, cb4[3].x, r0.w, -|r6.w|
min r4.z, r2.w, r4.z
mul r6.w, r6.w, r6.w
mul r2.w, r2.w, l(3)
max r2.w, r2.w, l(1e-05)
div r2.w, r6.w, r2.w
mad r0.w, -cb4[3].x, r0.w, l(1)
mad_sat r0.w, -r2.w, r0.w, r4.z
movc r2.w, r8.y, l(8), l(255)
div r2.w, r3.x, r2.w
add_sat r2.w, -r2.w, l(1)
mul r2.w, r2.w, r2.w
mul r3.x, r2.w, l(6)
dp3 r4.z, r27.yzwy, r1.xyzx
mad_sat r4.z, r4.z, l(2), l(1)
mul r4.z, r4.z, cb3[7].w
mad r8.xyw, v2.xyxz, r4.zzzz, r27.yzyw
dp3 r4.z, r8.xywx, r8.xywx
rsq r4.z, r4.z
mul r9.xyz, r4.zzzz, r8.xywx
and r6.w, cb4[2].x, l(8388608)
mad r4.z, -r8.y, r4.z, l(1)
mul r4.z, r4.z, r4.z
add r8.xyw, cb2[3].xyxz, -cb2[4].xyxz
mad r8.xyw, r4.zzzz, r8.xyxw, cb2[4].xyxz
mul r10.xyz, r9.xyzx, l(-1, 1, 1, 0)
mad_sat r4.z, -r9.y, l(-2), l(0.75)
mul r8.xyw, r4.zzzz, r8.xyxw
mul r8.xyw, r1.wwww, r8.xyxw
lod r1.w, r9.xyzx, t13.x, s5
mad_sat r2.w, -r2.w, l(6), l(2)
mul r1.w, r1.w, r2.w
mad r1.w, r1.w, l(0.4), r3.x
mov r9.w, -r9.x
sample_l r9.xyz, r9.wyzw, t13, s5, r1.w
mul r7.xyw, r7.xyxw, r9.xyxz
sample_l r9.xyz, r10.xyzx, t13, s5, r4.y
mul r3.xyz, r3.yzwy, r9.xyzx
max r3.xyz, r3.xyzx, r7.xywx
movc r3.xyz, r6.wwww, r8.xywx, r3.xyzx
mul r3.xyz, r11.zzzz, r3.xyzx
mul r3.xyz, r0.yyyy, r3.xyzx
mul r7.xyw, r5.wwww, r3.xyxz
movc r3.xyz, r4.xxxx, r7.xywx, r3.xyzx
log r0.w, r0.w
mul r0.w, r0.w, cb2[29].z
exp r0.w, r0.w
mul_sat r1.w, r0.w, r11.z
movc r2.w, r12.y, r11.z, l(1)
mad_sat r1.w, -r1.w, r2.w, l(1)
mul r4.xyz, r1.wwww, r5.xyzx
movc r4.xyz, r8.zzzz, r5.xyzx, r4.xyzx
mad r3.xyz, r3.xyzx, r0.wwww, r4.xyzx
mad r3.xyz, r24.xyzx, r0.yyyy, r3.xyzx
mov_sat o0.w, r11.w
dp3 r0.y, r1.xyzx, r15.xyzx
add r0.y, r0.y, r0.y
mad r5.xyz, r15.xyzx, -r0.yyyy, r1.xyzx
mov r5.w, -r5.x
sample_l r4.xyz, r5.wyzw, t13, s5, l(2)
mul_sat r0.y, r4.w, l(-3)
mul r0.y, r0.y, r7.z
dp3_sat r0.w, r23.xyzx, r15.xyzx
log r0.w, r0.w
mul r0.w, r0.w, l(200)
exp r0.w, r0.w
dp3 r1.w, r15.xyzx, -cb2[0].xyzx
mov_sat r2.w, r1.w
log r2.w, r2.w
mul r2.w, r2.w, cb2[17].w
exp r2.w, r2.w
mul_sat r1.w, r1.w, l(10)
mul r1.w, r1.w, r2.w
mul r0.w, r0.w, r1.w
dp2 r0.w, r0.wwww, r0.yyyy
mul r5.xyz, r0.wwww, cb2[15].xyzx
mul r0.y, r0.y, r0.z
mul r7.xyz, r0.yyyy, cb2[15].xyzx
dp3 r0.y, r2.xyzx, r1.xyzx
mov_sat r0.y, -r0.y
mul r2.xyz, r0.yyyy, r7.xyzx
mul r2.xyz, r18.xyzx, r2.xyzx
mad r2.xyz, r2.xyzx, l(0.15, 0.15, 0.15, 0), r3.xyzx
mul r0.yzw, r0.zzzz, r4.xxyz
mad r0.yzw, r0.yyzw, l(0, 0.2, 0.2, 0.2), r2.xxyz
mad r2.xyz, r6.xyzx, r0.xxxx, cb2[1].xyzx
mul r2.xyz, r18.xyzx, r2.xyzx
mul r3.xyz, r2.xyzx, l(0.03, 0.03, 0.03, 0)
mul r0.x, r16.x, l(0.8)
add r1.w, r16.y, l(-1)
mad r0.x, r0.x, r1.w, l(1)
mad r0.yzw, -r2.xxyz, l(0, 0.03, 0.03, 0.03), r0.yyzw
mad r0.xyz, r0.xxxx, r0.yzwy, r3.xyzx
mad r0.xyz, r5.xyzx, r16.xxxx, r0.xyzx
max r0.xyz, r0.xyzx, l(0, 0, 0, 0)
mov_sat r2.z, v3.w
mul r0.w, r2.z, r2.z
mad r0.w, r2.z, r0.w, -r2.z
mad r2.x, cb2[26].w, r0.w, r2.z
mad r0.w, r2.z, r2.z, -r2.z
mad r2.y, cb2[26].w, r0.w, r2.z
dp3_sat r0.w, -r1.xyzx, cb2[0].xyzx
log r0.w, r0.w
mul r0.w, r0.w, cb2[11].z
exp r0.w, r0.w
mul r1.xyz, r0.wwww, cb2[2].xyzx
mad r1.xyz, r1.xyzx, cb2[11].yyyy, cb2[6].yzwy
add r1.xyz, -r0.xyzx, r1.xyzx
mad o0.xyz, r2.xyzx, r1.xyzx, r0.xyzx
ret 
label label[0]
ubfe r10.w, l(10), l(10), cb7[r9.w + 3].w
add r35.xyz, -r8.xyzx, cb7[r10.w + 323].xyzx
dp3 r12.x, r35.xyzx, r35.xyzx
sqrt r12.x, r12.x
div r36.xyz, r35.xyzx, r12.xxxx
dp3 r14.w, cb7[r10.w + 324].xyzx, -r36.xyzx
add_sat r14.w, -r14.w, cb7[r10.w + 324].w
ushr r15.w, cb7[r10.w + 325].w, l(16)
f16tof32 r15.w, r15.w
eq r17.w, r14.w, l(0)
dp3 r18.w, r35.xyzx, cb7[r10.w + 324].xyzx
lt r15.w, r15.w, r18.w
or r15.w, r15.w, r17.w
if_z r15.w
ushr r35.xyz, cb7[r10.w + 325].zxyz, l(16, 16, 16, 0)
f16tof32 r15.w, cb7[r10.w + 323].w
ushr r17.w, cb7[r10.w + 323].w, l(16)
f16tof32 r17.w, r17.w
f16tof32 r37, cb7[r10.w + 325].xzyw
f16tof32 r21.xyz, r35.xyzx
add r10.w, r5.x, r37.w
add_sat r10.w, r10.w, cb7[0].w
mad_sat r12.x, -r12.x, r17.w, r15.w
mul r12.x, r12.x, r12.x
dp3 r15.w, r14.xyzx, r36.xyzx
add r15.w, r15.w, l(-1)
mad_sat r15.w, r37.y, r15.w, l(1)
mul r12.x, r14.w, r12.x
mul r10.w, r10.w, r12.x
mov r37.y, r21.y
mul r35.xyz, r10.wwww, r37.xyzx
dp3 r10.w, r37.xyzx, r10.xyzx
dp3 r12.x, r37.xyzx, l(1, 1, 1, 0)
mad r12.x, r12.x, r5.w, l(0.0001)
div r10.w, r10.w, r12.x
mad r37.xyz, r10.wwww, r6.xxxx, -r10.xyzx
mad r37.xyz, r21.xxxx, r37.xyzx, r10.xyzx
mul r37.xyz, r35.xyzx, r37.xyzx
mul r37.xyz, r15.wwww, r37.xyzx
mad r30.xyz, cb4[0].yyyy, r37.xyzx, r22.xyzx
mad r36.xyz, v2.xyzx, r0.yyyy, -r36.xyzx
dp3 r10.w, r36.xyzx, r36.xyzx
rsq r10.w, r10.w
mul r36.xyz, r10.wwww, r36.xyzx
dp3_sat r10.w, -r36.xyzx, r15.xyzx
log r10.w, r10.w
mul r10.w, r10.w, l(250)
exp r10.w, r10.w
mul r10.w, r15.w, r10.w
mad r33.xyz, r10.wwww, r35.xyzx, r29.xyzx
mul r35.xyz, r15.wwww, r35.xyzx
mul r35.xyz, r21.zzzz, r35.xyzx
dp3_sat r10.w, -r36.xyzx, r14.xyzx
log r10.w, r10.w
mul r12.x, r10.w, r12.w
exp r12.x, r12.x
mul r36.xyz, r12.xxxx, r35.xyzx
mad r31.xyz, r35.xyzx, r12.xxxx, r25.xyzx
mul r10.w, r10.w, r13.z
exp r10.w, r10.w
mul r37.xyz, r10.wwww, r35.xyzx
mad r32.xyz, r35.xyzx, r10.wwww, r28.xyzx
dp3 r10.w, r36.xyzx, l(1, 1, 1, 0)
mad r16.zw, r21.xxxw, r10.wwww, r11.xxxy
dp3 r10.w, r37.xyzx, l(1, 1, 1, 0)
mad r34.xy, r21.xwxx, r10.wwww, r13.xyxx
else 
mov r16.zw, r11.xxxy
mov r34.xy, r13.xyxx
mov r30.xyz, r22.xyzx
mov r31.xyz, r25.xyzx
mov r32.xyz, r28.xyzx
mov r33.xyz, r29.xyzx
endif 
ret 
label label[1]
ubfe r10.w, l(10), l(10), cb7[r9.w + 3].w
f16tof32 r12.x, cb7[r10.w + 326].x
ushr r14.w, cb7[r10.w + 326].x, l(16)
f16tof32 r14.w, r14.w
add r21.xyz, -r8.xyzx, cb7[r10.w + 323].xyzx
dp3 r15.w, r21.xyzx, r21.xyzx
sqrt r15.w, r15.w
div r21.xyz, r21.xyzx, r15.wwww
dp3 r17.w, cb7[r10.w + 324].xyzx, -r21.xyzx
add_sat r18.w, -r17.w, cb7[r10.w + 324].w
mad_sat r12.x, -r17.w, r14.w, r12.x
eq r14.w, r18.w, l(0)
eq r17.w, r12.x, l(0)
and r14.w, r14.w, r17.w
if_z r14.w
ushr r35.xyz, cb7[r10.w + 326].yzwy, l(16, 16, 16, 0)
f16tof32 r14.w, cb7[r10.w + 323].w
ushr r17.w, cb7[r10.w + 323].w, l(16)
f16tof32 r17.w, r17.w
ushr r36, cb7[r10.w + 325], l(16, 16, 16, 16)
f16tof32 r37.xyz, cb7[r10.w + 326].yzwy
f16tof32 r35.xyz, r35.xyzx
f16tof32 r38, cb7[r10.w + 325].xzyw
f16tof32 r36, r36
mad_sat r10.w, -r15.w, r17.w, r14.w
mul r10.w, r10.w, r10.w
mul r27.x, r15.w, r35.z
mad_sat r14.w, r15.w, r35.x, -r37.x
mov_sat r27.x, r27.x
add r14.w, r14.w, -r27.x
max r14.w, r14.w, l(0)
mul r14.w, r14.w, r14.w
dp3 r15.w, r14.xyzx, r21.xyzx
mad_sat r15.w, r15.w, l(0.88), l(0.12)
mul r10.w, r10.w, r18.w
mov r37.w, r35.y
dp3 r17.w, r37.ywzy, -r21.xyzx
mov r35.xz, r38.yywy
mov r35.y, r36.z
add_sat r35.xyz, -r17.wwww, r35.xyzx
mul r12.x, r12.x, r14.w
mul r12.x, r36.w, r12.x
mad r35.xyz, r10.wwww, r35.xyzx, r12.xxxx
mul r35.xyz, r8.wwww, r35.xyzx
mov r38.y, r36.x
mul r35.xyz, r35.xyzx, r38.xyzx
mul r36.xzw, r10.xxyz, r35.xxyz
mul r36.xzw, r15.wwww, r36.xxzw
mad r30.xyz, cb4[0].yyyy, r36.xzwx, r22.xyzx
mad r21.xyz, v2.xyzx, r0.yyyy, -r21.xyzx
dp3 r10.w, r21.xyzx, r21.xyzx
rsq r10.w, r10.w
mul r21.xyz, r10.wwww, r21.xyzx
dp3_sat r10.w, -r21.xyzx, r15.xyzx
log r10.w, r10.w
mul r10.w, r10.w, l(250)
exp r10.w, r10.w
mul r10.w, r15.w, r10.w
mad r33.xyz, r10.wwww, r35.xyzx, r29.xyzx
mul r35.xyz, r15.wwww, r35.xyzx
mul r35.xyz, r36.yyyy, r35.xyzx
dp3_sat r10.w, -r21.xyzx, r14.xyzx
log r10.w, r10.w
mul r12.x, r10.w, r12.w
exp r12.x, r12.x
mul r21.xyz, r12.xxxx, r35.xyzx
mad r31.xyz, r35.xyzx, r12.xxxx, r25.xyzx
mul r10.w, r10.w, r13.z
exp r10.w, r10.w
mul r36.xyz, r10.wwww, r35.xyzx
mad r32.xyz, r35.xyzx, r10.wwww, r28.xyzx
dp3 r10.w, r21.xyzx, l(1, 1, 1, 0)
add r16.zw, r10.wwww, r11.xxxy
dp3 r10.w, r36.xyzx, l(1, 1, 1, 0)
add r34.xy, r10.wwww, r13.xyxx
else 
mov r16.zw, r11.xxxy
mov r34.xy, r13.xyxx
mov r30.xyz, r22.xyzx
mov r31.xyz, r25.xyzx
mov r32.xyz, r28.xyzx
mov r33.xyz, r29.xyzx
endif 
ret 
label label[2]
ubfe r10.w, l(10), l(10), cb7[r9.w + 3].w
ushr r21.xy, cb7[r10.w + 324].zwzz, l(16, 16, 0, 0)
f16tof32 r35.xy, cb7[r10.w + 324].zwzz
f16tof32 r35.zw, r21.xxxy
f16tof32 r12.x, cb7[r10.w + 323].w
ushr r14.w, cb7[r10.w + 323].w, l(16)
f16tof32 r14.w, r14.w
add r21.xyz, r8.xyzx, -cb7[r10.w + 323].xyzx
dp3 r15.w, r21.xzyx, r35.xyzx
mul_sat r15.w, r35.w, r15.w
mad r21.xyz, r15.wwww, r35.xzyx, cb7[r10.w + 323].xyzx
add r21.xyz, -r8.xyzx, r21.xyzx
dp3 r17.w, r21.xyzx, r21.xyzx
sqrt r17.w, r17.w
mad_sat r12.x, -r17.w, r14.w, r12.x
mul r12.x, r12.x, r12.x
ne r14.w, r12.x, l(0)
if_nz r14.w
ushr r34.zw, cb7[r10.w + 324].xxxy, l(0, 0, 16, 16)
f16tof32 r36.xy, cb7[r10.w + 324].xyxx
f16tof32 r36.zw, r34.zzzw
ushr r37, cb7[r10.w + 325].zwxy, l(16, 16, 16, 16)
f16tof32 r38, cb7[r10.w + 325].zxwy
f16tof32 r37, r37
div r21.xyz, r21.xyzx, r17.wwww
mov r39.xz, r38.yywy
mov r39.y, r37.z
dp3 r14.w, r39.xyzx, -r21.xyzx
add_sat r14.w, -r14.w, r37.w
dp3 r17.w, r14.xyzx, r21.xyzx
add r17.w, r17.w, l(-1)
mad_sat r17.w, r37.y, r17.w, l(1)
mul r12.x, r12.x, r14.w
mov r38.y, r37.x
mad r36.xyz, r38.xyzx, r15.wwww, r36.xzyx
mul r36.xyz, r12.xxxx, r36.xyzx
mul r37.xzw, r10.xxyz, r36.xxyz
mul r37.xzw, r17.wwww, r37.xxzw
mad r30.xyz, cb4[0].yyyy, r37.xzwx, r22.xyzx
mad r21.xyz, v2.xyzx, r0.yyyy, -r21.xyzx
dp3 r12.x, r21.xyzx, r21.xyzx
rsq r12.x, r12.x
mul r21.xyz, r12.xxxx, r21.xyzx
dp3_sat r12.x, -r21.xyzx, r15.xyzx
log r12.x, r12.x
mul r12.x, r12.x, l(250)
exp r12.x, r12.x
mul r12.x, r17.w, r12.x
mad r33.xyz, r12.xxxx, r36.xyzx, r29.xyzx
ne r12.x, r36.w, l(0)
if_nz r12.x
add r21.xyz, -r8.xyzx, cb7[r10.w + 323].xyzx
dp3 r10.w, r26.xyzx, r21.xyzx
dp3 r12.x, r26.xzyx, r35.xyzx
dp3 r14.w, r21.xzyx, r35.xyzx
mad r10.w, r10.w, r12.x, -r14.w
dp3 r14.w, r35.xyzx, r35.xyzx
mad r12.x, -r12.x, r12.x, r14.w
div_sat r10.w, r10.w, r12.x
mad r21.xyz, r10.wwww, r35.xzyx, r21.xyzx
dp3 r10.w, r21.xyzx, r26.xyzx
mad r35.xyz, r10.wwww, r26.xyzx, -r21.xyzx
add r10.w, -r37.y, l(1.2)
mul r10.w, r10.w, l(0.25)
dp3 r12.x, r35.xyzx, r35.xyzx
sqrt r12.x, r12.x
div_sat r10.w, r10.w, r12.x
mad r21.xyz, r35.xyzx, r10.wwww, r21.xyzx
dp3 r10.w, r21.xyzx, r21.xyzx
rsq r10.w, r10.w
mad r21.xyz, -r21.xyzx, r10.wwww, r1.xyzx
dp3 r10.w, r21.xyzx, r21.xyzx
rsq r10.w, r10.w
mul r21.xyz, r10.wwww, r21.xyzx
dp3_sat r10.w, -r21.xyzx, r14.xyzx
mul r21.xyz, r17.wwww, r36.xyzx
log r10.w, r10.w
mul r10.w, r10.w, r12.w
exp r10.w, r10.w
mul r21.xyz, r10.wwww, r21.xyzx
mul r35.xyz, r36.wwww, r21.xyzx
mad r31.xyz, r21.xyzx, r36.wwww, r25.xyzx
dp3 r10.w, r35.xyzx, l(1, 1, 1, 0)
add r16.zw, r10.wwww, r11.xxxy
else 
mov r31.xyz, r25.xyzx
mov r16.zw, r11.xxxy
endif 
else 
mov r30.xyz, r22.xyzx
mov r31.xyz, r25.xyzx
mov r33.xyz, r29.xyzx
mov r16.zw, r11.xxxy
endif 
mov r32.xyz, r28.xyzx
mov r34.xy, r13.xyxx
ret 
label label[3]
mov r30.xyz, r22.xyzx
mov r31.xyz, r25.xyzx
mov r32.xyz, r28.xyzx
mov r33.xyz, r29.xyzx
mov r16.zw, r11.xxxy
mov r34.xy, r13.xyxx
ret 
// instr=1503 tex/ld=54
