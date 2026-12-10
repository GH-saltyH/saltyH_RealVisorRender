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
// cbuffer cbMaterial size=112
//    +0 ksAmbient (4)
//    +4 ksDiffuse (4)
//    +8 ksSpecular (4)
//    +12 ksSpecularEXP (4)
//    +16 ksEmissive (12)
//    +28 ksAlphaRef (4) unused
//    +32 extFlags (4)
//    +36 extExtraSharpLocalReflections (4) unused
//    +40 fresnelC (4)
//    +44 fresnelEXP (4)
//    +48 fresnelMaxLevel (4)
//    +52 extColoredReflection (4)
//    +56 extColoredReflectionNorm (4)
//    +60 extColoredBaseReflection (4)
//    +64 isAdditive (4)
//    +68 useDetail (4)
//    +72 detailUVMultiplier (4)
//    +76 shadowBiasMult (4)
//    +80 nmObjectSpace (4)
//    +84 sunSpecular (4)
//    +88 sunSpecularEXP (4)
//    +92 seasonAutumn (4)
//    +96 seasonWinter (4)
//    +100 extBounceBack (4)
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
//    +0 ksWorld (64)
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
//    +288 extEmissiveMults (16)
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
// ISGN | SV_POSITION0 r0 sv1 maskf; TEXCOORD0 r1 sv0 mask7; OCCLUSION0 r1 sv0 mask8; TEXCOORD1 r2 sv0 mask7; TEXCOORD2 r3 sv0 mask3; TEXCOORD8 r3 sv0 mask4; TEXCOORD3 r4 sv0 maskf; TEXCOORD6 r5 sv0 mask7; TEXCOORD7 r6 sv0 mask7; COLOR0 r7 sv0 mask1; POSITION2 r8 sv0 mask7; NORMAL2 r9 sv0 mask7
// OSGN | SV_Target0 r0 sv0 maskf
ps_5_0
dcl_globalFlags 0x1
dcl_immediateConstantBuffer { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0.0362914, -0.672988, 0.673966, 0, 0.260494, 0.381918, 0.462298, 0, -0.827618, 0.131022, 0.837925, 0 }
dcl_constantbuffer cb4[7]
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
dcl_input_ps linear v3.xy
dcl_input_ps linear v3.z
dcl_input_ps linear v4.xyz
dcl_input_ps linear v5.xyz
dcl_input_ps linear v6.xyz
dcl_input_ps linear centroid v7.x
dcl_input_ps linear v8.xyz
dcl_input_ps linear v9.xyz
dcl_output o0
dcl_temps 38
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
min r7.x, r0.w, r7.y
mad_sat r1.w, r7.x, l(3), l(-1)
dp3 r3.w, r2.xyzx, cb2[0].xyzx
mov r8.xyz, v2.xyzx
mov r8.w, l(1)
dp4 r9.x, r8, cb2[21]
dp4 r9.y, r8, cb2[22]
sample_l r4.w, r9.xyxx, t15.yzwx, s8, l(0)
mad_sat r4.w, -r4.w, cb2[20].w, l(1)
dp3 r5.x, r2.xyzx, -cb2[0].xyzx
mul r5.x, r5.x, l(50)
max r5.x, r5.x, l(0)
mad r8.xyz, v4.xyzx, cb3[8].xyzx, cb3[7].xyzx
mad r9.xyz, v4.xyzx, cb3[10].xyzx, cb3[9].xyzx
mad r10.xyz, v4.xyzx, cb3[12].xyzx, cb3[11].xyzx
lt r7.zw, |v4.xxxy|, l(0, 0, 1, 1)
and r5.w, r7.w, r7.z
lt r7.zw, |r8.xxxy|, l(0, 0, 1, 1)
and r6.x, r7.w, r7.z
lt r7.zw, |r9.xxxy|, l(0, 0, 1, 1)
and r7.z, r7.w, r7.z
lt r11.xy, |r10.xyxx|, l(1, 1, 0, 0)
and r7.w, r11.y, r11.x
movc r7.w, r7.w, l(3), l(-1)
movc r7.z, r7.z, l(2), r7.w
movc r6.x, r6.x, l(1), r7.z
movc r5.w, r5.w, l(0), r6.x
ieq r6.x, r5.w, l(-1)
if_nz r6.x
min r6.x, r1.w, r5.x
mul r6.x, r4.w, r6.x
else 
add r7.z, cb4[4].w, l(1)
add r7.w, -|r3.w|, l(1)
mul r7.w, r7.w, r7.w
max r7.w, r7.w, l(0.1)
mul r7.z, r7.z, r7.w
mov x0[0].xyz, v4.xyzx
mov x0[1].xyz, r8.xyzx
mov x0[2].xyz, r9.xyzx
mov x0[3].xyz, r10.xyzx
mov r8.xyz, x0[r5.w].xyzx
dp4 r7.w, cb3[13], icb[r5.w]
itof r9.z, r5.w
mad r7.w, -r7.z, r7.w, r8.z
mad r8.zw, r8.xxxy, l(0, 0, 0.5, -0.5), l(0, 0, 0.5, 0.5)
mad r8.zw, r8.zzzw, cb3[10].wwww, l(0, 0, 0.5, 0.5)
round_ni r10.xy, r8.zwzz
add r8.zw, r8.zzzw, -r10.xxxy
add r10.xy, r10.xyxx, l(-0.5, -0.5, 0, 0)
mul r10.zw, r10.xxxy, cb3[4].wwww
mul_sat r9.w, r7.w, l(40)
add r11.x, -r7.w, l(1)
mul_sat r11.x, r11.x, l(40)
mul r9.w, r9.w, r11.x
mul r9.w, r9.w, cb3[9].w
mad r11.xy, -r8.wzww, l(3, 3, 0, 0), l(4, 4, 0, 0)
mad r11.zw, r8.zzzw, l(0, 0, 3, 3), l(0, 0, 1, 1)
mad r12.xy, -r8.zwzz, l(2, 2, 0, 0), l(3, 3, 0, 0)
div r12.xy, r12.xyxx, r11.yxyy
add r12.zw, r8.zzzw, l(0, 0, 3, 3)
div r8.zw, r8.zzzw, r11.zzzw
add r13.xw, r12.xxxy, l(-2, 0, 0, -2)
mul r13.yz, r12.wwzw, l(0, 0.142857, 0.142857, 0)
add r12.xy, r8.zwzz, l(2, 2, 0, 0)
mul r8.z, r11.x, r11.y
mul r14, r13.xwzw, cb3[4].wwww
mad r9.xy, r10.xyxx, cb3[4].wwww, r14.xyxx
sample_c_lz r8.w, r9.xyzx, t14.xxxx, s1, r7.w
mul r14.xy, r11.xyxx, l(7, 7, 0, 0)
mad r9.xy, r10.xyxx, cb3[4].wwww, r14.zwzz
sample_c_lz r14.z, r9.xyzx, t14.xxxx, s1, r7.w
mul r14.x, r14.z, r14.x
mad r8.z, r8.z, r8.w, r14.x
mul r11.xy, r11.xyxx, r11.zwzz
mov r12.zw, r13.wwwy
mul r15, r12.xzxw, cb3[4].wwww
mad r9.xy, r10.xyxx, cb3[4].wwww, r15.xyxx
sample_c_lz r8.w, r9.xyzx, t14.xxxx, s1, r7.w
mad r8.z, r11.x, r8.w, r8.z
mul r16, r13.xyzy, cb3[4].wwww
mad r9.xy, r10.xyxx, cb3[4].wwww, r16.xyxx
sample_c_lz r8.w, r9.xyzx, t14.xxxx, s1, r7.w
mad r8.z, r14.y, r8.w, r8.z
mad r9.xy, r10.xyxx, cb3[4].wwww, r16.zwzz
sample_c_lz r8.w, r9.xyzx, t14.xxxx, s1, r7.w
mad r8.z, r8.w, l(49), r8.z
mul r12.zw, r11.zzzw, l(0, 0, 7, 7)
mad r9.xy, r10.xyxx, cb3[4].wwww, r15.zwzz
sample_c_lz r8.w, r9.xyzx, t14.xxxx, s1, r7.w
mad r8.z, r12.z, r8.w, r8.z
mov r13.y, r12.y
mul r13, r13.xyzy, cb3[4].wwww
mad r9.xy, r10.xyxx, cb3[4].wwww, r13.xyxx
sample_c_lz r8.w, r9.xyzx, t14.xxxx, s1, r7.w
mad r8.z, r11.y, r8.w, r8.z
mad r9.xy, r10.xyxx, cb3[4].wwww, r13.zwzz
sample_c_lz r8.w, r9.xyzx, t14.xxxx, s1, r7.w
mad r8.z, r12.w, r8.w, r8.z
mul r8.w, r11.w, r11.z
mad r9.xy, r12.xyxx, cb3[4].wwww, r10.zwzz
sample_c_lz r7.w, r9.xyzx, t14.xxxx, s1, r7.w
mad r7.w, r8.w, r7.w, r8.z
mad r7.w, r7.w, l(0.00694444), l(-1)
mad r7.w, r9.w, r7.w, l(1)
max r8.x, |r8.y|, |r8.x|
dp4 r8.y, cb3[14], icb[r5.w]
mad_sat r8.y, r0.x, r8.y, l(-1)
mad_sat r8.x, r8.x, l(5), l(-4)
ine r8.z, r5.w, l(3)
ne r8.w, l(0, 0, 0, 0), r8.y
and r8.z, r8.w, r8.z
if_nz r8.z
iadd r8.z, r5.w, l(1)
mov r9.xyz, x0[r8.z].xyzx
add r8.w, -r8.x, l(1)
dp3 r5.w, cb3[6].yzwy, icb[r5.w].xyzx
max r9.w, |r9.y|, |r9.x|
add r9.w, -r9.w, l(1)
max r9.w, r9.w, l(0)
mul r9.w, r8.x, r9.w
mul r10.x, r8.y, r9.w
mad r5.w, r8.w, r5.w, r9.w
div r5.w, r10.x, r5.w
ne r8.w, l(0, 0, 0, 0), r5.w
if_nz r8.w
dp4 r8.w, cb3[13], icb[r8.z]
itof r10.z, r8.z
mad r7.z, -r7.z, r8.w, r9.z
mad r8.zw, r9.xxxy, l(0, 0, 0.5, -0.5), l(0, 0, 0.5, 0.5)
mad r8.zw, r8.zzzw, cb3[10].wwww, l(0, 0, 0.5, 0.5)
round_ni r9.xy, r8.zwzz
add r8.zw, r8.zzzw, -r9.xxxy
add r9.xy, r9.xyxx, l(-0.5, -0.5, 0, 0)
mul r9.zw, r9.xxxy, cb3[4].wwww
mul_sat r10.w, r7.z, l(40)
add r11.x, -r7.z, l(1)
mul_sat r11.x, r11.x, l(40)
mul r10.w, r10.w, r11.x
mul r10.w, r10.w, cb3[9].w
mad r11.xy, -r8.wzww, l(3, 3, 0, 0), l(4, 4, 0, 0)
mad r11.zw, r8.zzzw, l(0, 0, 3, 3), l(0, 0, 1, 1)
mad r12.xy, -r8.zwzz, l(2, 2, 0, 0), l(3, 3, 0, 0)
div r12.xy, r12.xyxx, r11.yxyy
add r12.zw, r8.zzzw, l(0, 0, 3, 3)
div r8.zw, r8.zzzw, r11.zzzw
add r13.xw, r12.xxxy, l(-2, 0, 0, -2)
mul r13.yz, r12.wwzw, l(0, 0.142857, 0.142857, 0)
add r12.xy, r8.zwzz, l(2, 2, 0, 0)
mul r8.z, r11.x, r11.y
mul r14, r13.xwzw, cb3[4].wwww
mad r10.xy, r9.xyxx, cb3[4].wwww, r14.xyxx
sample_c_lz r8.w, r10.xyzx, t14.xxxx, s1, r7.z
mul r14.xy, r11.xyxx, l(7, 7, 0, 0)
mad r10.xy, r9.xyxx, cb3[4].wwww, r14.zwzz
sample_c_lz r14.z, r10.xyzx, t14.xxxx, s1, r7.z
mul r14.x, r14.z, r14.x
mad r8.z, r8.z, r8.w, r14.x
mul r11.xy, r11.xyxx, r11.zwzz
mov r12.zw, r13.wwwy
mul r15, r12.xzxw, cb3[4].wwww
mad r10.xy, r9.xyxx, cb3[4].wwww, r15.xyxx
sample_c_lz r8.w, r10.xyzx, t14.xxxx, s1, r7.z
mad r8.z, r11.x, r8.w, r8.z
mul r16, r13.xyzy, cb3[4].wwww
mad r10.xy, r9.xyxx, cb3[4].wwww, r16.xyxx
sample_c_lz r8.w, r10.xyzx, t14.xxxx, s1, r7.z
mad r8.z, r14.y, r8.w, r8.z
mad r10.xy, r9.xyxx, cb3[4].wwww, r16.zwzz
sample_c_lz r8.w, r10.xyzx, t14.xxxx, s1, r7.z
mad r8.z, r8.w, l(49), r8.z
mul r12.zw, r11.zzzw, l(0, 0, 7, 7)
mad r10.xy, r9.xyxx, cb3[4].wwww, r15.zwzz
sample_c_lz r8.w, r10.xyzx, t14.xxxx, s1, r7.z
mad r8.z, r12.z, r8.w, r8.z
mov r13.y, r12.y
mul r13, r13.xyzy, cb3[4].wwww
mad r10.xy, r9.xyxx, cb3[4].wwww, r13.xyxx
sample_c_lz r8.w, r10.xyzx, t14.xxxx, s1, r7.z
mad r8.z, r11.y, r8.w, r8.z
mad r10.xy, r9.xyxx, cb3[4].wwww, r13.zwzz
sample_c_lz r8.w, r10.xyzx, t14.xxxx, s1, r7.z
mad r8.z, r12.w, r8.w, r8.z
mul r8.w, r11.w, r11.z
mad r10.xy, r12.xyxx, cb3[4].wwww, r9.zwzz
sample_c_lz r7.z, r10.xyzx, t14.xxxx, s1, r7.z
mad r7.z, r8.w, r7.z, r8.z
mad r7.z, r7.z, l(0.00694444), l(-1)
mad r7.z, r10.w, r7.z, l(1)
add r7.z, -r7.w, r7.z
mad r7.w, r5.w, r7.z, r7.w
endif 
else 
mad r5.w, r8.y, r8.x, l(-0.9)
mul r5.w, r5.w, l(10)
max r5.w, r5.w, l(0)
add r1.w, r1.w, -r7.w
mad r7.w, r5.w, r1.w, r7.w
endif 
min r1.w, r5.x, r7.w
mul r6.x, r1.w, r4.w
endif 
add r8.xyz, -cb0[12].xyzx, cb0[19].xyzx
lt r1.w, v0.x, cb0[19].w
and r4.w, r1.w, l(1)
mad r8.xyz, r8.xyzx, r4.wwww, v2.xyzx
add r9.xyz, r8.xyzx, -cb3[5].yzwy
dp3 r4.w, r9.xyzx, r9.xyzx
mad_sat r4.w, r4.w, cb3[5].x, cb3[6].x
add r5.x, r4.w, l(-1)
mad r5.x, cb3[12].w, r5.x, l(1)
sample r9, v3.xyxx, t0, s0
sample r10, v3.xyxx, t2, s0
mul_sat r5.w, v1.w, l(1.25)
and r11, cb4[2].xxxx, l(16, 512, 65536, 16384)
sqrt r7.z, r0.x
mul r7.w, r7.z, cb2[14].w
lt r8.w, l(0.4), |r2.y|
movc r8.w, r8.w, l(30), l(20)
div r8.w, r7.w, r8.w
lt r12.x, l(1), r8.w
if_nz r12.x
mov r12.xyz, r2.xyzx
mov r13.xy, l(0, 0, 0, 0)
mov r12.w, cb2[9].w
else 
dp3 r14.x, v9.xyzx, v9.xyzx
rsq r14.x, r14.x
mul r14.xyz, r14.xxxx, v9.xyzx
add r15.xyz, v2.xyzx, cb0[12].xyzx
add r16.xy, v1.wwww, l(-1, -0.2, 0, 0)
mul_sat r15.w, r16.y, l(1.25)
mov_sat r16.x, r16.x
movc r16.y, r11.x, l(0.5), l(0.75)
mul r17.xyz, r16.yyyy, v8.xzyx
mad r18.xyz, r2.xyzx, l(0.2, 0.2, 0.2, 0), r15.xyzx
mov r18.w, l(1)
dp4 r15.x, r18, cb5[16]
dp4 r15.y, r18, cb5[17]
dp4 r15.z, r18, cb5[18]
add r16.yz, r15.xxyx, l(0, -0.5, -0.5, 0)
lt r16.yz, l(0, 0.5, 0.5, 0), |r16.yyzy|
or r16.y, r16.z, r16.y
lt r16.z, r15.z, l(1)
if_nz r16.z
movc r18.z, r11.x, l(1), l(0)
mov r16.zw, l(0, 0, 0, 0)
loop 
uge r18.w, r16.w, l(3)
breakc_nz r18.w
mad r18.xy, icb[r16.w + 4].xyxx, l(0.002, 0.002, 0, 0), r15.xyxx
sample_c_lz r18.x, r18.xyzx, t29.xxxx, s1, r15.z
add r16.z, r16.z, r18.x
iadd r16.w, r16.w, l(1)
endloop 
mul r15.x, r16.z, l(0.333333)
else 
mov r15.x, l(1)
endif 
movc r15.x, r16.y, l(1), r15.x
add r15.y, -r15.x, l(1)
mad r15.x, r16.x, r15.y, r15.x
mul r15.y, r15.w, cb5[13].x
mul r15.x, r15.x, r15.y
mov_sat r15.z, cb5[13].y
mul r15.x, r15.z, r15.x
mul_sat r15.z, cb2[9].z, l(1000)
mul r15.x, r15.z, r15.x
mad r15.z, v1.y, r0.z, l(0.95)
mul_sat r15.z, r15.z, l(4)
and r15.w, cb4[2].x, l(1024)
mul r16, cb5[12].yxxy, l(1, -1, -1, 1)
dp2 r18.y, r16.yxyy, r17.yzyy
dp2 r17.w, cb5[12].yxyy, r17.yzyy
dp2 r19.x, r16.xyxx, r14.yzyy
dp2 r14.w, cb5[12].xyxx, r14.yzyy
mul r19.yz, r17.xxwx, l(0, 3.6, 3.6, 0)
lt r19.w, l(0.4), r19.x
if_nz r19.w
mul r20.xy, r17.xwxx, l(0.18, 0.18, 0, 0)
sample r19.w, r20.xyxx, t20.yzwx, s0
deriv_rtx_coarse r20.xy, r19.yzyy
deriv_rty_coarse r19.yz, r19.yyzy
mul r19.w, r19.w, l(8)
round_ni r20.z, r19.w
frc r19.w, r19.w
mul r21.xy, r20.zzzz, l(3, 7, 0, 0)
sincos r21.xy, null, r21.xyxx
add r20.z, r20.z, l(1)
mul r20.zw, r20.zzzz, l(0, 0, 3, 7)
sincos r20.zw, null, r20.zzzw
mad r21.xy, r17.xwxx, l(3.6, 3.6, 0, 0), r21.xyxx
sample_d r21, r21.xyxx, t27, s0, r20.xyxx, r19.yzyy
mad r20.zw, r17.xxxw, l(0, 0, 3.6, 3.6), r20.zzzw
sample_d r20, r20.zwzz, t27, s0, r20.xyxx, r19.yzyy
add r22, -r20, r21
dp4 r19.y, r22, l(1, 1, 1, 1)
mad r19.y, -r19.y, l(0.1), r19.w
add r19.y, r19.y, l(-0.2)
mul_sat r19.y, r19.y, l(1.66667)
mad r19.z, r19.y, l(-2), l(3)
mul r19.y, r19.y, r19.y
mul r19.y, r19.y, r19.z
add r20.xyz, -r21.xywx, r20.xywx
mad r19.yzw, r19.yyyy, r20.xxyz, r21.xxyw
dp2 r20.y, r16.xyxx, cb5[14].yzyy
dp2 r20.z, cb5[12].xyxx, cb5[14].yzyy
dp2 r21.y, r16.xyxx, cb5[15].yzyy
dp2 r21.z, cb5[12].xyxx, cb5[15].yzyy
mov r21.x, cb5[15].x
mov r20.x, cb5[14].x
mad r16.xy, r19.yzyy, l(2, 2, 0, 0), l(-1, -1, 0, 0)
dp2 r19.y, r16.xyxx, r16.xyxx
add r19.y, -r19.y, l(1)
max r19.y, r19.y, l(0)
sqrt r19.y, r19.y
mul r21.xyz, -r21.xyzx, r16.yyyy
mad r20.xyz, r16.xxxx, -r20.xyzx, r21.xyzx
mad r20.xyz, r19.yyyy, r2.yzxy, r20.yzxy
mad r16.x, r7.z, cb2[14].w, l(-20)
mad_sat r16.x, r16.x, l(-0.1), l(1)
mul r20.w, r16.x, r19.w
mov r21.xy, r20.zwzz
mov r12.w, l(0)
else 
mov r2.w, l(0)
mov r21.xy, r2.xwxx
mov r20.xy, r2.yzyy
mov r12.w, cb2[9].w
endif 
lt r2.w, r19.x, l(0.8)
lt r7.w, r7.w, l(20)
and r2.w, r2.w, r7.w
if_nz r2.w
mov r18.zw, r17.xxxw
mul r19.yzw, r18.zzyw, l(0, 3, 3, 3)
dp2 r2.w, r14.xwxx, r14.xwxx
rsq r2.w, r2.w
mul r16.xy, r2.wwww, r14.xwxx
lt r2.w, |r16.y|, l(0.7071)
movc r22.yz, r2.wwww, r19.wwzw, r19.yyzy
max r2.w, -r16.y, r16.x
lt r2.w, l(0.7071), r2.w
movc r22.x, r2.w, -r22.y, r22.y
mul r2.w, r16.y, r16.x
lt r2.w, r2.w, l(0)
movc r23, r2.wwww, l(0.7071, 0.7071, -0.7071, 0.7071), l(0.7071, -0.7071, -0.7071, -0.7071)
dp2 r18.x, r19.ywyy, r23.xyxx
mul r18.zw, r22.xxxz, l(0, 0, 1, -1)
mul r22.yz, r18.xxyx, l(0, 1, -3, 0)
lt r2.w, r16.y, l(0)
movc r22.x, r2.w, -r18.x, r22.y
dp2 r2.w, r16.xyxx, r23.zwzz
mad_sat r2.w, |r2.w|, l(4), l(-3)
sample r18.xyz, r18.zwzz, t28.xywz, s0
sample r19.yzw, r22.xzxx, t28.zxyw, s0
add r19.yzw, -r18.xxyz, r19.yyzw
mad r18.xyz, r2.wwww, r19.yzwy, r18.xyzx
mov r22.xy, cb5[12].yxyy
mov r22.z, l(0)
mul r19.yzw, r2.zzxy, r22.xxyz
mad r19.yzw, r2.yyzx, r22.yyzx, -r19.yyzw
dp3 r2.w, r19.yzwy, r19.yzwy
rsq r2.w, r2.w
mul r19.yzw, r2.wwww, r19.yyzw
mul r22.xyz, r2.zxyz, r19.zwyz
mad r22.xyz, r2.yzxy, r19.wyzw, -r22.xyzx
dp3 r2.w, r22.xyzx, r22.xyzx
rsq r2.w, r2.w
mul r22.xyz, r2.wwww, r22.xyzx
mad r16.xy, r18.xyxx, l(2, 2, 0, 0), l(-1, -1, 0, 0)
dp2 r2.w, r16.xyxx, r16.xyxx
add r2.w, -r2.w, l(1)
max r2.w, r2.w, l(0)
sqrt r2.w, r2.w
mul r18.xyw, -r22.xyxz, r16.yyyy
mad r18.xyw, r16.xxxx, -r19.yzyw, r18.xyxw
mad r22.xyz, r2.wwww, r2.xyzx, r18.xywx
mad r2.w, r7.z, cb2[14].w, l(-14)
mad_sat r2.w, r2.w, l(-0.166667), l(1)
mul r22.w, r2.w, r18.z
else 
mov r22.xyz, r2.xyzx
mov r22.w, l(0)
endif 
dp2 r21.z, cb5[12].yxyy, r20.xyxx
dp2 r21.w, r16.zwzz, r20.xyxx
add r2.w, r19.x, l(-0.4)
mul_sat r2.w, r2.w, l(2.5)
add r16, r21.xzwy, -r22
mad r16, r2.wwww, r16, r22
ne r2.w, l(0, 0, 0, 0), cb5[13].w
if_nz r2.w
mul r18, cb5[12].wzzw, l(1, -1, -1, 1)
dp2 r19.w, r18.yxyy, r17.yzyy
dp2 r19.y, cb5[12].wzww, r17.yzyy
dp2 r2.w, r18.xyxx, r14.yzyy
dp2 r20.y, cb5[12].zwzz, r14.yzyy
mov r19.z, r17.x
mul r20.zw, r19.zzzy, l(0, 0, 3.6, 3.6)
lt r14.w, l(0.4), r2.w
if_nz r14.w
mul r21.xy, r19.zyzz, l(0.18, 0.18, 0, 0)
sample r14.w, r21.xyxx, t20.yzwx, s0
deriv_rtx_coarse r21.xy, r20.zwzz
deriv_rty_coarse r20.zw, r20.zzzw
mul r14.w, r14.w, l(8)
round_ni r17.w, r14.w
frc r14.w, r14.w
mul r21.zw, r17.wwww, l(0, 0, 3, 7)
sincos r21.zw, null, r21.zzzw
add r17.w, r17.w, l(1)
mul r22.xy, r17.wwww, l(3, 7, 0, 0)
sincos r22.xy, null, r22.xyxx
mad r21.zw, r19.zzzy, l(0, 0, 3.6, 3.6), r21.zzzw
sample_d r23, r21.zwzz, t27, s0, r21.xyxx, r20.zwzz
mad r21.zw, r19.zzzy, l(0, 0, 3.6, 3.6), r22.xxxy
sample_d r21, r21.zwzz, t27, s0, r21.xyxx, r20.zwzz
add r22, -r21, r23
dp4 r17.w, r22, l(1, 1, 1, 1)
mad r14.w, -r17.w, l(0.1), r14.w
add r14.w, r14.w, l(-0.2)
mul_sat r14.w, r14.w, l(1.66667)
mad r17.w, r14.w, l(-2), l(3)
mul r14.w, r14.w, r14.w
mul r14.w, r14.w, r17.w
add r21.xyz, -r23.xywx, r21.xywx
mad r21.xyz, r14.wwww, r21.xyzx, r23.xywx
dp2 r22.y, r18.xyxx, cb5[14].yzyy
dp2 r22.z, cb5[12].zwzz, cb5[14].yzyy
dp2 r23.y, r18.xyxx, cb5[15].yzyy
dp2 r23.z, cb5[12].zwzz, cb5[15].yzyy
mov r23.x, cb5[15].x
mov r22.x, cb5[14].x
mad r18.xy, r21.xyxx, l(2, 2, 0, 0), l(-1, -1, 0, 0)
dp2 r14.w, r18.xyxx, r18.xyxx
add r14.w, -r14.w, l(1)
max r14.w, r14.w, l(0)
sqrt r14.w, r14.w
mul r21.xyw, -r23.xyxz, r18.yyyy
mad r21.xyw, r18.xxxx, -r22.xyxz, r21.xyxw
mad r22.xyz, r14.wwww, r2.yzxy, r21.ywxy
mad r14.w, r7.z, cb2[14].w, l(-20)
mad_sat r14.w, r14.w, l(-0.1), l(1)
mul r22.w, r14.w, r21.z
mov r21.xy, r22.zwzz
mov r12.w, l(0)
else 
mov r21.x, r2.x
mov r21.y, l(0)
mov r22.xy, r2.yzyy
endif 
lt r14.w, r2.w, l(0.8)
and r7.w, r7.w, r14.w
if_nz r7.w
mul r23.xyz, r19.zwyz, l(3, 3, 3, 0)
mov r20.x, r14.x
dp2 r7.w, r20.xyxx, r20.xyxx
rsq r7.w, r7.w
mul r18.xy, r7.wwww, r20.xyxx
lt r7.w, |r18.y|, l(0.7071)
movc r20.yz, r7.wwww, r23.zzyz, r23.xxyx
max r7.w, -r18.y, r18.x
lt r7.w, l(0.7071), r7.w
movc r20.x, r7.w, -r20.y, r20.y
mul r7.w, r18.y, r18.x
lt r7.w, r7.w, l(0)
movc r24, r7.wwww, l(0.7071, 0.7071, -0.7071, 0.7071), l(0.7071, -0.7071, -0.7071, -0.7071)
dp2 r19.x, r23.xzxx, r24.xyxx
mul r19.yz, r20.xxzx, l(0, 1, -1, 0)
mul r20.yz, r19.xxwx, l(0, 1, -3, 0)
lt r7.w, r18.y, l(0)
movc r20.x, r7.w, -r19.x, r20.y
dp2 r7.w, r18.xyxx, r24.zwzz
mad_sat r7.w, |r7.w|, l(4), l(-3)
sample r19.xyz, r19.yzyy, t28.xywz, s0
sample r20.xyz, r20.xzxx, t28.xywz, s0
add r20.xyz, -r19.xyzx, r20.xyzx
mad r19.xyz, r7.wwww, r20.xyzx, r19.xyzx
mov r20.xy, cb5[12].wzww
mov r20.z, l(0)
mul r23.xyz, r2.zxyz, r20.xyzx
mad r20.xyz, r2.yzxy, r20.yzxy, -r23.xyzx
dp3 r7.w, r20.xyzx, r20.xyzx
rsq r7.w, r7.w
mul r20.xyz, r7.wwww, r20.xyzx
mul r23.xyz, r2.zxyz, r20.yzxy
mad r23.xyz, r2.yzxy, r20.zxyz, -r23.xyzx
dp3 r7.w, r23.xyzx, r23.xyzx
rsq r7.w, r7.w
mul r23.xyz, r7.wwww, r23.xyzx
mad r18.xy, r19.xyxx, l(2, 2, 0, 0), l(-1, -1, 0, 0)
dp2 r7.w, r18.xyxx, r18.xyxx
add r7.w, -r7.w, l(1)
max r7.w, r7.w, l(0)
sqrt r7.w, r7.w
mul r19.xyw, -r23.xyxz, r18.yyyy
mad r19.xyw, r18.xxxx, -r20.xyxz, r19.xyxw
mad r20.xyz, r7.wwww, r2.xyzx, r19.xywx
mad r7.w, r7.z, cb2[14].w, l(-14)
mad_sat r7.w, r7.w, l(-0.166667), l(1)
mul r20.w, r7.w, r19.z
else 
mov r20.xyz, r2.xyzx
mov r20.w, l(0)
endif 
dp2 r21.z, cb5[12].wzww, r22.xyxx
dp2 r21.w, r18.zwzz, r22.xyxx
add r2.w, r2.w, l(-0.4)
mul_sat r2.w, r2.w, l(2.5)
add r18, -r20, r21.xzwy
mad r18, r2.wwww, r18, r20
add r18, -r16, r18
mad r16, cb5[13].wwww, r18, r16
endif 
mad_sat r2.w, r2.y, l(5), l(3)
mad r2.w, -r15.x, r2.w, l(1)
mul r2.w, r2.w, l(6)
movc r2.w, r15.w, l(-6), -r2.w
mad_sat r16.w, r16.w, l(4), r2.w
add r2.w, |r14.y|, l(-0.4)
mul_sat r2.w, r2.w, l(2.5)
lt r7.w, l(0), r2.w
if_nz r7.w
add r14.yw, r17.xxxy, r17.xxxy
sample r18, r14.ywyy, t30.zxyw, s0
mad r14.yw, r18.yyyz, l(0, 2, 0, 2), l(0, -1, 0, -1)
mul r14.yw, r14.yyyw, l(0, 1.5, 0, 1.5)
dp2 r7.w, r14.ywyy, r14.ywyy
add r7.w, -r7.w, l(1)
max r7.w, r7.w, l(0)
sqrt r7.w, r7.w
mul r19.xyz, r14.wwww, -cb5[15].xyzx
mad r19.xyz, r14.yyyy, -cb5[14].xyzx, r19.xyzx
mad r19.xyz, r7.wwww, l(0, 1, 0, 0), r19.xyzx
mov r19.w, r18.w
else 
mov r19.xyz, r2.xyzx
mov r19.w, l(0)
mov r18.x, l(0)
endif 
lt r7.w, r2.w, l(1)
if_nz r7.w
mul r18.yzw, r17.xxzy, l(0, 2.4, 2.4, 2.4)
dp2 r7.w, r14.xzxx, r14.xzxx
rsq r7.w, r7.w
mul r14.xy, r7.wwww, r14.xzxx
lt r7.w, |r14.y|, l(0.7071)
movc r20.yz, r7.wwww, r18.wwzw, r18.yyzy
max r7.w, -r14.y, r14.x
lt r7.w, l(0.7071), r7.w
movc r20.x, r7.w, -r20.y, r20.y
mul r7.w, r14.y, r14.x
lt r7.w, r7.w, l(0)
movc r21, r7.wwww, l(0.7071, 0.7071, -0.7071, 0.7071), l(0.7071, -0.7071, -0.7071, -0.7071)
dp2 r17.y, r18.ywyy, r21.xyxx
mul r14.zw, r20.xxxz, l(0, 0, 1, -1)
mul r20.yz, r17.yyzy, l(0, 1, -2.4, 0)
lt r7.w, r14.y, l(0)
movc r20.x, r7.w, -r17.y, r20.y
dp2 r7.w, r14.xyxx, r21.zwzz
mad_sat r7.w, |r7.w|, l(4), l(-3)
sample r14, r14.zwzz, t30, s0
sample r17, r20.xzxx, t30, s0
add r17, -r14, r17
mad r14, r7.wwww, r17.zxyw, r14.zxyw
mul r17.xyz, r2.zxyz, l(1, 0, 0, 0)
mad r17.xyz, r2.yzxy, l(0, 0, 1, 0), -r17.xyzx
dp2 r7.w, r17.xzxx, r17.xzxx
rsq r7.w, r7.w
mul r17.xyz, r7.wwww, r17.xyzx
mul r18.yzw, r2.zzxy, r17.yyzx
mad r18.yzw, r2.yyzx, r17.zzxy, -r18.yyzw
dp3 r7.w, r18.yzwy, r18.yzwy
rsq r7.w, r7.w
mul r18.yzw, r7.wwww, r18.yyzw
mad r14.yz, r14.yyzy, l(0, 2, 2, 0), l(0, -1, -1, 0)
mul r14.yz, r14.yyzy, l(0, 1.5, 1.5, 0)
dp2 r7.w, r14.yzyy, r14.yzyy
add r7.w, -r7.w, l(1)
max r7.w, r7.w, l(0)
sqrt r7.w, r7.w
mul r18.yzw, r18.yyzw, r14.zzzz
mad r17.xyz, r14.yyyy, -r17.xyzx, r18.yzwy
mad r17.xyz, r7.wwww, r2.xyzx, r17.xyzx
mov r17.w, r14.w
else 
mov r17.xyz, r2.xyzx
mov r17.w, l(0)
mov r14.x, l(0)
endif 
add r7.w, -r14.x, r18.x
mad r7.w, r2.w, r7.w, r14.x
add r14, -r17, r19
mad r14, r2.wwww, r14, r17
mad r2.w, r15.y, r15.z, -r7.w
mul_sat r2.w, r2.w, l(20)
mul r2.w, r2.w, r14.w
add r7.w, -r8.w, l(1)
mul r14.w, r2.w, r7.w
add r15, -r14, r16
mad r13, r16.wwww, r15.wxyz, r14.wxyz
mad r14.xyz, -v1.xyzx, r0.zzzz, r13.yzwy
mad r14.xyz, r13.xxxx, r14.xyzx, r2.xyzx
dp3 r0.z, r14.xyzx, r14.xyzx
rsq r0.z, r0.z
mul r12.xyz, r0.zzzz, r14.xyzx
dp3 r0.z, r12.xyzx, r2.xyzx
dp3 r2.w, r12.xyzx, r1.xyzx
add r2.w, r2.w, l(1)
mad_sat r0.z, r2.w, l(0.6), r0.z
mul r13.y, r0.z, r0.z
endif 
mov_sat r0.z, r2.y
mad r0.z, r0.z, l(0.5), l(0.5)
div r2.w, r5.w, r0.z
min r2.w, r2.w, l(1)
mul_sat r13.zw, r12.wwww, l(0, 0, 10, 100)
add r5.w, -r13.z, l(1)
mad r0.z, r0.z, r5.w, r13.z
mul r0.z, r0.z, r2.w
mul r2.w, r13.w, l(5)
mad r5.w, r13.w, l(4), l(1)
div r2.w, r2.w, r5.w
mul r0.z, r0.z, r2.w
mad r0.z, r0.z, l(-0.35), l(1)
movc r0.z, r11.y, r0.z, l(1)
dp3 r2.w, r12.xyzx, -r1.xyzx
add_sat r2.w, -r2.w, l(1)
mul r2.w, r2.w, r2.w
mul r2.w, r2.w, r13.x
dp3 r5.w, r9.xyzx, l(0.333, 0.333, 0.333, 0)
add r14.xyz, -r5.wwww, r9.xyzx
mad_sat r14.xyz, r14.xyzx, l(2, 2, 2, 0), r5.wwww
add r14.xyz, r14.xyzx, l(-1, -1, -1, 0)
mad r14.xyz, r14.xyzx, l(0.9, 0.9, 0.9, 0), l(1, 1, 1, 0)
mul r9.xyz, r0.zzzz, r9.xyzx
ne r0.z, l(0, 0, 0, 0), cb4[5].x
sample r15.xyz, v3.xyxx, t1, s5
mad r15.xyz, r15.xzyx, l(2, 2, 2, 0), l(-1, -1, -1, 0)
mov r15.w, -r15.z
dp3 r16.y, r15.xywx, cb1[0].xyzx
dp3 r16.z, r15.xywx, cb1[1].xyzx
dp3 r16.w, r15.xywx, cb1[2].xyzx
dp3 r5.w, r16.yzwy, r16.yzwy
rsq r5.w, r5.w
mul r16.yzw, r5.wwww, r16.yyzw
mul r17.xyz, r2.xyzx, r15.yyyy
mad r3.xyz, r3.xyzx, r15.xxxx, r17.xyzx
mad r3.xyz, r4.xyzx, r15.zzzz, r3.xyzx
dp3 r4.x, r3.xyzx, r3.xyzx
sqrt r15.x, r4.x
rsq r4.x, r4.x
mul r15.yzw, r3.xxyz, r4.xxxx
mov r16.x, l(1)
movc r15, r0.zzzz, r16, r15
ne r0.z, l(0, 0, 0, 0), cb4[4].y
if_nz r0.z
mul r3.xy, v3.xyxx, cb4[4].zzzz
sample_b r16, r3.xyxx, t3, s0, l(0)
add r0.z, -r9.w, l(1)
mad r17, r16, r9, -r9
mad r9, r0.zzzz, r17, r9
add r0.z, -r9.w, l(1)
mad r3.x, r10.x, r16.w, -r10.x
mad r10.x, r0.z, r3.x, r10.x
endif 
add r0.z, cb4[5].w, cb4[6].x
movc r3.xy, r11.zxzz, l(1, 1, 0, 0), l(0, 0, 0, 0)
add r0.z, r0.z, r3.x
lt r0.z, l(0), r0.z
if_nz r0.z
mov_sat r0.z, r15.z
mad r3.x, r9.y, l(2), -r9.x
add r3.x, -r9.z, r3.x
mul r3.x, r3.x, l(20)
mad_sat r0.z, cb4[6].x, r0.z, r3.x
lt r3.x, l(0), cb4[5].w
mul r4.xyz, r9.xyyx, l(0.2, 1.6, 1.05, 0)
add_sat r4.xy, r4.yxyy, r4.xzxx
mad_sat r4.z, -r9.y, l(0.4), r9.z
mul r3.z, r0.z, cb4[5].w
add r4.xyz, -r9.xyzx, r4.xyzx
mad r4.xyz, r3.zzzz, r4.xyzx, r9.xyzx
movc r4.xyz, r3.xxxx, r4.xyzx, r9.xyzx
dp3 r3.x, r4.xyzx, l(0.2125, 0.7154, 0.0721, 0)
add r3.z, cb4[6].x, cb4[6].x
mad_sat r5.w, cb4[6].x, l(2), l(-1)
mad r16.xyz, r5.wwww, l(0.4, 0.4, 0.4, 0), l(1.6, 1.76, 1.92, 0)
mul r16.xyz, r3.xxxx, r16.xyzx
mul_sat r16.xyz, r16.xyzx, l(0.85, 0.85, 0.85, 0)
mov_sat r3.z, r3.z
mul r0.z, r0.z, r3.z
add r16.xyz, -r4.xyzx, r16.xyzx
mad r4.xyz, r0.zzzz, r16.xyzx, r4.xyzx
mad r0.z, -r7.z, l(0.1), l(1)
max r0.z, r0.z, l(0)
mad r16.xyz, r0.zzzz, l(-0.2, -0.3, -0.4, 0), l(1, 1, 1, 0)
mul r16.xyz, r4.xyzx, r16.xyzx
movc r9.xyz, r11.zzzz, r16.xyzx, r4.xyzx
endif 
mul r4.xyz, r15.xxxx, r9.xyzx
movc r4.xyz, r11.wwww, r4.xyzx, r9.xyzx
mul r3.xz, r7.xxyx, r5.xxxx
add r0.z, cb4[3].z, l(0.001)
max r0.z, r0.z, r4.z
max r0.z, r0.z, r4.y
max r0.z, r0.z, r4.x
div r9.xyz, r4.xyzx, r0.zzzz
eq r5.xw, cb4[3].yyyy, l(2, 0, 0, 3)
add r0.z, -r9.w, l(1)
movc r5.w, r5.w, r0.z, cb4[3].y
movc r5.x, r5.x, r10.w, r5.w
add r9.xyz, r9.xyzx, l(-1, -1, -1, 0)
mad r11.yzw, r5.xxxx, r9.xxyz, l(0, 1, 1, 1)
max r11.yzw, r11.yyzw, l(0, 0, 0, 0)
mul r5.xw, r10.xxxy, cb4[0].zzzw
mad r7.z, r10.y, cb4[0].w, l(1)
mul r7.w, r10.y, r10.z
mul r7.w, r7.w, cb4[5].y
mad r8.w, r10.y, cb4[5].z, l(1)
and r16, cb4[2].xxxx, l(8192, 4, 3, 8388608)
if_nz r16.x
movc r10.xyw, r1.wwww, cb0[19].xyxz, cb0[12].xyxz
add r17.xyz, r10.xywx, v2.xyzx
mad r10.xy, v4.xyxx, l(0.5, -0.5, 0, 0), l(0.5, 0.5, 0, 0)
sample_l r10.xyw, r10.xyxx, t22.xywz, s7, l(0)
mul r10.xyw, r6.xxxx, r10.xyxw
mov r17.w, l(1)
dp4 r18.x, r17, cb13[1]
dp4 r18.y, r17, cb13[2]
dp4 r1.w, r17, cb13[3]
sample_l r9.w, r18.xyxx, t22, s6, l(2)
add_sat r1.w, r1.w, -r9.w
mad r1.w, r1.w, l(8), cb13[0].x
mov_sat r9.w, -r15.z
mad r1.w, r9.w, r1.w, r1.w
sample_l r17.xyz, r18.xyxx, t22, s7, r1.w
mul r17.xyz, r3.xxxx, r17.xyzx
else 
mov r10.xyw, r6.xxxx
mov r17.xyz, r3.xxxx
endif 
dp3 r1.w, r15.yzwy, -cb2[0].xyzx
mov_sat r3.x, r1.w
log r3.x, r3.x
mul r3.x, r3.x, cb2[17].w
exp r3.x, r3.x
mul_sat r1.w, r1.w, l(10)
mul r1.w, r1.w, r3.x
mul r18.xyz, cb4[0].yyyy, cb2[2].xyzx
mul r18.xyz, r1.wwww, r18.xyzx
mad r19.xyz, -v2.xyzx, r0.yyyy, -cb2[0].xyzx
dp3 r3.x, r19.xyzx, r19.xyzx
rsq r3.x, r3.x
mul r19.xyz, r3.xxxx, r19.xyzx
dp3_sat r3.x, r19.xyzx, r15.yzwy
max r13.zw, r7.zzzz, l(0, 0, 1, 0.1)
log r3.x, r3.x
mul r7.z, r3.x, r13.z
exp r7.z, r7.z
max r20.xy, r8.wwww, l(1, 0.1, 0, 0)
mul r3.x, r3.x, r20.x
exp r3.x, r3.x
mad r9.xyz, cb4[3].wwww, r9.xyzx, l(1, 1, 1, 0)
max r9.xyz, r9.xyzx, l(0, 0, 0, 0)
mul r9.xyz, r5.xxxx, r9.xyzx
mul r20.xzw, r11.yyzw, r7.wwww
mul r21.xyz, r3.xxxx, r20.xzwx
mad r9.xyz, r7.zzzz, r9.xyzx, r21.xyzx
mul r9.xyz, r9.xyzx, cb2[15].wwww
mul r21.xyz, r10.xywx, cb2[15].xyzx
mul r9.xyz, r9.xyzx, r21.xyzx
mul r17.xyz, r17.xyzx, cb1[4].yyyy
mad_sat r3.x, r15.z, l(0.25), l(0.75)
dp3_sat r7.z, r15.yzwy, cb2[13].xyzx
mul r7.w, r0.x, cb2[13].w
mad r8.w, r0.x, cb2[13].w, l(1)
div r7.w, r7.w, r8.w
add r7.w, -r7.w, l(1)
mul r7.z, r7.w, r7.z
min r21.xyz, r3.xxxx, r17.xyzx
mul r3.x, r0.x, cb2[30].w
mad r0.x, r0.x, cb2[30].w, l(1)
div r0.x, r3.x, r0.x
mad r22.xyz, cb2[30].xyzx, r0.xxxx, cb2[1].xyzx
mad r22.xyz, cb2[12].xyzx, r7.zzzz, r22.xyzx
add r0.x, -r0.x, l(1)
mul r23.xyz, r0.xxxx, cb2[31].xyzx
mov_sat r24.xyz, r17.xyzx
log r24.xyz, r24.xyzx
mul r24.xyz, r24.xyzx, cb2[31].wwww
exp r24.xyz, r24.xyzx
mul r23.xyz, r23.xyzx, r24.xyzx
mad r21.xyz, r22.xyzx, r21.xyzx, r23.xyzx
ge r0.x, cb2[10].z, l(-100)
max r22.xyz, r21.xyzx, l(0, 0, 0, 0)
movc r21.xyz, r0.xxxx, r22.xyzx, r21.xyzx
mad r21.xyz, r3.zzzz, cb2[14].xyzx, r21.xyzx
if_z r11.x
eq r0.x, cb2[10].z, l(-101)
movc r22.xyz, r0.xxxx, l(1, 1, 1, 0), r21.xyzx
mul r23.xyz, r15.yzwy, l(-1, 1, 1, 0)
sample_l r23.xyz, r23.xyzx, t13, s5, l(15)
mul r24.xyz, r22.xyzx, cb2[19].yyyy
dp3 r0.x, r23.xyzx, l(0.333, 0.333, 0.333, 0)
add r23.xyz, -r0.xxxx, r23.xyzx
mad r23.xyz, cb2[19].wwww, r23.xyzx, r0.xxxx
mul r23.xyz, r23.xyzx, cb2[19].zzzz
max r23.xyz, r23.xyzx, r24.xyzx
mad r17.xyz, r23.xyzx, r17.xyzx, -r22.xyzx
mad r21.xyz, cb2[19].xxxx, r17.xyzx, r22.xyzx
endif 
mul r17.xyz, r21.xyzx, cb4[0].xxxx
mad r10.xyw, r18.xyxz, r10.xyxw, r17.xyxz
mul r9.xyz, r1.wwww, r9.xyzx
mad r9.xyz, r10.xywx, r4.xyzx, r9.xyzx
mul r10.xyw, r4.xyxz, cb4[1].xyxz
dp4 r0.x, cb2[18], icb[r16.z]
movc r0.x, r16.y, l(1), r0.x
mad r9.xyz, r10.xywx, r0.xxxx, r9.xyzx
lt r0.x, cb4[6].y, l(0)
movc r0.x, r0.x, r0.z, l(1)
mul r0.x, r0.x, |cb4[6].y|
mul r10.xyw, r4.xyxz, r0.xxxx
dp3 r0.x, r10.xywx, l(1, 1, 1, 0)
lt r0.x, l(897988541), r0.x
if_nz r0.x
mul r16.xyz, r4.xyzx, cb2[2].xyzx
mul r16.xyz, r6.xxxx, r16.xyzx
dp3_sat r0.x, r1.xyzx, cb2[0].xyzx
log r0.x, r0.x
mul r0.x, r0.x, l(80)
exp r0.x, r0.x
mul r17.xyz, r1.xyzx, l(1, -1, -1, 0)
sample_l r17.xyz, r17.xyzx, t13, s5, l(3)
mul r17.xyz, r17.xyzx, l(0.005, 0.005, 0.005, 0)
mad r16.xyz, r0.xxxx, r16.xyzx, r17.xyzx
mul r16.xyz, r10.xywx, r16.xyzx
else 
mov r16.xyz, l(0, 0, 0, 0)
endif 
add r9.xyz, r9.xyzx, r16.xyzx
mad_sat r0.x, r0.w, l(2), r3.y
min r0.z, r7.y, r0.x
mul r1.w, r0.z, r4.w
mul r7.yzw, r11.yyzw, r5.xxxx
mul r3.x, r13.x, r13.x
dp2 r3.x, r3.xxxx, r13.yyyy
add r16.xyz, r8.xyzx, -cb7[1].xyzx
dp3 r3.z, r16.xyzx, r16.xyzx
mad_sat r3.z, r3.z, cb7[2].w, -cb7[2].z
dp3 r4.w, r4.xyzx, l(1, 1, 1, 0)
dp3 r5.x, r4.xyzx, l(0.2125, 0.7154, 0.0721, 0)
add r16.xyz, r8.xyzx, -cb7[0].xyzx
dp3 r8.w, r16.xyzx, r16.xyzx
mad_sat r8.w, r8.w, cb7[2].y, -cb7[2].x
add_sat r8.w, r8.w, cb7[0].w
dp3 r9.w, r1.xyzx, r15.yzwy
add r9.w, r9.w, r9.w
mad r16.xyz, r15.yzwy, -r9.wwww, r1.xyzx
mov r17.w, l(1)
mov r18.xyz, l(0, 0, 0, 0)
mov r21.xyz, l(0, 0, 0, 0)
mov r22.xyz, l(0, 0, 0, 0)
mov r23.xyz, l(0, 0, 0, 0)
mov r24.xyz, l(0, 0, 0, 0)
mov r25, l(0.001, 0.001, 0.001, 0.001)
mov r9.w, l(0)
loop 
add r26.xy, -r8.xzxx, cb7[r9.w + 3].xyxx
f16tof32 r27.x, cb7[r9.w + 3].z
ushr r11.x, cb7[r9.w + 3].z, l(16)
f16tof32 r27.y, r11.x
lt r26.xy, |r26.xyxx|, r27.xyxx
and r11.x, r26.y, r26.x
if_nz r11.x
ubfe r11.x, l(3), l(27), cb7[r9.w + 3].w
switch r11.x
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
mov r26.xyz, r18.xyzx
mov r27.xyz, r21.xyzx
mov r28.xyz, r22.xyzx
mov r29.xyz, r23.xyzx
mov r30.xyz, r24.xyzx
mov r31.xy, r25.xyxx
mov r32.xy, r25.zwzz
endif 
if_z r9.w
mov r18.xyz, r26.xyzx
mov r21.xyz, r27.xyzx
mov r22.xyz, r28.xyzx
mov r23.xyz, r29.xyzx
mov r24.xyz, r30.xyzx
mov r25.xy, r31.xyxx
mov r25.zw, r32.xxxy
break 
endif 
mov r18.xyz, r26.xyzx
mov r21.xyz, r27.xyzx
mov r22.xyz, r28.xyzx
mov r23.xyz, r29.xyzx
mov r24.xyz, r30.xyzx
mov r25.xy, r31.xyxx
mov r25.zw, r32.xxxy
endloop 
dp3 r0.y, r16.xyzx, r16.xyzx
rsq r0.y, r0.y
mul r17.xyz, r0.yyyy, r16.xyzx
dp3 r0.y, r17.xyzx, cb2[25].xyzx
add r3.z, -cb2[25].w, l(1)
mul r0.y, r0.y, r0.y
add r4.w, -r3.z, l(1)
mad r0.y, r0.y, r4.w, r3.z
mul r21.xyz, r0.yyyy, r21.xyzx
dp3 r3.z, r21.xyzx, r7.yzwy
dp3 r4.w, r21.xyzx, l(1, 1, 1, 0)
dp3 r5.x, r7.yzwy, l(1, 1, 1, 0)
mad r4.w, r4.w, r5.x, l(0.0001)
div r3.z, r3.z, r4.w
dp3 r4.w, r7.yzwy, l(0.2125, 0.7154, 0.0721, 0)
div_sat r5.x, r25.x, r25.y
mad r26.xyz, r3.zzzz, r4.wwww, -r7.yzwy
mad r7.yzw, r5.xxxx, r26.xxyz, r7.yyzw
mad r7.yzw, r21.xxyz, r7.yyzw, r18.xxyz
mul r18.xyz, r0.yyyy, r22.xyzx
dp3 r3.z, r18.xyzx, r20.xzwx
dp3 r4.w, r18.xyzx, l(1, 1, 1, 0)
dp3 r5.x, r20.xzwx, l(1, 1, 1, 0)
mad r4.w, r4.w, r5.x, l(0.0001)
div r3.z, r3.z, r4.w
dp3 r4.w, r20.xzwx, l(0.2125, 0.7154, 0.0721, 0)
div_sat r5.x, r25.z, r25.w
mad r21.xyz, r3.zzzz, r4.wwww, -r20.xzwx
mad r20.xyz, r5.xxxx, r21.xyzx, r20.xzwx
mad r7.yzw, r18.xxyz, r20.xxyz, r7.yyzw
mad r7.yzw, r23.xxyz, r10.xxyw, r7.yyzw
mul r10.xyw, r3.xxxx, r24.xyxz
mad r7.yzw, r10.xxyw, l(0, 0.2, 0.2, 0.2), r7.yyzw
mad r7.yzw, r1.wwww, r7.yyzw, r9.xxyz
mul r6.yzw, r0.zzzz, r6.yyzw
add_sat r0.z, r0.w, r3.y
mul r3.xyz, r0.zzzz, r6.yzwy
mul r3.xyz, r3.xyzx, cb4[0].yyyy
mad r3.xyz, r3.xyzx, r4.xyzx, r7.yzwy
movc r3.xyz, r5.zzzz, r15.yzwy, r3.xyzx
movc r3.xyz, r5.yyyy, v7.xxxx, r3.xyzx
mul r0.w, r0.x, cb4[3].x
ne r1.w, l(0, 0, 0, 0), cb3[8].w
mad r4.xyz, r16.xyzx, cb3[8].wwww, r8.xyzx
add r4.xyz, r4.xyzx, -cb3[5].yzwy
dp3 r4.x, r4.xyzx, r4.xyzx
mad_sat r4.x, r4.x, cb3[5].x, cb3[6].x
and r4.x, r1.w, r4.x
dp3 r4.y, r15.yzwy, -r1.xyzx
add_sat r4.y, -r4.y, l(1)
eq r5.xyz, cb4[4].xxxx, l(0, 2, 1, 0)
max r4.z, cb4[2].w, l(1)
movc r4.z, r5.x, r4.z, cb4[2].w
log r4.y, r4.y
mul r4.y, r4.y, r4.z
exp r4.y, r4.y
mad r4.y, cb4[2].z, r0.x, r4.y
mad r4.z, -cb4[3].x, r0.x, r4.y
mad_sat r4.z, cb4[3].x, r0.x, -|r4.z|
min r4.y, r0.w, r4.y
mul r4.z, r4.z, r4.z
mul r0.w, r0.w, l(3)
max r0.w, r0.w, l(1e-05)
div r0.w, r4.z, r0.w
mad r0.x, -cb4[3].x, r0.x, l(1)
mad_sat r0.x, -r0.w, r0.x, r4.y
movc r0.w, r5.y, l(8), l(255)
div r0.w, r5.w, r0.w
add_sat r0.w, -r0.w, l(1)
mul r0.w, r0.w, r0.w
mul r4.y, r0.w, l(6)
dp3 r4.z, r17.xyzx, r1.xyzx
mad_sat r4.z, r4.z, l(2), l(1)
mul r4.z, r4.z, cb3[7].w
mad r5.xyw, v2.xyxz, r4.zzzz, r17.xyxz
dp3 r4.z, r5.xywx, r5.xywx
rsq r4.z, r4.z
mul r8.xyz, r4.zzzz, r5.xywx
mad r4.z, -r5.y, r4.z, l(1)
mul r4.z, r4.z, r4.z
add r5.xyw, cb2[3].xyxz, -cb2[4].xyxz
mad r5.xyw, r4.zzzz, r5.xyxw, cb2[4].xyxz
mad_sat r4.z, -r8.y, l(-2), l(0.75)
mul r5.xyw, r4.zzzz, r5.xyxw
mul r5.xyw, r7.xxxx, r5.xyxw
lod r4.z, r8.xyzx, t13.x, s5
mad_sat r0.w, -r0.w, l(6), l(2)
mul r0.w, r0.w, r4.z
mad r0.w, r0.w, l(0.4), r4.y
mov r8.w, -r8.x
sample_l r4.yzw, r8.wyzw, t13.wxyz, s5, r0.w
movc r4.yzw, r16.wwww, r5.xxyw, r4.yyzw
mul r4.yzw, r10.zzzz, r4.yyzw
mul r4.yzw, r0.yyyy, r4.yyzw
mul r5.xyw, r4.xxxx, r4.yzyw
movc r4.xyz, r1.wwww, r5.xywx, r4.yzwy
mul r4.xyz, r11.yzwy, r4.xyzx
log r0.x, r0.x
mul r0.x, r0.x, cb2[29].z
exp r0.x, r0.x
min r0.y, r0.x, l(1)
add r0.y, -r0.y, l(1)
mul r5.xyw, r0.yyyy, r3.xyxz
movc r3.xyz, r5.zzzz, r3.xyzx, r5.xywx
mad r0.xyw, r4.xyxz, r0.xxxx, r3.xyxz
dp3 r1.w, r1.xyzx, r12.xyzx
add r1.w, r1.w, r1.w
mad r4.xyz, r12.xyzx, -r1.wwww, r1.xyzx
mov r4.w, -r4.x
sample_l r3.xyz, r4.wyzw, t13, s5, l(2)
mul_sat r1.w, r3.w, l(-3)
mul r1.w, r1.w, r6.x
dp3_sat r3.w, r19.xyzx, r12.xyzx
log r3.w, r3.w
mul r3.w, r3.w, l(200)
exp r3.w, r3.w
dp3 r4.x, r12.xyzx, -cb2[0].xyzx
mov_sat r4.y, r4.x
log r4.y, r4.y
mul r4.y, r4.y, cb2[17].w
exp r4.y, r4.y
mul_sat r4.x, r4.x, l(10)
mul r4.x, r4.x, r4.y
mul r3.w, r3.w, r4.x
dp2 r3.w, r3.wwww, r1.wwww
mul r4.xyz, r3.wwww, cb2[15].xyzx
mul r1.w, r1.w, r2.w
mul r5.xyz, r1.wwww, cb2[15].xyzx
dp3 r1.w, r2.xyzx, r1.xyzx
mov_sat r1.w, -r1.w
mul r2.xyz, r1.wwww, r5.xyzx
mul r2.xyz, r14.xyzx, r2.xyzx
mad r0.xyw, r2.xyxz, l(0.15, 0.15, 0, 0.15), r0.xyxw
mul r2.xyz, r2.wwww, r3.xyzx
mad r0.xyw, r2.xyxz, l(0.2, 0.2, 0, 0.2), r0.xyxw
mad r2.xyz, r6.yzwy, r0.zzzz, cb2[1].xyzx
mul r2.xyz, r14.xyzx, r2.xyzx
mul r3.xyz, r2.xyzx, l(0.03, 0.03, 0.03, 0)
mul r0.z, r13.x, l(0.8)
add r1.w, r13.y, l(-1)
mad r0.z, r0.z, r1.w, l(1)
mad r0.xyw, -r2.xyxz, l(0.03, 0.03, 0, 0.03), r0.xyxw
mad r0.xyz, r0.zzzz, r0.xywx, r3.xyzx
mad r0.xyz, r4.xyzx, r13.xxxx, r0.xyzx
max r0.xyz, r0.xyzx, l(0, 0, 0, 0)
mov_sat r2.z, v3.z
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
mov o0.w, l(1)
ret 
label label[0]
ubfe r11.x, l(10), l(10), cb7[r9.w + 3].w
add r33.xyz, -r8.xyzx, cb7[r11.x + 323].xyzx
dp3 r12.w, r33.xyzx, r33.xyzx
sqrt r12.w, r12.w
div r34.xyz, r33.xyzx, r12.wwww
dp3 r13.z, cb7[r11.x + 324].xyzx, -r34.xyzx
add_sat r13.z, -r13.z, cb7[r11.x + 324].w
ushr r14.w, cb7[r11.x + 325].w, l(16)
f16tof32 r14.w, r14.w
eq r15.x, r13.z, l(0)
dp3 r18.w, r33.xyzx, cb7[r11.x + 324].xyzx
lt r14.w, r14.w, r18.w
or r14.w, r14.w, r15.x
if_z r14.w
ushr r33.xyz, cb7[r11.x + 325].zxyz, l(16, 16, 16, 0)
f16tof32 r14.w, cb7[r11.x + 323].w
ushr r15.x, cb7[r11.x + 323].w, l(16)
f16tof32 r15.x, r15.x
f16tof32 r35, cb7[r11.x + 325].xzyw
f16tof32 r17.xyz, r33.xyzx
add r11.x, r3.z, r35.w
add_sat r11.x, r11.x, cb7[0].w
mad_sat r12.w, -r12.w, r15.x, r14.w
mul r12.w, r12.w, r12.w
dp3 r14.w, r15.yzwy, r34.xyzx
add r14.w, r14.w, l(-1)
mad_sat r14.w, r35.y, r14.w, l(1)
mul r12.w, r13.z, r12.w
mul r11.x, r11.x, r12.w
mov r35.y, r17.y
mul r33.xyz, r11.xxxx, r35.xyzx
dp3 r11.x, r35.xyzx, r4.xyzx
dp3 r12.w, r35.xyzx, l(1, 1, 1, 0)
mad r12.w, r12.w, r4.w, l(0.0001)
div r11.x, r11.x, r12.w
mad r35.xyz, r11.xxxx, r5.xxxx, -r4.xyzx
mad r35.xyz, r17.xxxx, r35.xyzx, r4.xyzx
mul r35.xyz, r33.xyzx, r35.xyzx
mul r36.xyz, r14.wwww, r35.xyzx
mad r26.xyz, cb4[0].yyyy, r36.xyzx, r18.xyzx
mad r36.xyz, v2.xyzx, r0.yyyy, -r34.xyzx
dp3 r11.x, r36.xyzx, r36.xyzx
rsq r11.x, r11.x
mul r36.xyz, r11.xxxx, r36.xyzx
dp3_sat r11.x, -r36.xyzx, r12.xyzx
log r11.x, r11.x
mul r11.x, r11.x, l(250)
exp r11.x, r11.x
mul r11.x, r14.w, r11.x
mad r30.xyz, r11.xxxx, r33.xyzx, r24.xyzx
mul r33.xyz, r14.wwww, r33.xyzx
mul r33.xyz, r17.zzzz, r33.xyzx
dp3_sat r11.x, -r36.xyzx, r15.yzwy
log r11.x, r11.x
mul r12.w, r11.x, r13.w
exp r12.w, r12.w
mul r36.xyz, r12.wwww, r33.xyzx
mad r27.xyz, r33.xyzx, r12.wwww, r21.xyzx
mul r11.x, r11.x, r20.y
exp r11.x, r11.x
mul r37.xyz, r11.xxxx, r33.xyzx
mad r28.xyz, r33.xyzx, r11.xxxx, r22.xyzx
dp3 r11.x, r36.xyzx, l(1, 1, 1, 0)
mad r31.xy, r17.xwxx, r11.xxxx, r25.xyxx
dp3 r11.x, r37.xyzx, l(1, 1, 1, 0)
mad r32.xy, r17.xwxx, r11.xxxx, r25.zwzz
dp3 r11.x, r1.xyzx, r34.xyzx
mov_sat r11.x, -r11.x
log r11.x, r11.x
mul r11.x, r11.x, l(80)
exp r11.x, r11.x
mad r29.xyz, r11.xxxx, r35.xyzx, r23.xyzx
else 
mov r31.xy, r25.xyxx
mov r32.xy, r25.zwzz
mov r26.xyz, r18.xyzx
mov r27.xyz, r21.xyzx
mov r28.xyz, r22.xyzx
mov r29.xyz, r23.xyzx
mov r30.xyz, r24.xyzx
endif 
ret 
label label[1]
ubfe r11.x, l(10), l(10), cb7[r9.w + 3].w
f16tof32 r12.w, cb7[r11.x + 326].x
ushr r13.z, cb7[r11.x + 326].x, l(16)
f16tof32 r13.z, r13.z
add r17.xyz, -r8.xyzx, cb7[r11.x + 323].xyzx
dp3 r14.w, r17.xyzx, r17.xyzx
sqrt r14.w, r14.w
div r17.xyz, r17.xyzx, r14.wwww
dp3 r15.x, cb7[r11.x + 324].xyzx, -r17.xyzx
add_sat r18.w, -r15.x, cb7[r11.x + 324].w
mad_sat r12.w, -r15.x, r13.z, r12.w
eq r13.z, r18.w, l(0)
eq r15.x, r12.w, l(0)
and r13.z, r13.z, r15.x
if_z r13.z
ushr r33.xyz, cb7[r11.x + 326].yzwy, l(16, 16, 16, 0)
f16tof32 r13.z, cb7[r11.x + 323].w
ushr r15.x, cb7[r11.x + 323].w, l(16)
f16tof32 r15.x, r15.x
ushr r34, cb7[r11.x + 325], l(16, 16, 16, 16)
f16tof32 r35.xyz, cb7[r11.x + 326].yzwy
f16tof32 r33.xyz, r33.xyzx
f16tof32 r36, cb7[r11.x + 325].xzyw
f16tof32 r34, r34
mad_sat r11.x, -r14.w, r15.x, r13.z
mul r11.x, r11.x, r11.x
mul r15.x, r14.w, r33.z
mad_sat r13.z, r14.w, r33.x, -r35.x
mov_sat r15.x, r15.x
add r13.z, r13.z, -r15.x
max r13.z, r13.z, l(0)
mul r13.z, r13.z, r13.z
dp3 r14.w, r15.yzwy, r17.xyzx
mad_sat r14.w, r14.w, l(0.88), l(0.12)
mul r11.x, r11.x, r18.w
mov r35.w, r33.y
dp3 r15.x, r35.ywzy, -r17.xyzx
mov r33.xz, r36.yywy
mov r33.y, r34.z
add_sat r33.xyz, -r15.xxxx, r33.xyzx
mul r12.w, r12.w, r13.z
mul r12.w, r34.w, r12.w
mad r33.xyz, r11.xxxx, r33.xyzx, r12.wwww
mul r33.xyz, r8.wwww, r33.xyzx
mov r36.y, r34.x
mul r33.xyz, r33.xyzx, r36.xyzx
mul r34.xzw, r4.xxyz, r33.xxyz
mul r35.xyz, r14.wwww, r34.xzwx
mad r26.xyz, cb4[0].yyyy, r35.xyzx, r18.xyzx
mad r35.xyz, v2.xyzx, r0.yyyy, -r17.xyzx
dp3 r11.x, r35.xyzx, r35.xyzx
rsq r11.x, r11.x
mul r35.xyz, r11.xxxx, r35.xyzx
dp3_sat r11.x, -r35.xyzx, r12.xyzx
log r11.x, r11.x
mul r11.x, r11.x, l(250)
exp r11.x, r11.x
mul r11.x, r14.w, r11.x
mad r30.xyz, r11.xxxx, r33.xyzx, r24.xyzx
mul r33.xyz, r14.wwww, r33.xyzx
mul r33.xyz, r34.yyyy, r33.xyzx
dp3_sat r11.x, -r35.xyzx, r15.yzwy
log r11.x, r11.x
mul r12.w, r11.x, r13.w
exp r12.w, r12.w
mul r35.xyz, r12.wwww, r33.xyzx
mad r27.xyz, r33.xyzx, r12.wwww, r21.xyzx
mul r11.x, r11.x, r20.y
exp r11.x, r11.x
mul r36.xyz, r11.xxxx, r33.xyzx
mad r28.xyz, r33.xyzx, r11.xxxx, r22.xyzx
dp3 r11.x, r35.xyzx, l(1, 1, 1, 0)
add r31.xy, r11.xxxx, r25.xyxx
dp3 r11.x, r36.xyzx, l(1, 1, 1, 0)
add r32.xy, r11.xxxx, r25.zwzz
dp3 r11.x, r1.xyzx, r17.xyzx
mov_sat r11.x, -r11.x
log r11.x, r11.x
mul r11.x, r11.x, l(80)
exp r11.x, r11.x
mad r29.xyz, r11.xxxx, r34.xzwx, r23.xyzx
else 
mov r31.xy, r25.xyxx
mov r32.xy, r25.zwzz
mov r26.xyz, r18.xyzx
mov r27.xyz, r21.xyzx
mov r28.xyz, r22.xyzx
mov r29.xyz, r23.xyzx
mov r30.xyz, r24.xyzx
endif 
ret 
label label[2]
ubfe r11.x, l(10), l(10), cb7[r9.w + 3].w
ushr r17.xy, cb7[r11.x + 324].zwzz, l(16, 16, 0, 0)
f16tof32 r33.xy, cb7[r11.x + 324].zwzz
f16tof32 r33.zw, r17.xxxy
f16tof32 r12.w, cb7[r11.x + 323].w
ushr r13.z, cb7[r11.x + 323].w, l(16)
f16tof32 r13.z, r13.z
add r17.xyz, r8.xyzx, -cb7[r11.x + 323].xyzx
dp3 r14.w, r17.xzyx, r33.xyzx
mul_sat r14.w, r33.w, r14.w
mad r17.xyz, r14.wwww, r33.xzyx, cb7[r11.x + 323].xyzx
add r17.xyz, -r8.xyzx, r17.xyzx
dp3 r15.x, r17.xyzx, r17.xyzx
sqrt r15.x, r15.x
mad_sat r12.w, -r15.x, r13.z, r12.w
mul r12.w, r12.w, r12.w
ne r13.z, r12.w, l(0)
if_nz r13.z
ushr r31.zw, cb7[r11.x + 324].xxxy, l(0, 0, 16, 16)
f16tof32 r34.xy, cb7[r11.x + 324].xyxx
f16tof32 r34.zw, r31.zzzw
ushr r35, cb7[r11.x + 325].zwxy, l(16, 16, 16, 16)
f16tof32 r36, cb7[r11.x + 325].zxwy
f16tof32 r35, r35
div r17.xyz, r17.xyzx, r15.xxxx
mov r37.xz, r36.yywy
mov r37.y, r35.z
dp3 r13.z, r37.xyzx, -r17.xyzx
add_sat r13.z, -r13.z, r35.w
dp3 r15.x, r15.yzwy, r17.xyzx
add r15.x, r15.x, l(-1)
mad_sat r15.x, r35.y, r15.x, l(1)
mul r12.w, r12.w, r13.z
mov r36.y, r35.x
mad r34.xyz, r36.xyzx, r14.wwww, r34.xzyx
mul r34.xyz, r12.wwww, r34.xyzx
mul r35.xzw, r4.xxyz, r34.xxyz
mul r35.xzw, r15.xxxx, r35.xxzw
mad r26.xyz, cb4[0].yyyy, r35.xzwx, r18.xyzx
mad r17.xyz, v2.xyzx, r0.yyyy, -r17.xyzx
dp3 r12.w, r17.xyzx, r17.xyzx
rsq r12.w, r12.w
mul r17.xyz, r12.wwww, r17.xyzx
dp3_sat r12.w, -r17.xyzx, r12.xyzx
log r12.w, r12.w
mul r12.w, r12.w, l(250)
exp r12.w, r12.w
mul r12.w, r15.x, r12.w
mad r30.xyz, r12.wwww, r34.xyzx, r24.xyzx
ne r12.w, r34.w, l(0)
if_nz r12.w
add r17.xyz, -r8.xyzx, cb7[r11.x + 323].xyzx
dp3 r11.x, r16.xyzx, r17.xyzx
dp3 r12.w, r16.xzyx, r33.xyzx
dp3 r13.z, r17.xzyx, r33.xyzx
mad r11.x, r11.x, r12.w, -r13.z
dp3 r13.z, r33.xyzx, r33.xyzx
mad r12.w, -r12.w, r12.w, r13.z
div_sat r11.x, r11.x, r12.w
mad r17.xyz, r11.xxxx, r33.xzyx, r17.xyzx
dp3 r11.x, r17.xyzx, r16.xyzx
mad r33.xyz, r11.xxxx, r16.xyzx, -r17.xyzx
add r11.x, -r35.y, l(1.2)
mul r11.x, r11.x, l(0.25)
dp3 r12.w, r33.xyzx, r33.xyzx
sqrt r12.w, r12.w
div_sat r11.x, r11.x, r12.w
mad r17.xyz, r33.xyzx, r11.xxxx, r17.xyzx
dp3 r11.x, r17.xyzx, r17.xyzx
rsq r11.x, r11.x
mad r17.xyz, -r17.xyzx, r11.xxxx, r1.xyzx
dp3 r11.x, r17.xyzx, r17.xyzx
rsq r11.x, r11.x
mul r17.xyz, r11.xxxx, r17.xyzx
dp3_sat r11.x, -r17.xyzx, r15.yzwy
mul r17.xyz, r15.xxxx, r34.xyzx
log r11.x, r11.x
mul r11.x, r11.x, r13.w
exp r11.x, r11.x
mul r17.xyz, r11.xxxx, r17.xyzx
mul r33.xyz, r34.wwww, r17.xyzx
mad r27.xyz, r17.xyzx, r34.wwww, r21.xyzx
dp3 r11.x, r33.xyzx, l(1, 1, 1, 0)
add r31.xy, r11.xxxx, r25.xyxx
else 
mov r27.xyz, r21.xyzx
mov r31.xy, r25.xyxx
endif 
else 
mov r26.xyz, r18.xyzx
mov r27.xyz, r21.xyzx
mov r30.xyz, r24.xyzx
mov r31.xy, r25.xyxx
endif 
mov r28.xyz, r22.xyzx
mov r29.xyz, r23.xyzx
mov r32.xy, r25.zwzz
ret 
label label[3]
mov r26.xyz, r18.xyzx
mov r27.xyz, r21.xyzx
mov r28.xyz, r22.xyzx
mov r29.xyz, r23.xyzx
mov r30.xyz, r24.xyzx
mov r31.xy, r25.xyxx
mov r32.xy, r25.zwzz
ret 
// instr=1382 tex/ld=45
