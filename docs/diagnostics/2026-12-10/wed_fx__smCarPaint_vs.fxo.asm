// chunks: ['RDEF', 'ISGN', 'OSGN', 'SHEX', 'STAT']
// res samLinearClamp type=3 dim=0 bind=1 count=1
// res txCarWetness type=2 dim=4 bind=23 count=1
// res cbCamera type=0 dim=0 bind=0 count=1
// res cbPerObject type=0 dim=0 bind=1 count=1
// res cbLighting type=0 dim=0 bind=2 count=1
// res cbShadowMaps type=0 dim=0 bind=3 count=1
// res _cbRainParams type=0 dim=0 bind=5 count=1
// res _cbCarFlex type=0 dim=0 bind=9 count=1
// cbuffer cbCamera size=320
//    +0 ksView_base (64)
//    +64 ksProjection_base (64)
//    +128 ksMVPInverse (64) unused
//    +192 ksCameraPosition (12)
//    +204 extCameraTangent (4) unused
//    +208 ksNearPlane (4) unused
//    +212 ksFarPlane (4) unused
//    +216 ksFOV (4) unused
//    +220 ksDofFactor (4) unused
//    +224 extScreenSize (16) unused
//    +240 ksViewProjPrev (64) unused
//    +304 extAltCameraPosition (12) unused
//    +316 extAltCameraThreshold (4) unused
// cbuffer cbPerObject size=80
//    +0 ksWorld (64)
//    +64 vaoSecondaryMix (4)
//    +68 perObjAmbientMultiplier (4) unused
//    +72 extMotionStencil (4) unused
//    +76 _cbPerObject_pad0 (4) unused
// cbuffer cbLighting size=528
//    +0 ksLightDirection (16) unused
//    +16 ksAmbientColor_sky0 (16) unused
//    +32 ksLightColor (16) unused
//    +48 ksHorizonColor (16) unused
//    +64 ksZenithColor (16) unused
//    +80 ksExposure (4) unused
//    +84 ksScreenWidth (4) unused
//    +88 ksScreenHeight (4) unused
//    +92 ksFogLinear (4)
//    +96 ksFogBlend (4)
//    +100 ksFogColor (12) unused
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
//    +152 extSceneRain (4) unused
//    +156 extSceneWetness (4) unused
//    +160 extSceneWater (4) unused
//    +164 extFrameTime (4) unused
//    +168 extVaoMode (4) unused
//    +172 extMSAA (4) unused
//    +176 extFogConstantPiece (4)
//    +180 extFogBacklitMult (4) unused
//    +184 extFogBacklitExp (4) unused
//    +188 extFogExp (4)
//    +192 extAdditionalAmbientColor (12) unused
//    +204 extPhotoElBoost_mirageMult (4) unused
//    +208 extAdditionalAmbientDir (12) unused
//    +220 extAdditionalAmbient_mix (4) unused
//    +224 extBaseAmbient (12) unused
//    +236 extLODDistanceMult (4) unused
//    +240 extSpecularColor (12) unused
//    +252 extSunSpecularMult (4) unused
//    +256 extWindVel (8) unused
//    +264 extWindSpeed (4) unused
//    +268 extWindWave (4) unused
//    +272 extWindSpeedPrev (4) unused
//    +276 extWindWavePrev (4) unused
//    +280 extGlowBrightness_extForceEmissive (4) unused
//    +284 extLambertGamma_inner (4) unused
//    +288 extEmissiveMults (16) unused
//    +304 extIBLAmbient (4) unused
//    +308 extIBLAmbientBaseThreshold (4) unused
//    +312 extIBLAmbientBrightness (4) unused
//    +316 extIBLAmbientSaturation (4) unused
//    +320 extVAOMult (4)
//    +324 extVAOAdd (4)
//    +328 extVAOExp (4)
//    +332 extCloudShadowOpacity (4) unused
//    +336 extCloudShadowMatrix (64) unused
//    +400 p_extCPLDir (12) unused
//    +412 p_extCPLFactor (4) unused
//    +416 extDirLook (12) unused
//    +428 extFogAtmosphere (4) unused
//    +432 extDirUp (12) unused
//    +444 extPad_screenMode_frameNum_A2COffset (4)
//    +448 extSceneOffset (12) unused
//    +460 extTiltBias_extGrassFx12RangeInv (4) unused
//    +464 extWindWater (8) unused
//    +472 extFresnelGamma (4) unused
//    +476 _extPad (4) unused
//    +480 ksAmbientColor_sky1 (12) unused
//    +492 ksAmbientColor_sky1_mix (4) unused
//    +496 extExtraAoAmbientColor (12) unused
//    +508 extExtraAoAmbientColor_exp (4) unused
//    +512 extWindVelPrev (8) unused
//    +520 _extPad_actuallyEmpty (8) unused
// cbuffer cbShadowMaps size=240
//    +0 ksShadowMatrix0 (64)
//    +64 bias (12) unused
//    +76 pixelSize (4) unused
//    +80 shadowR1 (4) unused
//    +84 shadowPos (12) unused
//    +96 shadowR2 (4) unused
//    +100 shadowsTransitionWeight (12) unused
//    +112 shadowsMatrixModifier1A (12) unused
//    +124 reflectionsTweak (4) unused
//    +128 shadowsMatrixModifier1M (12) unused
//    +140 shadowReflectionOcclusion (4) unused
//    +144 shadowsMatrixModifier2A (12) unused
//    +156 extShadowsOpacityMult (4) unused
//    +160 shadowsMatrixModifier2M (12) unused
//    +172 realTextureSize (4) unused
//    +176 shadowsMatrixModifier3A (12) unused
//    +188 realTextureSizeSqr2 (4) unused
//    +192 shadowsMatrixModifier3M (12) unused
//    +204 sceneShadowOpacity (4) unused
//    +208 shadowsBias (16) unused
//    +224 shadowsDistanceSqrInv (16) unused
// cbuffer _cbCarFlex size=320
//    +0 flexPivot (12)
//    +12 flexLimit (4)
//    +16 flexAxis (12)
//    +28 _flexPad1 (4) unused
//    +32 flexData (128)
//    +160 flexPivot_prev (12) unused
//    +172 _flexPad0_prev (4) unused
//    +176 flexAxis_prev (12) unused
//    +188 _flexPad1_prev (4) unused
//    +192 flexData_prev (128) unused
// cbuffer _cbRainParams size=1168
//    +0 extTransform (64)
//    +64 extMaskTransformG (64) unused
//    +128 extCarWetnessTransformC (64)
//    +192 extRotate0 (8) unused
//    +200 extRotate1 (8) unused
//    +208 extRainMult (4) unused
//    +212 extStreamMult (4) unused
//    +216 extRainHeatingK (4)
//    +220 extRotateMix (4) unused
//    +224 extDir0 (12) unused
//    +236 extCarWetness (4)
//    +240 extDir1 (12) unused
//    +252 extPuddleAmount (4) unused
//    +256 extShadowTransformG (64) unused
//    +320 extReliefTransformW (64) unused
//    +384 extPuddleIndex (784) unused
// ISGN | POSITION0 r0 sv0 maskf; NORMAL0 r1 sv0 mask7; TEXCOORD0 r2 sv0 mask3; TANGENT0 r3 sv0 mask7
// OSGN | SV_POSITION0 r0 sv1 maskf; TEXCOORD0 r1 sv0 mask7; TEXCOORD21 r1 sv0 mask8; TEXCOORD1 r2 sv0 mask7; TEXCOORD22 r2 sv0 mask8; TEXCOORD2 r3 sv0 mask3; TEXCOORD20 r3 sv0 mask4; TEXCOORD8 r3 sv0 mask8; TEXCOORD3 r4 sv0 maskf; TEXCOORD6 r5 sv0 mask7; OCCLUSION0 r5 sv0 mask8; TEXCOORD7 r6 sv0 mask7; COLOR0 r7 sv0 mask1; POSITION2 r8 sv0 mask7; NORMAL2 r9 sv0 mask7
vs_5_0
dcl_globalFlags 0x1
dcl_constantbuffer cb0[13]
dcl_constantbuffer cb1[5]
dcl_constantbuffer cb2[28]
dcl_constantbuffer cb3[4]
dcl_constantbuffer cb9[9] dynamicIndexed
dcl_constantbuffer cb5[15]
dcl_sampler s1
dcl_resource_texture2d (float) t23
dcl_input v0
dcl_input v1.xyz
dcl_input v2.xy
dcl_input v3.xyz
dcl_output_siv o0 sv1
dcl_output o1.xyz
dcl_output o1.w
dcl_output o2.xyz
dcl_output o2.w
dcl_output o3.xy
dcl_output o3.z
dcl_output o3.w
dcl_output o4
dcl_output o5.xyz
dcl_output o5.w
dcl_output o6.xyz
dcl_output o7.x
dcl_output o8.xyz
dcl_output o9.xyz
dcl_temps 7
dp3 r0.x, v1.xyzx, cb1[0].xyzx
dp3 r0.y, v1.xyzx, cb1[1].xyzx
dp3 r0.z, v1.xyzx, cb1[2].xyzx
dp4 r1.x, v0, cb1[0]
dp4 r1.y, v0, cb1[1]
dp4 r1.z, v0, cb1[2]
dp4 r2.w, v0, cb1[3]
ne r0.w, l(0, 0, 0, 0), cb9[0].x
if_nz r0.w
add r3.xyz, r1.xyzx, -cb9[0].xyzx
dp3 r0.w, cb9[1].xyzx, r3.xyzx
lt r3.x, cb9[0].w, r0.w
add_sat r3.y, -r0.w, l(2)
movc r0.w, r3.x, r3.y, r0.w
lt r3.x, l(0), r0.w
bfi r3.x, l(1), l(2), r3.x, l(0)
mov r1.w, l(1)
dp4 r4.x, r1, cb9[r3.x + 2]
dp4 r4.y, r1, cb9[r3.x + 3]
dp4 r4.z, r1, cb9[r3.x + 4]
min r0.w, |r0.w|, l(1)
add r3.xyz, -r1.xyzx, r4.xyzx
mad r2.xyz, r0.wwww, r3.xyzx, r1.xyzx
else 
mov r2.xyz, r1.xyzx
endif 
dp4 r3.x, r2, cb0[0]
dp4 r3.y, r2, cb0[1]
dp4 r3.z, r2, cb0[2]
dp4 r3.w, r2, cb0[3]
dp4 o0.x, r3, cb0[4]
dp4 o0.y, r3, cb0[5]
dp4 o0.z, r3, cb0[6]
dp4 o0.w, r3, cb0[7]
add r3.xyw, r2.xyxz, -cb0[12].xyxz
ushr r4.xy, v3.yzyy, l(16, 24, 0, 0)
ubfe r5, l(8, 8, 8, 8), l(16, 8, 16, 8), v3.yxxz
udiv r0.w, null, r5.x, l(255)
utof o2.w, r0.w
and r0.w, cb2[27].w, l(33554432)
if_nz r0.w
dp3 r0.w, r3.xywx, r3.xywx
rsq r1.w, r0.w
mul r1.w, r1.w, r3.y
lt r4.z, |r1.w|, l(0.001)
movc r1.w, r4.z, l(0.001), r1.w
sqrt r0.w, r0.w
mul r0.w, r1.w, -r0.w
mul r0.w, r0.w, cb2[5].w
mul r0.w, r0.w, l(1.4427)
exp r0.w, r0.w
add r0.w, -r0.w, l(1)
div r0.w, r0.w, r1.w
mul_sat r0.w, r0.w, cb2[11].x
log r0.w, r0.w
mul r0.w, r0.w, cb2[11].w
exp r0.w, r0.w
mul r6.y, r0.w, cb2[6].x
else 
div r0.w, r3.z, cb2[5].w
mul r0.w, r0.w, l(5.77078)
exp r0.w, r0.w
div r1.w, l(1, 1, 1, 1), r0.w
add r3.z, -r0.w, r1.w
add r0.w, r0.w, r1.w
div_sat r0.w, r3.z, r0.w
mul r6.y, r0.w, cb2[6].x
endif 
dp4 o4.x, r2, cb3[0]
dp4 o4.y, r2, cb3[1]
dp4 o4.z, r2, cb3[2]
dp4 o4.w, r2, cb3[3]
and r2.xy, v3.xzxx, l(255, 255, 0, 0)
utof r2.xy, r2.xyxx
utof r5.xyz, r5.yzwy
mov r2.zw, r5.xxxy
mul r0.w, r2.y, l(0.00392157)
mad r2.xyz, r2.wxzw, l(0.00784314, 0.00784314, 0.00784314, 0), l(-1, -1, -1, 0)
dp3 o5.x, r2.yzxy, cb1[0].xyzx
dp3 o5.y, r2.yzxy, cb1[1].xyzx
dp3 o5.z, r2.yzxy, cb1[2].xyzx
mul r5.xyw, r2.xyxz, v1.yzyx
mad r2.xyz, r2.zxyz, v1.zxyz, -r5.xywx
dp3 o6.x, r2.xyzx, cb1[0].xyzx
dp3 o6.y, r2.xyzx, cb1[1].xyzx
dp3 o6.z, r2.xyzx, cb1[2].xyzx
f16tof32 r6.x, v3.y
f16tof32 o1.w, r4.x
mul r0.w, r0.w, r0.w
mul r1.w, r5.z, l(0.00392157)
mad r1.w, r1.w, r1.w, -r0.w
mad r1.w, cb1[4].x, r1.w, r0.w
mad_sat r1.w, r1.w, cb2[20].x, cb2[20].y
log r1.w, r1.w
mul r1.w, r1.w, cb2[20].z
exp o7.x, r1.w
add r1.xyz, r1.xyzx, -cb0[12].xyzx
mov r1.w, l(1)
dp4 o8.x, r1, cb5[0]
dp4 o8.y, r1, cb5[1]
dp4 o8.z, r1, cb5[2]
dp3 o9.x, r0.xyzx, cb5[0].xyzx
dp3 o9.y, r0.xyzx, cb5[1].xyzx
dp3 o9.z, r0.xyzx, cb5[2].xyzx
ubfe r2.x, l(8), l(16), v3.z
utof r2.x, r2.x
mul r2.y, r2.x, l(0.00392157)
utof r2.z, r4.y
mul r2.z, r2.z, cb5[13].z
lt r2.x, l(229.5), r2.x
movc r0.w, r2.x, r0.w, r2.y
add r0.w, r0.w, r0.w
min r0.w, r0.w, l(1)
mul r2.x, r2.z, l(0.00392157)
mad r0.w, r2.x, -r0.w, r0.w
mul r0.w, r0.w, cb5[14].w
eq r2.x, cb5[14].w, l(2)
if_nz r2.x
dp4 r2.x, r1, cb5[8]
dp4 r2.y, r1, cb5[10]
sample_l r1.x, r2.xyxx, t23, s1, l(0)
mul r0.w, r0.w, r1.x
endif 
max r0.w, r0.w, l(0)
min o5.w, r0.w, l(2)
mov o1.xyz, r0.xyzx
mov o2.xyz, r3.xywx
mov r6.zw, v2.xxxy
mov o3, r6.zwxy
ret 
// instr=130 tex/ld=1
