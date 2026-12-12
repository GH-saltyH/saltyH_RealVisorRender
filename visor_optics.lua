-- Cached geometry + live HDR optics. Inject scene dependencies; no main
-- material replacement or per-frame reflection BVH trace. Native HDR colour
-- supplements light at depth-checked cached hits without erasing the image.
return function(d)
    local st={step=0,status='Waiting for optics',bakes=0,completedBakes=0,draws=0}
    local keys={'Frame','Rubber','Fabric','Face','Balaklava','Cam','CamCover','CamFabric'}
    local names={'FRAME_MAIN','BAND_INNER','BODY_FABRIC_TRACE','DRIVER_FACE','DRIVER_BALAKLAVA','CAM','CAM_COVER','CAM_FABRIC'}
    local files={'frame','rubber','fabric','face','balaklava','cam','camCover','camFabric'}
    local root=d.folder..'/texture/GLASS/E1_GEOMETRY/'
    local r=d.runtime
    local materials=dofile(root..'optics_materials.lua')
    -- R-5b (TRAIL_REVIEW3 section 233): the reflected interior takes the materials of the DIRECT view, not the legacy bake
    -- textures (grey rubber, striped fabric normal). Balaclava: E-1 keeps the authored knit txDiffuse / txNormal -> already
    -- equal. Band: R1b black rubber (BAND_MAT). Fabric: E-1 CSP cloth with our flat input (or flat albedo) + flat normal.
    local function reflMaterials()
        if r.RAIN_VISOR_OPTICS_R5_MATERIALS==false then return {} end
        local m={}
        if r.RAIN_VISOR_LAYER_BAND_MAT~=false then m.band=true end
        if r.RAIN_VISOR_LAYER_CSP_CLOTH==true then
            local inputSet=math.floor((r.RAIN_VISOR_LAYER_CSP_INPUT or 0)+.5)
            local a=inputSet>=1 and (r.RAIN_VISOR_LAYER_CSP_INPUT_ALBEDO or .125) or (r.RAIN_VISOR_LAYER_CSP_FLAT_ALBEDO or 0)
            if a>0 then m.fabricTxD=vec3(a,a*.98,a*.95) end
            m.fabricFlatNormal=inputSet>=1 or r.RAIN_VISOR_LAYER_CSP_CLEAN_NORMAL~=false
            -- section 235: E-1 input set 1 / 2 = fleece txDetail + txNormalDetail tiled by detailUVMultiplier
            if inputSet>=1 and r.RAIN_VISOR_OPTICS_R5_FABRIC_DETAIL~=false then
                local fx=d.folder..'/texture/GLASS/FX/'
                m.fabricDetail=fx..(inputSet==2 and 'fabric_fleece_detail_v4.dds' or 'fabric_fleece_detail.dds')
                m.fabricNormalDetail=fx..(inputSet==2 and 'fabric_fleece_pbr_v4.dds' or 'fabric_fleece_pbr_v3.dds')
                m.detailScale=r.RAIN_VISOR_LAYER_CSP_DETAIL_SCALE or 18
                -- nePBR: pbNormalDetailPBRMults.x (.5) x |detailNormalBlend| (E-A2 uses the same), x our reflection slider
                m.detailNormalK=.5*(r.RAIN_VISOR_LAYER_CSP_DETAIL_INTENSITY or 1)*(r.RAIN_VISOR_OPTICS_R5_FABRIC_NORMAL or 1)
            end
        end
        return m
    end
    local shaders={}
    local function shader(name)
        if not shaders[name] then
            local f=assert(io.open(d.folder..'/shaders/'..name..'.hlsl','rb'))
            shaders[name]=f:read('*a');f:close()
        end
        return shaders[name]
    end
    -- R-2' (section 226): visor layer stack -> angle LUT (visor_stack.lua, shaders/visorStackLut.hlsl)
    local stack=dofile(d.folder..'/visor_stack.lua')({runtime=r,shader=shader})
    st.stack=stack
    local function canvas(w,h,mips,format)
        return ui.ExtraCanvas(vec2(w,h),mips,render.AntialiasingMode.None,format or render.TextureFormat.R16G16B16A16.Float)
    end
    local function safeDraw(params)
        local mesh=params.mesh;local visible=mesh:isVisible(1)
        render.setCullMode(render.CullMode.None);render.setBlendMode(render.BlendMode.Opaque)
        render.setDepthMode(render.DepthMode.Normal)
        local ok,result=pcall(function() mesh:setVisible(true,false);return render.mesh(params) end)
        mesh:setVisible(visible,false)
        render.setBlendMode(render.BlendMode.BlendPremultiplied);render.setDepthMode(render.DepthMode.ReadOnly)
        if not ok then error(result) end
        return result
    end
    local function ready(value)
        if value==false then st.pending=true;st.status='Optics shader/capture preparing';return false end
        return true
    end
    function st:disposeBake()
        self.statsGeneration=(self.statsGeneration or 0)+1;self.statsPending=false
        for _,name in ipairs({'hit','surface','material','glass','shA','shB','aoA','aoB','radiance','dirHit','dirSurface','shDA','shDB','aoDA','aoDB','sunVisA','sunVisB','lens','lensBlur','lensS1','lensS2','reflSunA','reflSunB','exterior'}) do
            if self[name] then self[name]:dispose();self[name]=nil end
        end
        self.ready=false;self.step=0;self.key=nil;self.completedKey=nil;self.stats=nil
        self.fillStep=0;self.fillReady=false   -- H1 (TRAIL_REVIEW3 section 114)
        self.sunVisReady=false;self.sunVisLight=nil   -- H2a (section 122)
        self.lensReady=false;self.lensParams=nil;self.deferred=nil   -- R-1' (section 215)
        self.lensCov=nil;self.lensSmoothPx=nil;self.lensBlurDone=false;self.lensWait=nil   -- section 216, 219
        self.reflSunReady=false;self.reflSunLight=nil   -- section 220
    end
    function st:dispose()
        -- 274: the CSP cloth replacement is no longer undone here (optics off keeps the material improvements); it is
        -- restored only by its own switches (updateCspCloth -> restoreCspCloth) or restoreAllCsp called explicitly
        self:restoreNativeSun()
        self:disposeBake()
        self.statsGeneration=(self.statsGeneration or 0)+1;self.statsPending=false;self.statsRequested=false
        for _,name in ipairs({'sunA','sunB','probeShot','probeExpected','statsCanvas','pupilA','pupilB','pupilRead'}) do
            if self[name] then self[name]:dispose();self[name]=nil end
        end
        self.sunReady=false;self.probeReady=false;self.probeOwner=nil
    end
    -- H2a (TRAIL_REVIEW3 section 122): the native sun terms of the fill meshes are zeroed at runtime while our pass draws the
    -- sun with BVH visibility. Every property READ of this module returns the authored value, so the cache key, the bake
    -- and the fill keep their inputs (no rebake loop, no zero ksDiffuse in the fill).
    local nativeSaved={}   -- [mesh name] = {ref=MeshRef, values={ksDiffuse=..., ksSpecular=..., sunSpecular=...}}
    local function savedValue(ref,key)
        for _,s in pairs(nativeSaved) do
            if rawequal(s.ref,ref) and s.values[key]~=nil then return s.values[key] end
        end
    end
    local function property(ref,key,fallback)
        local saved=savedValue(ref,key);if saved~=nil then return saved end
        local ok,v=pcall(function() return ref:getMaterialPropertyValue(key) end)
        return ok and type(v)=='number' and v or fallback
    end
    local function bindScene(p,pose)
        p.textures.txOptGeometry=root..'optics_geometry.dds'
        p.values.gOptPose=pose;p.values.gOptPoseInverse=pose:inverse()
        p.values.gOptRange=r.RAIN_VISOR_OPTICS_TRACE_RANGE
        p.values.gOptClassRange=math.max(r.RAIN_VISOR_OPTICS_CLASS_RANGE or .4,r.RAIN_VISOR_OPTICS_TRACE_RANGE)   -- R-0 (section 215)
        for i,key in ipairs(keys) do
            local e=d.editor(names[i]);assert(e and e.targetMesh and #e.targetMesh==1,'Optics requires one mesh: '..names[i])
            local ref=e.targetMesh
            p.values['gOpt'..key..'Inverse']=ref:getWorldTransformationRaw():inverse()
            p.values['gOpt'..key..'Visible']=e.visible~=false and 1 or 0
            local records=assert(materials[files[i]].records,'Rebuild optics assets: missing geometry offsets')
            p.values['gOpt'..key..'Records']=vec3(records[1],records[2],records[3])
        end
        local band=d.editor('GLASS_EXT_FX');assert(band and band.targetMesh and #band.targetMesh==1,'Missing visor band mesh')
        p.values.gOptBandInverse=band.targetMesh:getWorldTransformationRaw():inverse()
        p.values.gOptBandVisible=band.visible~=false and 1 or 0
        local records=assert(materials.band.records,'Rebuild optics assets: missing band offsets')
        p.values.gOptBandRecords=vec3(records[1],records[2],records[3])
        p.values.gOptMaterialNormal=r.RAIN_VISOR_OPTICS_MATERIAL_NORMAL
        p.values.gOptBandTransmission=r.RAIN_VISOR_OPTICS_BAND_TRANSMISSION
        p.values.gOptGlassTransmission=stack.clearT()   -- section 229: the clear visor stack (was GLASS_TRANSMISSION)
    end
    local function bindBake(p,pose,pass,id)
        bindScene(p,pose)
        p.textures.txOptVisorNormal=d.folder..'/texture/GLASS/FX/int_txNormal.dds'
        if pass==0 then p.textures.txOptBandDiffuse=d.folder..'/texture/GLASS/FX/ext_txBand.png' end   -- section 217 crossing
        p.values.gOptDetailOn=0;p.values.gOptDetailScale=1;p.values.gOptFlatColor=vec3(1,1,1)   -- section 235 defaults
        p.values.gOptNormalUVScale=1;p.values.gOptNormalK=1
        if id then
            local material=materials[files[id]]
            p.values.gOptMaterialID=id
            if pass==1 then
                p.textures.txOptNormal=root..(material.txNormal or 'neutral_normal.png')
                p.textures.txOptMaps=root..(material.txMaps or material.txNormal or 'neutral_normal.png')
                p.values.gOptHasMaps=material.txMaps and 1 or 0
                p.values.gOptMaterialSpecular=math.max(property(d.editor(names[id]).targetMesh,'ksSpecular',0),0)
                local rm=id==3 and reflMaterials() or {}
                if id==3 and rm.fabricFlatNormal then   -- R-5b (section 233): E-1 flat normal, cloth (no Blinn)
                    p.textures.txOptNormal=root..'neutral_normal.png';p.textures.txOptMaps=root..'neutral_normal.png'
                    p.values.gOptHasMaps=0;p.values.gOptMaterialSpecular=0
                    if rm.fabricNormalDetail then   -- section 235: the fleece normal detail instead of flat
                        p.textures.txOptNormal=rm.fabricNormalDetail
                        p.values.gOptNormalUVScale=rm.detailScale
                        p.values.gOptNormalK=rm.detailNormalK/math.max(r.RAIN_VISOR_OPTICS_MATERIAL_NORMAL or 1,1e-3)
                    end
                end
            end
            local rm2=pass==2 and id==3 and reflMaterials() or {}
            if pass==2 and rm2.fabricDetail and rm2.fabricTxD then   -- section 235: flat input x fleece detail
                p.values.gOptDetailOn=1;p.values.gOptDetailScale=rm2.detailScale;p.values.gOptFlatColor=rm2.fabricTxD
            end
            if pass==2 then
                p.textures.txOptDiffuse=rm2.fabricDetail and rm2.fabricTxD and rm2.fabricDetail or root..material.txDiffuse
                p.textures.txOptMaps=root..(material.txMaps or material.txDiffuse)
                p.values.gOptHasMaps=material.txMaps and 1 or 0
                p.values.gOptRoughness=math.sqrt(2/(math.max(property(d.editor(names[id]).targetMesh,'ksSpecularEXP',16),0)+2))
            end
        end
    end
    local function q(v) return math.abs(v)<.00005 and '0.0000' or string.format('%.4f',v) end
    local function vectorKey(v) return q(v.x)..','..q(v.y)..','..q(v.z) end
    local KEY_POINTS={vec3(),vec3(1,0,0),vec3(0,1,0),vec3(0,0,1)}   -- PERF-14: allocated once (read-only)
    local function getProp(ref,key) return ref:getMaterialPropertyValue(key) end
    local function propertyFast(ref,key,fallback)   -- = property, without a new closure per call
        if next(nativeSaved) then local saved=savedValue(ref,key);if saved~=nil then return saved end end
        local ok,v=pcall(getProp,ref,key)
        return ok and type(v)=='number' and v or fallback
    end
    -- PERF-14: labels (the invalidation message) are built only when asked (key changed); the key string is unchanged.
    function st:cacheKey(sim,pose,wantLabels)
        local inverse=pose:inverse()
        local neutralEye,look,up
        if d.localFrame then neutralEye,look,up=d.localFrame() end
        if not neutralEye then
            local motion=inverse:transformVector(d.motionWorld())
            neutralEye=inverse:transformPoint(sim.cameraPosition)+motion
            look=inverse:transformVector(sim.cameraLook);up=inverse:transformVector(sim.cameraUp)
        end
        local key={d.profileKey(),r.MODEL_PATH,d.modelHash(),vectorKey(neutralEye),vectorKey(look),
            vectorKey(up),q(sim.cameraFOV),tostring(d.width()),tostring(d.height()),
            q(sim.cameraClipNear or .0035),
            tostring(r.RAIN_VISOR_OPTICS_WIDTH),'triangle-tangent-v8-exit-t',q(r.RAIN_VISOR_OPTICS_MATERIAL_NORMAL),
            q(r.RAIN_VISOR_OPTICS_BAND_TRANSMISSION),q(stack.clearT()),q(r.RAIN_VISOR_OPTICS_TRACE_RANGE),
            q(r.RAIN_VISOR_OPTICS_CLASS_RANGE or .4)}
        local labels=wantLabels and {'Profile','Model path','Model hash','Local eye','Local look','Local up','Camera FOV','Target width','Target height',
            'Near clip','Bake width','Visor normal','Material normal','Band transmission','Glass transmission','Trace range','Miss classify range'} or nil
        local function transformKey(matrix,label,worldSpace)
            for i=1,4 do
                local p=matrix:transformPoint(KEY_POINTS[i])
                key[#key+1]=vectorKey(worldSpace and inverse:transformPoint(p) or p)
                if labels then labels[#key]=label end
            end
        end
        if d.rootTransform then transformKey(d.rootTransform(),'Model local transform',false) end
        for _,name in ipairs({'GLASS_INT_FX','GLASS_EXT_FX','FRAME_MAIN','BAND_INNER','BODY_FABRIC_TRACE','DRIVER_FACE','DRIVER_BALAKLAVA','CAM','CAM_COVER','CAM_FABRIC'}) do
            local e=d.editor(name);key[#key+1]=name..tostring(e and e.visible~=false or false)
            if labels then labels[#key]=name..' visibility' end
            if e and e.targetMesh and #e.targetMesh==1 then
                -- Use authored local transforms in the camera-attached runtime.
                -- Multiplying world/inverse world matrices introduces float
                -- jitter at track-scale coordinates even when geometry is fixed.
                local matrix=d.localTransform and d.localTransform(e.targetMesh) or e.targetMesh:getWorldTransformationRaw()
                transformKey(matrix,name..' local transform',not d.localTransform)
                key[#key+1]=q(propertyFast(e.targetMesh,'ksSpecularEXP',16))
                if labels then labels[#key]=name..' material exponent' end
                key[#key+1]=q(propertyFast(e.targetMesh,'ksSpecular',0))
                if labels then labels[#key]=name..' material specular' end
            end
        end
        local rmk=reflMaterials()
        key[#key+1]='R5b-'..tostring(rmk.fabricFlatNormal==true)..'-'..tostring(rmk.fabricDetail or '')..'-'..q(rmk.detailScale or 0)
            ..'-'..q(rmk.detailNormalK or 0)..'-'..q(rmk.fabricTxD and rmk.fabricTxD.x or 0)   -- sections 233, 235
        if labels then labels[#key]='Reflected fabric flat normal (R-5b)' end
        return table.concat(key,'|'),neutralEye,key,labels
    end
    function st:startBake(sim,pose,key,neutralEye)
        materials=dofile(root..'optics_materials.lua')
        self:disposeBake();self.key=key;self.eyeLocal=neutralEye:clone()
        self.bakePose=pose:clone()
        -- Remove G-force from the initial bake eye; do not bake transient motion.
        self.bakeEye=pose:transformPoint(neutralEye)
        self.w=math.max(128,math.min(4096,math.floor(r.RAIN_VISOR_OPTICS_WIDTH+.5)))
        self.h=math.max(64,math.floor(self.w*d.height()/math.max(d.width(),1)+.5))
        self.mips=math.floor(math.log(math.max(self.w,self.h))/math.log(2))+1
        local code=shader('visorOpticsTrace')..'\n'..shader('visorOpticsBake')
        self.bakeParams={}
        for pass,name in ipairs({'hit','surface','material','glass'}) do
            local draws={}
            for id=1,(name=='surface' or name=='material') and #keys or 1 do
                local p={async=true,transform='original',mesh=d.editor('GLASS_INT_FX').targetMesh,
                    shader='#define OPT_BAKE_PASS '..(pass-1)..'\n'..code,textures={},values={gOptEye=self.bakeEye}}
                bindBake(p,pose,pass-1,(name=='surface' or name=='material') and id or nil)
                draws[#draws+1]=p
            end
            self.bakeParams[name]=draws
            local format=name=='hit' and render.TextureFormat.R32G32B32A32.Float
                or name=='material' and render.TextureFormat.R8G8B8A8.UNorm or render.TextureFormat.R16G16B16A16.Float
            self[name]=ac.GeometryShot({opaque=function()
                for _,p in ipairs(draws) do
                    if safeDraw(p)==false then
                        self.capturePending=self.capturePending or {};self.capturePending[name]=true
                        return -- normal async compile; never throw across a CSP callback
                    end
                end
            end},vec2(self.w,self.h),1,true,
                render.AntialiasingMode.None,format)
            self[name]:setSky(false);self[name]:setParticles(false);self[name]:setClearColor(rgbm(0,0,0,0))
            self[name]:setClippingPlanes(math.max(sim.cameraClipNear or .0035,.001),sim.cameraClipFar or 1000)
        end
        self.bakeLook=sim.cameraLook:clone();self.bakeUp=sim.cameraUp:clone();self.bakeFov=sim.cameraFOV
        self.bakes=self.bakes+1;self.status='Baking reflection hit/material buffers'
    end
    -- 276: the bake also feeds the H1 opening fill / H2a sun / E-A1, which belong to the housing material: they keep
    -- running with the cached optics (interior reflection composite) off. Optics off now only stops the composite.
    function st:bakeWanted()
        return r.RAIN_VISOR_OPTICS_ENABLED and r.RAIN_VISOR_OPTICS_TIER>=1 or r.RAIN_VISOR_LAYER_H1_FILL~=false
    end
    function st:updateBake()
        if not self:bakeWanted() then
            if self.hit then self:disposeBake() end;return
        end
        self.ready=false
        local tv=RV_PROF and RV_PROF.on and os.preciseClock()
        local valid=d.validate()
        if tv then RV_PROF.add('RV E7/bake: validate (CPU)',(os.preciseClock()-tv)*1000) end
        if not valid then self.status=d.validationStatus();return end
        local prof=RV_PROF and RV_PROF.on;local t0=prof and os.preciseClock()   -- PERF-13 CPU probe
        -- PERF-14 (PERF-13 probe: 0.29 ms / frame -- the asset stamp was opened and read from disk EVERY frame): read at
        -- most every 2 s; a rebuilt / removed asset set is still noticed, within 2 s instead of the next frame.
        local now=os.clock()
        if self.verifyHash==nil or now-(self.verifyAt or -1e9)>=2 then
            local f=io.open(root..'optics.verify','rb')
            if f then self.verifyHash=(f:read('*l') or ''):gsub('%s+$','');f:close() else self.verifyHash=false end
            self.verifyAt=now
        end
        if prof then RV_PROF.add('RV E7/bake: optics.verify read (CPU)',(os.preciseClock()-t0)*1000) end
        if self.verifyHash==false then self.status='Missing optics assets: run build_visor_optics_assets.py';return end
        local opticsHash=self.verifyHash
        if opticsHash~=d.modelHash() then self.status='Optics assets/model hash mismatch; rebuild optics assets';return end
        local pose=d.pose();if not pose then self.status='Waiting for helmet pose';return end
        local t1=prof and os.preciseClock()
        local sim=ac.getSim();local key,eye,parts,labels=self:cacheKey(sim,pose)
        if key~=self.pendingKey then key,eye,parts,labels=self:cacheKey(sim,pose,true) end   -- PERF-14: labels only on change
        if prof then RV_PROF.add('RV E7/bake: cacheKey (CPU)',(os.preciseClock()-t1)*1000) end
        if key~=self.pendingKey then
            if self.pendingParts then
                for i=1,math.max(#parts,#self.pendingParts) do
                    if parts[i]~=self.pendingParts[i] then
                        self.lastInvalidation=(labels[i] or 'Cache input')..': '..tostring(self.pendingParts[i])..' -> '..tostring(parts[i]);break
                    end
                end
            else self.lastInvalidation='Initial bake' end
            self.pendingParts=parts
            self.pendingKey=key;self.changedAt=os.clock()
            if self.key and self.key~=key then self:disposeBake() end
        end
        if self.key~=key then
            if self.bakes>0 and os.clock()-self.changedAt<.2 then self.status='Waiting for stable optics profile';return end
            self:startBake(sim,pose,key,eye)
        end
        if self.step<4 then
            local name=({'hit','surface','material','glass'})[self.step+1]
            -- Head/world motion can continue while baking. Place the canonical
            -- eye and axes back into the current helmet frame for each pass.
            local inverse=self.bakePose:inverse()
            local look=pose:transformVector(inverse:transformVector(self.bakeLook)):normalize()
            local up=pose:transformVector(inverse:transformVector(self.bakeUp)):normalize()
            local eyeWorld=pose:transformPoint(self.eyeLocal)
            for id,p in ipairs(self.bakeParams[name]) do
                bindBake(p,pose,self.step,(name=='surface' or name=='material') and id or nil)
                p.values.gOptEye=eyeWorld
            end
            self.capturePending=self.capturePending or {};self.capturePending[name]=false
            local updated=(d.captureUpdate or function(shot,...) return shot:update(...) end)(self[name],eyeWorld,look,up,self.bakeFov)
            if not ready(updated) or not ready(not self.capturePending[name]) then return false end
            if name=='hit' then
                self.bakePose=pose:clone();self.bakeEye=eyeWorld:clone()
                self.bakeLook=look:clone();self.bakeUp=up:clone()
                self.view=self.hit:viewMatrix():clone();self.projection=self.hit:projectionMatrix():clone()
            end
            self.step=self.step+1
            if self.step==4 then
                self.shA=canvas(self.w,self.h,1);self.shB=canvas(self.w,self.h,1)
                self.aoA=canvas(self.w,self.h,1);self.aoB=canvas(self.w,self.h,1)
                self.shA:clear(rgbm(0,0,0,0));self.aoA:clear(rgbm(0,0,0,0))
                self.visibilityParams={async=true,blendMode=render.BlendMode.Opaque,shader=shader('visorOpticsTrace')..'\n'..shader('visorOpticsVisibility'),textures={},values={}}
            end
            return
        end
        if self.step<44 then
            local sample=self.step-4;local ao=sample>=32;local index=ao and sample-32 or sample
            local a,b=ao and self.aoA or self.shA,ao and self.aoB or self.shB
            local p=self.visibilityParams;bindScene(p,pose)
            p.textures.txOptBandDiffuse=d.folder..'/texture/GLASS/FX/ext_txBand.png'
            p.textures.txOptPrevious=a;p.textures.txOptHit=self.hit;p.textures.txOptSurface=self.surface
            p.values.gOptSample=index;p.values.gOptVisibilityPass=ao and 1 or 0
            if not ready(b:updateSceneWithShader(p)) then return false end
            if ao then self.aoA,self.aoB=b,a else self.shA,self.shB=b,a end
            self.step=self.step+1;self.status=string.format('Optics bake %d/44 (SH 32 rays, AO 8 rays)',self.step)
            return
        end
        if not self.radiance then self.radiance=canvas(self.w,self.h,self.mips) end
        if self.completedKey~=self.key then self.completedBakes=self.completedBakes+1;self.completedKey=self.key end
        self.ready=true;self.status='Optics bake cached; lighting only each frame'
        if self:updateLensBake(pose)==false then return false end
        if self:updateFillBake(pose)==false then return false end
    end
    -- R-1' LENS BAKE (TRAIL_REVIEW3 section 215): one change-only GeometryShot of GLASS_INT_FX from the bake eye, after the
    -- reflection bake. Per texel the pupil-bundle blur ellipse (bake px per 1 mm pupil diameter, visorOpticsBake pass 4).
    function st:updateLensBake(pose)
        local focus=math.max(r.RAIN_VISOR_OPTICS_LENS_FOCUS_M or 0,0)   -- section 217: reflection focus, 0 = infinity
        if self.lensReady and self.lensFocus~=focus then self.lensReady=false;self.lensCov=nil end
        if self.lensReady then return end
        self.lensWait='lens bake'
        local sim=ac.getSim()
        if not self.lens then
            local code=shader('visorOpticsTrace')..'\n'..shader('visorOpticsBake')
            local p={async=true,transform='original',mesh=d.editor('GLASS_INT_FX').targetMesh,
                shader='#define OPT_BAKE_PASS 4\n'..code,textures={},values={}}
            self.lensParams=p
            self.lens=ac.GeometryShot({opaque=function()
                if safeDraw(p)==false then self.lensPending=true end
            end},vec2(self.w,self.h),1,true,render.AntialiasingMode.None,render.TextureFormat.R16G16B16A16.Float)
            self.lens:setSky(false);self.lens:setParticles(false);self.lens:setClearColor(rgbm(0,0,0,0))
            self.lens:setClippingPlanes(math.max(sim.cameraClipNear or .0035,.001),sim.cameraClipFar or 1000)
        end
        local inverse=self.bakePose:inverse()
        local look=pose:transformVector(inverse:transformVector(self.bakeLook)):normalize()
        local up=pose:transformVector(inverse:transformVector(self.bakeUp)):normalize()
        local eyeWorld=pose:transformPoint(self.eyeLocal)
        local p=self.lensParams;bindScene(p,pose)
        p.values.gOptEye=eyeWorld
        p.values.gOptLensPupilRadius=.001          -- 1 mm pupil radius: well above the float rounding of the trace
        p.values.gOptLensMaxPx=64                   -- per 1 mm diameter; larger = silhouette / mixed bundle -> fallback
        p.values.gOptLensMissDiopter=20             -- fallback vergence of an exterior miss (concave visor, ~R 0.1 m)
        p.values.gOptLensAngular=self.h*.5/math.tan(math.rad(self.bakeFov)*.5)
        p.values.gOptLensFocus=focus;self.lensFocus=focus
        self.lensPending=false
        local updated=(d.captureUpdate or function(shot,...) return shot:update(...) end)(self.lens,eyeWorld,look,up,self.bakeFov)
        if not ready(updated) or not ready(not self.lensPending) then return false end
        self.lensReady=true;self.lensCov=nil
    end
    -- section 216: one-time separable smoothing of the lens covariance (per-triangle curvature steps), redone when the
    -- smoothing radius changes.
    function st:updateLensSmooth()
        local sigma=math.max(1,r.RAIN_VISOR_OPTICS_LENS_SMOOTH_PX or 32)
        if self.lensCov and self.lensSmoothPx==sigma then return end
        self.lensS1=self.lensS1 or canvas(self.w,self.h,1);self.lensS2=self.lensS2 or canvas(self.w,self.h,1)
        local step=2
        self.lensSmoothParams=self.lensSmoothParams or {async=true,blendMode=render.BlendMode.Opaque,shader=shader('visorOpticsLensSmooth'),textures={},values={}}
        local p=self.lensSmoothParams
        p.values.gOptSmoothTaps=math.min(math.ceil(2*sigma/step),96);p.values.gOptSmoothSigma=sigma/step
        p.textures.txOptLensIn=self.lens;p.values.gOptSmoothStep=vec2(step/self.w,0)
        if not ready(self.lensS1:updateSceneWithShader(p)) then return false end
        p.textures.txOptLensIn=self.lensS1;p.values.gOptSmoothStep=vec2(0,step/self.h)
        if not ready(self.lensS2:updateSceneWithShader(p)) then return false end
        self.lensCov=self.lensS2;self.lensSmoothPx=sigma
    end
    -- R-1' AUTO PUPIL (section 215): 1x1 ping-pong state on the GPU; a slow async readback only for the UI.
    function st:updatePupil(scene,maxMip)
        if not self.pupilA then
            self.pupilA=canvas(1,1,1,render.TextureFormat.R32G32B32A32.Float);self.pupilB=canvas(1,1,1,render.TextureFormat.R32G32B32A32.Float)
            self.pupilA:clear(rgbm(0,0,0,0));self.pupilB:clear(rgbm(0,0,0,0))
        end
        local now=os.preciseClock();local dt=self.pupilClock and math.min(now-self.pupilClock,.25) or 0;self.pupilClock=now
        self.pupilParams=self.pupilParams or {async=true,blendMode=render.BlendMode.Opaque,shader=shader('visorOpticsPupil'),textures={},values={}}
        local p=self.pupilParams
        p.textures.txOptScene=scene;p.textures.txOptPupilPrevious=self.pupilA
        p.values.gOptSceneMaxMip=maxMip;p.values.gOptPupilDt=dt
        p.values.gOptPupilAuto=r.RAIN_VISOR_OPTICS_PUPIL_AUTO~=false and 1 or 0
        p.values.gOptPupilManual=r.RAIN_VISOR_OPTICS_PUPIL_MM or 3
        p.values.gOptPupilMin=r.RAIN_VISOR_OPTICS_PUPIL_MIN_MM or 2;p.values.gOptPupilMax=r.RAIN_VISOR_OPTICS_PUPIL_MAX_MM or 7
        p.values.gOptPupilLumScale=r.RAIN_VISOR_OPTICS_PUPIL_LUM_SCALE or 200
        p.values.gOptPupilTauConstrict=r.RAIN_VISOR_OPTICS_PUPIL_TAU_CONSTRICT or .3
        p.values.gOptPupilTauDilate=r.RAIN_VISOR_OPTICS_PUPIL_TAU_DILATE or 3
        if not ready(self.pupilB:updateSceneWithShader(p)) then return false end
        self.pupilA,self.pupilB=self.pupilB,self.pupilA
        if (self.pupilReadAt or -1e9)<now-.5 and not self.pupilReadPending then
            self.pupilReadAt=now;self.pupilReadPending=true
            -- floatValue reads single-channel formats: unpack R / G / B of the state into a 3x1 R32F row
            self.pupilRead=self.pupilRead or canvas(3,1,1,render.TextureFormat.R32.Float)
            local okRead=self.pupilRead:updateSceneWithShader({async=true,blendMode=render.BlendMode.Opaque,textures={txOptPupil=self.pupilA},values={},
                shader='float4 main(PS_IN pin) { float4 v=txOptPupil.Load(int3(0,0,0)); int x=(int)pin.PosH.x; return (x==0?v.r:x==1?v.g:v.b).xxxx; }'})
            if okRead==false then self.pupilReadPending=false
            else
                self.pupilRead:accessData(function(err,data)
                    self.pupilReadPending=false
                    if data then
                        self.pupilInfo={pupil=data:floatValue(0,0),lum=data:floatValue(1,0),target=data:floatValue(2,0)}
                        data:dispose()
                    end
                end)
            end
        end
    end
    -- R-1' ELLIPTIC BLUR (section 215): radiance -> half-resolution bake-space blur by the lens ellipse x pupil.
    function st:updateLensBlur()
        local w,h=math.max(1,math.floor(self.w/2)),math.max(1,math.floor(self.h/2))
        if self.lensBlur and (self.lensBlurW~=w or self.lensBlurH~=h) then self.lensBlur:dispose();self.lensBlur=nil end
        self.lensBlur=self.lensBlur or canvas(w,h,1);self.lensBlurW=w;self.lensBlurH=h
        self.lensBlurParams=self.lensBlurParams or {async=true,blendMode=render.BlendMode.Opaque,shader=shader('visorOpticsLensBlur'),textures={},values={}}
        local p=self.lensBlurParams
        p.textures.txOptLens=self.lensCov;p.textures.txOptPupil=self.pupilA;p.textures.txOptRadiance=self.radiance
        p.textures.txOptHit=self.hit   -- section 227: exterior weight in the alpha
        p.values.gOptLensScale=r.RAIN_VISOR_OPTICS_LENS_SCALE or 1
        p.values.gOptLensRoughPx=r.RAIN_VISOR_OPTICS_LENS_ROUGH_PX or 1
        p.values.gOptLensTaps=r.RAIN_VISOR_OPTICS_LENS_TAPS or 16
        p.values.gOptLensInvSize=vec2(1/self.w,1/self.h)
        p.values.gOptRadianceMaxMip=(self.mips or 1)-1
        if not ready(self.lensBlur:updateSceneWithShader(p)) then return false end
    end
    -- R-3 (sections 227-228): exterior radiance per bake texel (escape direction -> CSP reflection cubemap). Its own pass:
    -- the composite's user textures reach t13 = the template's cubemap slot (silent compile failure when sampled there).
    function st:updateExterior(pose)
        if r.RAIN_VISOR_OPTICS_EXTERIOR==false or not self.ready then self.exteriorReady=false;return end
        self.exterior=self.exterior or canvas(self.w,self.h,1)
        self.exteriorParams=self.exteriorParams or {async=true,blendMode=render.BlendMode.Opaque,shader=shader('visorOpticsExterior'),textures={},values={}}
        local p=self.exteriorParams
        p.textures.txOptGlass=self.glass
        p.values.gOptPose=pose;p.values.gOptBakeProjectionInverse=self.projection:inverse()
        p.values.gOptBakeViewInverse=self.view:inverse();p.values.gOptBakePoseInverse=self.bakePose:inverse()
        p.values.gOptExteriorMip=r.RAIN_VISOR_OPTICS_EXTERIOR_MIP or 0
        if not ready(self.exterior:updateSceneWithShader(p)) then self.exteriorReady=false;return false end
        self.exteriorReady=true
    end
    -- section 220: H2a sun visibility of the REFLECTION bake (same shader as the direct fill, no frustum cull). Reduced
    -- buffer (H2_SUN_SCALE of the bake) with MIPs (the top MIP = mean visibility for the indirect entry term).
    function st:updateReflSun(pose)
        if not self.ready then self.reflSunReady=false;return end   -- section 229: always on (no legacy toggle)
        local sim=ac.getSim()
        local light=(-sim.lightDirection):normalize()
        local localLight=pose:inverse():transformVector(light):normalize()
        local reset=not self.reflSunReady or not self.reflSunLight
            or self.reflSunLight:dot(localLight)<math.cos(math.rad(r.RAIN_VISOR_LAYER_H2_SUN_RESET_DEG or 3))
        local scale=math.max(.05,math.min(1,r.RAIN_VISOR_LAYER_H2_SUN_SCALE or .25))
        local sw,sh=math.max(16,math.floor(self.w*scale+.5)),math.max(16,math.floor(self.h*scale+.5))
        if self.reflSunA and (self.reflSunW~=sw or self.reflSunH~=sh) then
            self.reflSunA:dispose();self.reflSunB:dispose();self.reflSunA=nil;self.reflSunB=nil;self.reflSunReady=false;reset=true
        end
        if not self.reflSunA then
            local mips=math.floor(math.log(math.max(sw,sh))/math.log(2))+1
            self.reflSunA=canvas(sw,sh,mips);self.reflSunB=canvas(sw,sh,mips);self.reflSunW=sw;self.reflSunH=sh;self.reflSunMips=mips
            self.reflSunA:clear(rgbm(0,0,0,0))
        end
        local p=self.reflSunParams
        if not p then
            p={async=true,blendMode=render.BlendMode.Opaque,textures={},values={},
                shader=shader('visorOpticsTrace')..'\n'..shader('visorOpticsSunVis')}
            self.reflSunParams=p
        end
        bindScene(p,pose)
        p.textures.txOptBandDiffuse=d.folder..'/texture/GLASS/FX/ext_txBand.png'
        p.textures.txFillHit=self.hit;p.textures.txFillSurface=self.surface;p.textures.txH2Previous=self.reflSunA
        p.values.gOptRange=r.RAIN_VISOR_OPTICS_TRACE_RANGE or .12
        p.values.gH2Range=r.RAIN_VISOR_LAYER_H2_SUN_RANGE or .4
        p.values.gH2LightWorld=light;p.values.gH2SunUp=light.y>-.02 and 1 or 0
        p.values.gH2Frame=sim.frame%4096
        p.values.gH2SoftRadius=math.tan(math.rad(r.RAIN_VISOR_LAYER_H2_SUN_SOFT_DEG or 1.5))
        p.values.gH2Blend=reset and 1 or (r.RAIN_VISOR_LAYER_H2_SUN_BLEND or .35)
        p.values.gH2Jitter=reset and 0 or 1
        p.values.gH2NoCull=1
        -- section 222: per-texel screen-space shadow ray (halo / chassis) against this frame's depth
        local look=sim.cameraLook:clone():normalize();local up=sim.cameraUp:clone():normalize()
        local side=up:clone():cross(look):normalize();local tanY=math.tan(math.rad(sim.cameraFOV)*.5)
        p.values.gH2CamPos=sim.cameraPosition;p.values.gH2CamLook=look;p.values.gH2CamUp=up;p.values.gH2CamSide=side
        p.values.gH2TanY=tanY;p.values.gH2TanX=tanY*d.width()/math.max(d.height(),1)
        p.values.gH2ScreenShadow=r.RAIN_VISOR_OPTICS_SS_SHADOW~=false and 1 or 0
        p.textures.txOptSceneDepth='dynamic::depth'
        p.values.gOptDepthNear=sim.cameraClipNear or .0035;p.values.gOptDepthFar=sim.cameraClipFar or 30000
        p.values.gOptDepthReversed=r.RAIN_GLASS_DEPTH_REVERSED and 1 or 0
        p.values.gH2SSStart=.02;p.values.gH2SSRange=r.RAIN_VISOR_OPTICS_SS_RANGE or 2
        p.values.gH2SSThickness=r.RAIN_VISOR_OPTICS_SS_THICKNESS or .15
        p.values.gH2SSNearSkip=r.RAIN_VISOR_OPTICS_SUN_NEAR_SKIP or .35
        p.values.gH2NormalOffset=r.RAIN_VISOR_LAYER_H2_SUN_OFFSET or .0015
        if not ready(self.reflSunB:updateSceneWithShader(p)) then return false end
        if not ready(self.reflSunB:mipsUpdate()) then return false end
        self.reflSunA,self.reflSunB=self.reflSunB,self.reflSunA
        self.reflSunReady=true;self.reflSunLight=localLight:clone()
    end
    function st:lensActive()
        return self.ready and self.lensReady and self.lensCov and self.pupilA and self.lensBlur and self.lensBlurDone and true or false
    end
    -- R-1' (section 215): the composite drawn AFTER V-D (additive, not blurred by the visor-layer CoC, the scene under it is
    -- never read). st:draw prepares it in the 'post' stack; the V-D call sites call this right after V-D (also when V-D is
    -- off). A composite not drawn in its own frame is dropped.
    function st:drawDeferred()
        local job=self.deferred;self.deferred=nil
        if not job or job.frame~=ac.getSim().frame then return end
        local e=job.editor
        local visible=e.targetMesh:isVisible(1)
        render.setBlendMode(render.BlendMode.BlendPremultiplied);render.setDepthMode(render.DepthMode.Off);render.setCullMode(render.CullMode.None)
        local M=d.measure or function(_,f,...) return f(...) end
        local ok,result=pcall(M,'Glass/E7/draw (after V-D)',function()
            e.targetMesh:setVisible(true,false)
            if job.transmit then   -- section 226: T(coat) / T(clear), multiply, before the additive reflection
                render.setBlendMode(render.BlendMode.BlendMultiply);render.mesh(job.transmit)
                render.setBlendMode(render.BlendMode.BlendPremultiplied)
            end
            return render.mesh(job.p) end)
        e.targetMesh:setVisible(visible,false)
        render.setBlendMode(render.BlendMode.BlendPremultiplied);render.setDepthMode(render.DepthMode.ReadOnly)
        if not ok then self.error='Optics composite (after V-D): '..tostring(result) end
        -- section 228: an async shader that never compiles returns false forever and drew NOTHING without a word (the
        -- R-3 t13 register clash). Report it after ~2 s of consecutive misses.
        if ok and result==false then
            self.compositeMisses=(self.compositeMisses or 0)+1
            if self.compositeMisses==120 then
                self.error='Optics composite shader not ready for 120 frames (compile failure? see CSP log)'
                ac.log('RealVisor: '..self.error)
            end
        elseif ok then self.compositeMisses=0 end
    end
    -- H1 / C1 (TRAIL_REVIEW3 section 114): direct-view bake of the interior (first hit from the eye + opening SH / AO),
    -- change-only like the reflection bake: 2 trace steps + 32 SH + 8 AO, after the reflection bake is complete.
    function st:updateFillBake(pose)
        if r.RAIN_VISOR_LAYER_H1_FILL==false then return end
        local widen=r.RAIN_VISOR_LAYER_H1_WIDEN or 1.6
        local range=r.RAIN_VISOR_LAYER_H1_RANGE or .4
        if self.fillWiden~=widen or self.fillRange~=range then   -- C1b / C1d: rebake on change
            self.fillWiden=widen;self.fillRange=range;self.fillStep=0;self.fillReady=false
        end
        if self.fillReady then return end
        local s=self.fillStep or 0
        if s<2 then
            local name=s==0 and 'dirHit' or 'dirSurface'
            self[name]=self[name] or canvas(self.w,self.h,1,s==0 and render.TextureFormat.R32G32B32A32.Float or nil)
            self.directParams=self.directParams or {}
            local p=self.directParams[s+1]
            if not p then
                p={async=true,blendMode=render.BlendMode.Opaque,textures={},values={},
                    -- section 184: primary rays cull the face / balaclava back faces (the eye is inside the head)
                    shader='#define OPT_DIRECT_PASS '..s..'\n#define OPT_PRIMARY_CULL 1\n'..shader('visorOpticsTrace')..'\n'..shader('visorOpticsDirect')}
                self.directParams[s+1]=p
            end
            bindScene(p,pose)
            p.values.gOptBakeProjectionInverse=self.projection:inverse()
            p.values.gOptBakeViewInverse=self.view:inverse()
            p.values.gOptBakePoseInverse=self.bakePose:inverse()
            p.values.gOptEyeLocal=self.eyeLocal
            p.values.gFillWiden=self.fillWiden or 1.6
            p.values.gFillRange=r.RAIN_VISOR_LAYER_H1_RANGE or .4
            if not ready(self[name]:updateSceneWithShader(p)) then return false end
            self.fillStep=s+1
            if self.fillStep==2 then
                for _,k in ipairs({'shDA','shDB','aoDA','aoDB'}) do self[k]=self[k] or canvas(self.w,self.h,1) end
                self.shDA:clear(rgbm(0,0,0,0));self.aoDA:clear(rgbm(0,0,0,0))
            end
            self.status='H1 interior bake: direct hits '..self.fillStep..'/2'
            return
        end
        if s<42 then
            local sample=s-2;local ao=sample>=32;local index=ao and sample-32 or sample
            local a,b=ao and self.aoDA or self.shDA,ao and self.aoDB or self.shDB
            local p=self.fillVisParams
            if not p then
                p={async=true,blendMode=render.BlendMode.Opaque,textures={},values={},
                    shader=shader('visorOpticsTrace')..'\n'..shader('visorOpticsVisibility')}
                self.fillVisParams=p
            end
            bindScene(p,pose)
            p.textures.txOptBandDiffuse=d.folder..'/texture/GLASS/FX/ext_txBand.png'
            p.textures.txOptPrevious=a;p.textures.txOptHit=self.dirHit;p.textures.txOptSurface=self.dirSurface
            p.values.gOptSample=index;p.values.gOptVisibilityPass=ao and 1 or 0
            p.values.gOptRange=math.max(r.RAIN_VISOR_OPTICS_TRACE_RANGE or .12,self.fillRange or .4)   -- C1d: the whole helmet occludes
            if not ready(b:updateSceneWithShader(p)) then return false end
            if ao then self.aoDA,self.aoDB=b,a else self.shDA,self.shDB=b,a end
            self.fillStep=s+1;self.status=string.format('H1 interior bake %d/42 (SH 32, AO 8)',self.fillStep)
            return
        end
        self.fillReady=true
    end
    local FILL_IDS={1,2,3,4,5}
    -- H2b (TRAIL_REVIEW3 section 126). meanLum = mean of the stored txDiffuse (E1_GEOMETRY copies; section 120 measurement):
    -- the texture only modulates the albedo relative to its own mean. scale = fibre tiles per UV unit (fabric 1 UV = 731 mm
    -- -> 18 = 41 mm tile, 0.04 mm / texel at 1024^2 (v2, section 127); balaclava 1 UV = 851 mm -> 21 = same texel size).
    local H2B={[3]={key='FABRIC',albedo=.035,meanLum=.247,scale=18},[5]={key='BALAKLAVA',albedo=.045,meanLum=.414,scale=21}}
    -- H2a SUN (TRAIL_REVIEW3 section 122). The engine sun on the housing is unshadowed by the helmet at the scale that
    -- matters (cascade texels are centimetres); our fill pass draws the sun instead, with a per-frame BVH shadow ray per
    -- direct-bake texel (visorOpticsSunVis.hlsl). Native ksDiffuse / ksSpecular / sunSpecular of the fill meshes are set
    -- to 0 at runtime only (authored values untouched, restored when off / rebaking); ksAmbient stays as the residual
    -- multi-bounce floor.
    local NATIVE_SUN_KEYS={'ksDiffuse','ksSpecular','sunSpecular','ksAmbient'}   -- ksAmbient: section 236 keep factor
    local function h2Active()
        return r.RAIN_VISOR_LAYER_H2_SUN~=false and r.RAIN_VISOR_LAYER_H1_FILL~=false   -- 276: not tied to the optics switch
    end
    -- section 128: the authored value of a runtime-zeroed native term (nil when H2 does not hold it). The material editor's
    -- "Reload from material" reads the LIVE material; without this it read the runtime 0 and "Apply & save" wrote it to
    -- settings_mats.ini.
    -- E-1 CSP CLOTH (TRAIL_REVIEW3 section 131): the built-in nePBR_MultiMap_Cloth (adopted build's dwrite.dll; template
    -- Material_Velvet_v2 of extension/config/cars/common/materials_interior.ini) applied at runtime to the fabric /
    -- balaclava. The engine then draws them completely (sun + engine shadows, LightingFX dynamic lights, cubemap,
    -- depth / motion vectors), so H1 / H2 skip these meshes. dumpShaderReplacements() is the backup for the A/B restore.
    local CSP_IDS={3,5}
    local cspState={}   -- [mesh name] = {ref, backup, snapshot, applied, shader}
    local CSP_DETAIL={[0]='fleece (ours, fabric_fleece_pbr.dds)','carpet (CSP common/pbr_carpet.dds)','fabric (CSP common/pbr_fabric.dds)'}
    local function cspActive(name) return cspState[name]~=nil end
    -- section 175: per-mesh texture keys. The fabric keeps the CSP_* keys; the balaclava is a separate material (the
    -- authored knit texture is kept, only the cloth shading / fuzz is added) with its own BALA_* set. Lighting keys
    -- (H1 / H2a / E-A0 / E-A1 / E-A2) stay common.
    local MESH_KEY={BODY_FABRIC_TRACE='CSP_',DRIVER_BALAKLAVA='BALA_'}
    local function mk(name,key,def)
        local v=r['RAIN_VISOR_LAYER_'..(MESH_KEY[name] or 'CSP_')..key]
        if v==nil then return def end
        return v
    end
    local function cspMeshWanted(id)
        if id==3 then return r.RAIN_VISOR_LAYER_CSP_CLOTH==true end
        return r.RAIN_VISOR_LAYER_CSP_BALAKLAVA==true
    end
    function st:authoredValue(meshName,key)
        local c=cspState[meshName]
        if c and c.snapshot[key]~=nil then return c.snapshot[key] end
        local s=nativeSaved[meshName]
        return s and s.values[key] or nil
    end
    local function cspIni(name)
        local function f(v) return string.format('%.5g',v) end
        local detail=math.floor((mk(name,'DETAIL',0))+.5)
        local sheen=mk(name,'SHEEN',1)
        local sub=mk(name,'SUBSURFACE',0)
        local smooth=mk(name,'SMOOTHNESS',0)
        local refl=mk(name,'REFLECTANCE',.5)
        -- E-1c (section 134): input set 1 = our own inputs (flat diffuse + txDetail colour tile + PBR detail v3 + neutral
        -- maps + flat normal); the detail selector is then ignored, the sheen gets a warm fibre tint
        local inputSet=math.floor((mk(name,'INPUT',0))+.5)
        local tint=inputSet>=1 and {1,.92,.82} or {1,1,1}
        if inputSet>=1 then detail=-1 end
        local lines={
            '[SHADER_REPLACEMENT_0RV_CSP_CLOTH]','MESHES = '..name,'SHADER = nePBR_MultiMap_Cloth',
            'FILL_MISSING_TEXTURES = 1','DOUBLE_FACE_SHADOW_BIASED = 1',
            'PROP_0 = ksDiffuse, '..f(mk(name,'BRIGHTNESS',.3)),
            'PROP_1 = pbSmoothness, '..f(smooth)..', '..f(smooth),
            'PROP_2 = pbMetalness, 0, 0',
            'PROP_3 = pbReflectance, '..f(refl)..', '..f(refl),
            'PROP_4 = pbOcclusion, 0, 1',
            'PROP_5 = pbColorSource, '..f(mk(name,'COLOR_SOURCE',1)),   -- 0.1 DIFFUSE, 1 DIFFUSE_NORMALIZED
            'PROP_6 = pbOcclusionSource, 1',                                           -- LUMINANCE
            'PROP_7 = pbOcclusionMult, 1',
            'PROP_8 = pbReflectionBlurEnv, 0',
            'PROP_9 = useDetail, 1',
            'PROP_10 = pbNormalDetailInPBRFormat, 1',
            'PROP_11 = pbNormalDetailPBROccludedColor, 0, 0, 0, 0',
            'PROP_12 = pbNormalDetailPBRMults, 0.5, 1, 1',
            'PROP_13 = detailNormalBlend, '..f(-(mk(name,'DETAIL_INTENSITY',1))),
            'PROP_14 = detailUVMultiplier, '..f(mk(name,'DETAIL_SCALE',18)),
            'PROP_15 = pbClothSheenColor, '..f(sheen*tint[1])..', '..f(sheen*tint[2])..', '..f(sheen*tint[3]),
            'PROP_16 = pbClothSubsurfaceColor, '..f(sub)..', '..f(sub*.8)..', '..f(sub*.7),
            'PROP_17 = pbBlurColors, 0','PROP_18 = pbRoughnessEXP, 1','PROP_19 = ksAlphaRef, 0'}
        if detail==1 then lines[#lines+1]='RESOURCE_0 = txNormalDetail';lines[#lines+1]='RESOURCE_FILE_0 = common/pbr_carpet.dds'
        elseif detail==2 then lines[#lines+1]='RESOURCE_0 = txNormalDetail';lines[#lines+1]='RESOURCE_FILE_0 = common/pbr_fabric.dds' end
        -- E-1b (section 132): base-texture overrides (setMaterialTexture after the replacement), listed as INI comments so a
        -- change re-applies
        lines[#lines+1]='; clean normal '..tostring(mk(name,'CLEAN_NORMAL')~=false)
            ..', neutral maps '..tostring(mk(name,'NEUTRAL_MAPS')~=false)
            ..', flat albedo '..f(mk(name,'FLAT_ALBEDO',0))
            ..', input set '..inputSet..', input albedo '..f(mk(name,'INPUT_ALBEDO',.125))
            ..', diffuse alpha '..f(mk(name,'DIFFUSE_ALPHA',0))
        return table.concat(lines,'\n'),detail,inputSet
    end
    -- D-N0 (TRAIL_REVIEW3 section 137): engine (YEBIS) depth of field on the cockpit view, as a no-shader test of the
    function st:restoreAllCsp()
        for _,id in ipairs(CSP_IDS) do self:restoreCspCloth(names[id]) end
    end
    -- section 160: E-1 off kept the cloth look in game (user, 2026-12-03). The dump backup is "not all properties ... some
    -- textures as temporary IDs" (SDK), so the restore is now checked: backup -> authored shader if it did not come back ->
    -- authored texture files -> authored editor values, then the shader name is read back and reported (cspRestore)
    local CSP_SLOTS={'txDiffuse','txNormal','txMaps','txDetail','txNormalDetail'}
    function st:restoreCspCloth(name)
        local c=cspState[name];if not c then return end
        local ref=c.ref
        local steps={}
        -- section 161: the checked restore of section 160 brought the shader back but left our flat txDiffuse (fabric went
        -- black): the authored KN5 textures cannot be re-set by file name. BODY_FABRIC_CULL shares the authored material
        -- mtBODY_FABRIC and was never replaced (a per-mesh replacement forks the material), so the fabric simply takes that
        -- material back -- shared again, exactly as before E-1
        local donorE=c.donor and d.editor(c.donor);local donor=donorE and donorE.targetMesh
        if donor and #donor==1 then
            local okM,dm=pcall(function() return donor:materialName() end)
            local okDS,ds=pcall(function() return donor:shaderName() end)
            if okDS and ds=='nePBR_MultiMap_Cloth' then
                steps[#steps+1]='donor '..c.donor..' already cloth (reload the car)'
            elseif okM and dm==c.origMaterial and pcall(function() ref:assignMaterialFrom(donor) end) then
                local okN,now=pcall(function() return ref:shaderName() end)
                self.cspRestore=self.cspRestore or {}
                self.cspRestore[name]='restored '..tostring(okN and now)..' (material '..tostring(dm)..' from '..c.donor..')'
                cspState[name]=nil
                return
            end
            steps[#steps+1]='donor '..c.donor..' unusable ('..tostring(dm)..')'
        end
        if c.backup and #c.backup>0 then
            local ok,err=pcall(function() ref:applyShaderReplacements(c.backup) end)
            steps[#steps+1]=ok and ('backup '..#c.backup..' ch') or ('backup error '..tostring(err))
        else steps[#steps+1]='backup empty' end
        local function shaderNow() local ok,v=pcall(function() return ref:shaderName() end);return ok and v or '?' end
        if c.origShader and shaderNow()~=c.origShader then
            local ok=pcall(function() ref:applyShaderReplacements('[SHADER_REPLACEMENT_0RV_CSP_RESTORE]\nMESHES = '..name
                ..'\nSHADER = '..c.origShader) end)
            steps[#steps+1]=ok and 'shader forced' or 'shader force error'
        end
        local nTex=0
        for slot,file in pairs(c.origTex or {}) do
            if pcall(function() ref:setMaterialTexture(slot,file) end) then nTex=nTex+1 end
        end
        local nVal=0
        for key,value in pairs(c.snapshot or {}) do
            if pcall(function() ref:setMaterialProperty(key,value) end) then nVal=nVal+1 end
        end
        steps[#steps+1]=nTex..' tex / '..nVal..' values'
        local now=shaderNow()
        local okShader=c.origShader==nil or now==c.origShader
        self.cspRestore=self.cspRestore or {}
        self.cspRestore[name]=(okShader and 'restored ' or 'RESTORE FAILED ')..now..' (authored '..tostring(c.origShader)..'; '
            ..table.concat(steps,', ')..')'
        cspState[name]=nil
    end
    function st:updateCspCloth()
        local now=os.clock()
        for _,id in ipairs(CSP_IDS) do
            local name=names[id];local e=d.editor(name);local ref=e and e.targetMesh
            local c=cspState[name]
            if c and (not ref or #ref~=1 or not rawequal(c.ref,ref)) then cspState[name]=nil;c=nil end   -- model reloaded
            -- section 135: the balaclava is a separate material -- left out unless asked for (CSP_BALAKLAVA); an earlier
            -- in-session replacement on it is restored by the branch below
            if cspMeshWanted(id) and ref and #ref==1 and e.visible~=false then
                if not c then
                    -- give the material back its authored native terms first (H2a holds them at 0): the backup and the
                    -- editor snapshot must be the authored state
                    local s=nativeSaved[name]
                    if s then
                        for key,value in pairs(s.values) do pcall(function() s.ref:setMaterialProperty(key,value) end) end
                        nativeSaved[name]=nil
                    end
                    local snapshot={}
                    for key,entry in pairs(e.values or {}) do
                        if type(entry)=='table' and type(entry.value)=='number' then snapshot[key]=entry.value end
                    end
                    -- section 162: a second ON after a section-161 restore replaced the material TRACE shared with
                    -- BODY_FABRIC_CULL (no fork), so the next OFF copied the cloth back from CULL. Give TRACE its own copy
                    -- first; CULL keeps the authored material as the restore donor
                    pcall(function() ref:ensureUniqueMaterials() end)
                    local okB,backup=pcall(function() return ref:dumpShaderReplacements() end)
                    local okN,origShader=pcall(function() return ref:shaderName() end)
                    local origTex={}
                    for _,slot in ipairs(CSP_SLOTS) do
                        local okT,det=pcall(function() return ref:getTextureSlotDetails(slot) end)
                        if okT and type(det)=='table' and type(det.filename)=='string' and #det.filename>0 then
                            origTex[slot]=det.filename
                        end
                    end
                    local okMN,origMaterial=pcall(function() return ref:materialName() end)
                    c={ref=ref,backup=okB and backup or nil,snapshot=snapshot,origTex=origTex,
                        origMaterial=okMN and origMaterial or nil,donor=id==3 and 'BODY_FABRIC_CULL' or nil,
                        origShader=okN and origShader~='nePBR_MultiMap_Cloth' and origShader or nil};cspState[name]=c
                    if not okB then self.cspError='CSP cloth backup '..name..': '..tostring(backup) end
                    -- section 160: keep the dump for inspection (app folder in the game install, not the repo)
                    if okB and type(backup)=='string' then
                        pcall(function() io.save(d.folder..'/e1_backup_'..name..'.ini',backup
                            ..'\n; shaderName '..tostring(origShader)..'\n; textures '..stringify(origTex)) end)
                    end
                    if self.cspRestore then self.cspRestore[name]=nil end
                end
                local ini,detail,inputSet=cspIni(name)
                -- re-apply when the settings change, or when something (material editor apply) put other values back
                local recheck=now-(c.checkT or -1e9)>.5
                local drift=false
                if recheck then
                    c.checkT=now
                    local okS,shaderName=pcall(function() return ref:shaderName() end)
                    c.shader=okS and shaderName or '?'
                    local okD,kd=pcall(getProp,ref,'ksDiffuse')
                    drift=c.shader~='nePBR_MultiMap_Cloth' or (okD and type(kd)=='number'
                        and math.abs(kd-(mk(name,'BRIGHTNESS',.3)))>1e-4)
                end
                if c.applied~=ini or drift then
                    local ok,err=pcall(function()
                        -- section 133: start every re-apply from the backup, so a texture override that was switched off
                        -- (flat albedo back to 0, clean normal / neutral maps unchecked) gets its authored texture back --
                        -- setMaterialTexture replaced it and the shader replacement alone does not restore it
                        if c.applied and c.backup and #c.backup>0 then ref:applyShaderReplacements(c.backup) end
                        ref:applyShaderReplacements(ini)
                        if detail==0 then ref:setMaterialTexture('txNormalDetail',d.folder..'/texture/GLASS/FX/fabric_fleece_pbr.dds') end
                        -- E-1b (section 132): the authored base textures dominated the CSP shader in game -- txNormal is the
                        -- projection-baked map (radial streak discs), txMaps (alcantara_v1, B mean 0.012) scales the PBR
                        -- reflectance (B) to ~1 % and so kills the cloth sheen, txDiffuse carries the low-frequency mottle
                        if mk(name,'CLEAN_NORMAL')~=false then ref:setMaterialTexture('txNormal',rgbm(.5,.5,1,1)) end
                        if mk(name,'NEUTRAL_MAPS')~=false then ref:setMaterialTexture('txMaps',rgbm(1,1,1,1)) end
                        local flat=mk(name,'FLAT_ALBEDO',0)
                        if flat>0 then ref:setMaterialTexture('txDiffuse',rgbm(flat,flat*.98,flat*.95,1)) end
                        if inputSet>=1 then
                            -- E-1c (section 134): our own inputs, all tiled by detailUVMultiplier (independent of the KN5 UV
                            -- atlas). Diffuse alpha is exposed: AC-family detail shaders use txDiffuse alpha as the detail mask
                            -- (alpha 1 = no detail); unverified for nePBR, hence the slider.
                            local fx=d.folder..'/texture/GLASS/FX/'
                            local a=mk(name,'INPUT_ALBEDO',.125)
                            ref:setMaterialTexture('txDiffuse',rgbm(a,a*.98,a*.95,mk(name,'DIFFUSE_ALPHA',0)))
                            ref:setMaterialTexture('txDetail',fx..(inputSet==2 and 'fabric_fleece_detail_v4.dds' or 'fabric_fleece_detail.dds'))
                            ref:setMaterialTexture('txNormalDetail',fx..(inputSet==2 and 'fabric_fleece_pbr_v4.dds' or 'fabric_fleece_pbr_v3.dds'))
                            ref:setMaterialTexture('txNormal',rgbm(.5,.5,1,1))
                            ref:setMaterialTexture('txMaps',rgbm(1,1,1,1))
                        end
                    end)
                    c.applied=ini;c.checkT=nil
                    self.cspError=not ok and ('CSP cloth apply '..name..': '..tostring(err)) or nil
                end
            elseif c then
                self:restoreCspCloth(name)
            end
        end
        local parts={}
        for _,id in ipairs(CSP_IDS) do
            local c=cspState[names[id]]
            parts[#parts+1]=names[id]..' '..(c and (c.shader or 'applying')
                or (self.cspRestore and self.cspRestore[names[id]]) or 'native')
        end
        self.cspStatus='E-1 CSP cloth: '..table.concat(parts,' | ')..(self.cspError and (' | '..self.cspError) or '')
    end
    -- 280: per-pass switch while H2a holds the native terms: authored=true -> authored values (car mirrors, no fill pass
    -- there), false -> the values applyNativeSun set. Only writes when the state flips.
    function st:nativeSunPass(authored)
        if not self.nativeSunOff then self.nativeSunPassAuthored=nil;return end
        if self.nativeSunPassAuthored==authored or (not authored and self.nativeSunPassAuthored==nil) then return end
        for _,s in pairs(nativeSaved) do
            for key,value in pairs(s.values) do
                local v=authored and value or (s.set and s.set[key])
                if v then pcall(function() s.ref:setMaterialProperty(key,v) end) end
            end
        end
        self.nativeSunPassAuthored=authored
    end
    function st:restoreNativeSun()
        for name,s in pairs(nativeSaved) do
            for key,value in pairs(s.values) do pcall(function() s.ref:setMaterialProperty(key,value) end) end
            nativeSaved[name]=nil
        end
        self.nativeSunOff=false
    end
    -- section 234: night handover. Zeroing ksDiffuse also kills the engine's DYNAMIC lights on these meshes (LightingFX:
    -- track / car lights use ksDiffuse too), and our fill pass cannot draw them -> after the bake the housing went black at
    -- night. Share of the sun drawn by us = smoothstep of the sun luminance; the native terms keep (1 - share) of their
    -- authored value (all lights, incl. the weak night sun / moon), our sun term is scaled by share: day = ours, night = engine.
    function st:sunShare()
        if r.RAIN_VISOR_LAYER_H2_NIGHT_HANDOVER==false then return 1,0 end
        local c=ac.getSim().lightColor
        local lum=.2126*c.r+.7152*c.g+.0722*c.b
        local lo=r.RAIN_VISOR_LAYER_H2_NIGHT_LUM_LO or .05
        local hi=math.max(r.RAIN_VISOR_LAYER_H2_NIGHT_LUM_HI or .5,lo+1e-3)
        local t=math.max(0,math.min(1,(lum-lo)/(hi-lo)))
        return math.floor((t*t*(3-2*t))*50+.5)/50,lum   -- quantized: fewer material writes
    end
    function st:applyNativeSun()
        local now=os.clock()
        if self.nativeSunOff and now-(self.nativeSunCheck or -1e9)<.5 then return end
        self.nativeSunCheck=now
        local share,lum=self:sunShare();self.sunShareValue=share;self.sunLum=lum
        local keep=1-share
        -- section 236: the engine ambient (txD x ksAmbient x ambient colour) knows neither the shell nor the opening -> the
        -- interior stays uniformly lit under a bright night ambient. Keep factor (A/B; H1 fill = the occluded replacement).
        local ambKeep=math.max(0,r.RAIN_VISOR_LAYER_H2_AMBIENT_KEEP or 1)
        for _,id in ipairs(FILL_IDS) do
            local name=names[id];local e=d.editor(name)
            local ref=e and e.targetMesh
            if ref and #ref==1 and not cspActive(name) then   -- section 131: E-1 meshes are drawn by the CSP shader
                local s=nativeSaved[name]
                if s and not rawequal(s.ref,ref) then   -- model reloaded: the old reference is gone
                    nativeSaved[name]=nil;s=nil
                end
                if not s then s={ref=ref,values={},set={}};nativeSaved[name]=s end
                s.set=s.set or {}
                for _,key in ipairs(NATIVE_SUN_KEYS) do
                    local ok,current=pcall(getProp,ref,key)
                    if ok and type(current)=='number' then
                        -- first time, or the material editor re-applied its value (differs from what we set): authored
                        if s.values[key]==nil or (s.set[key]~=nil and math.abs(current-s.set[key])>1e-5) then
                            local authored=e.values and e.values[key] and type(e.values[key].value)=='number' and e.values[key].value
                            s.values[key]=authored or current
                        end
                        local target=s.values[key]*(key=='ksAmbient' and ambKeep or keep)   -- section 234 / 236
                        if math.abs(current-target)>1e-5 then pcall(function() ref:setMaterialProperty(key,target) end) end
                        s.set[key]=target
                    end
                end
            end
        end
        self.nativeSunOff=true
    end
    -- 278: the H2a sun exists only for what the BAKE EYE sees (direct bake from the canonical eye). The engine sun of the
    -- fill meshes is zeroed while it runs, so a camera elsewhere but still within EYE_INSIDE_M of the visor (free /
    -- F5 camera at the face, the eye-outside gate does not trip) saw every surface the eye cannot see -- the outer face,
    -- balaclava front, housing behind other parts -- with no sun at all: a hard 'shadow' over the opening that hardly
    -- moved with the sun and went away with GLASS_INT_FX hidden (optics idle -> engine sun). The camera must be within
    -- H2_EYE_MAX_M of the bake eye (helmet space); otherwise the engine sun stays on.
    function st:h2EyeOK()
        if not self.eyeLocal then return false end
        local pose=d.pose();if not pose then return false end
        local cam=pose:inverse():transformPoint(ac.getSim().cameraPosition)
        self.h2EyeDist=(cam-self.eyeLocal):length()
        return self.h2EyeDist<=(r.RAIN_VISOR_LAYER_H2_EYE_MAX_M or .08)
    end
    function st:updateSunVis()
        local sim=ac.getSim()
        -- only while the fill pass is actually drawing (glass 'pre' stack ran in the last frames): otherwise the engine
        -- sun would be off with nothing replacing it
        local drawing=self.fillDrawFrame and sim.frame-self.fillDrawFrame<=3
        local want=h2Active() and self.ready and self.fillReady and self.dirHit and self.dirSurface and drawing
        local eyeOK=want and self:h2EyeOK()
        self.h2EyeOn=eyeOK
        if not eyeOK then
            if self.nativeSunOff then self:restoreNativeSun() end
            self.sunVisStatus=not h2Active() and 'H2 sun off (engine sun on)'
                or not want and 'H2 sun: waiting for the interior bake (engine sun on)'
                or string.format('H2 sun: camera %.0f mm from the bake eye (> %.0f mm): engine sun on (section 278)',
                    (self.h2EyeDist or 0)*1000,(r.RAIN_VISOR_LAYER_H2_EYE_MAX_M or .08)*1000)
            return
        end
        local pose=d.pose();if not pose then return end
        local light=(-sim.lightDirection):normalize()
        local localLight=pose:inverse():transformVector(light):normalize()
        local resetCos=math.cos(math.rad(r.RAIN_VISOR_LAYER_H2_SUN_RESET_DEG or 3))
        local reset=not self.sunVisReady or not self.sunVisLight or self.sunVisLight:dot(localLight)<resetCos
        local interval=math.max(1,math.floor((r.RAIN_VISOR_LAYER_H2_SUN_INTERVAL or 1)+.5))
        if not reset and sim.frame-(self.sunVisFrame or -1e9)<interval then return end
        -- H2a-1 (section 123): reduced buffer (game: 2.7 ms at the full 2036x1146 bake)
        local scale=math.max(.05,math.min(1,r.RAIN_VISOR_LAYER_H2_SUN_SCALE or .25))
        local sw,sh=math.max(16,math.floor(self.w*scale+.5)),math.max(16,math.floor(self.h*scale+.5))
        if self.sunVisA and (self.sunVisW~=sw or self.sunVisH~=sh) then
            self.sunVisA:dispose();self.sunVisB:dispose();self.sunVisA=nil;self.sunVisB=nil;self.sunVisReady=false;reset=true
        end
        if not self.sunVisA then
            self.sunVisA=canvas(sw,sh,1);self.sunVisB=canvas(sw,sh,1);self.sunVisW=sw;self.sunVisH=sh
        end
        if not self.sunVisReady then self.sunVisA:clear(rgbm(0,0,0,0)) end
        local p=self.sunVisParams
        if not p then
            p={async=true,blendMode=render.BlendMode.Opaque,textures={},values={},
                shader=shader('visorOpticsTrace')..'\n'..shader('visorOpticsSunVis')}
            self.sunVisParams=p
        end
        bindScene(p,pose)
        p.textures.txOptBandDiffuse=d.folder..'/texture/GLASS/FX/ext_txBand.png'
        p.textures.txFillHit=self.dirHit;p.textures.txFillSurface=self.dirSurface;p.textures.txH2Previous=self.sunVisA
        p.values.gOptRange=math.max(r.RAIN_VISOR_OPTICS_TRACE_RANGE or .12,self.fillRange or .4)
        -- section 125: a sun ray only needs to cross the helmet (the BVH holds nothing else); 1.5 m walked empty boxes
        p.values.gH2Range=r.RAIN_VISOR_LAYER_H2_SUN_RANGE or .4
        p.values.gH2LightWorld=light
        p.values.gH2SunUp=light.y>-.02 and 1 or 0
        p.values.gH2Frame=sim.frame%4096
        p.values.gH2SoftRadius=math.tan(math.rad(r.RAIN_VISOR_LAYER_H2_SUN_SOFT_DEG or 1.5))
        p.values.gH2Blend=reset and 1 or (r.RAIN_VISOR_LAYER_H2_SUN_BLEND or .35)
        p.values.gH2Jitter=reset and 0 or 1   -- section 123: a reset frame is one stable hard sample, not one noisy soft one
        -- section 124: current camera frustum -> bake texels off screen keep their history (no ray)
        local look=sim.cameraLook:clone():normalize();local up=sim.cameraUp:clone():normalize()
        local side=up:clone():cross(look):normalize()
        local tanY=math.tan(math.rad(sim.cameraFOV)*.5)
        p.values.gH2CamPos=sim.cameraPosition;p.values.gH2CamLook=look;p.values.gH2CamUp=up;p.values.gH2CamSide=side
        p.values.gH2TanY=tanY;p.values.gH2TanX=tanY*d.width()/math.max(d.height(),1)
        p.values.gH2NormalOffset=r.RAIN_VISOR_LAYER_H2_SUN_OFFSET or .0015
        if not ready(self.sunVisB:updateSceneWithShader(p)) then return false end
        self.sunVisA,self.sunVisB=self.sunVisB,self.sunVisA
        self.sunVisReady=true;self.sunVisFrame=sim.frame;self.sunVisLight=localLight:clone()
        self.sunVisCam=pose:inverse():transformPoint(sim.cameraPosition)   -- section 182: camera in helmet space
        if reset then self.sunVisResets=(self.sunVisResets or 0)+1 end
        if r.RAIN_VISOR_LAYER_H2_NATIVE_SUN_OFF~=false then self:applyNativeSun()
        elseif self.nativeSunOff then self:restoreNativeSun() end
        -- section 180: the sun in HELMET space (what the BVH sees) -- two setups give the same helmet result only if this matches
        self.sunVisStatus=string.format('H2 sun: BVH visibility %dx%d (bake %dx%d), every %d frame(s), resets %d | engine sun %s | sun in helmet space (%.2f, %.2f, %.2f), world elevation %.1f deg',
            sw,sh,self.w,self.h,interval,self.sunVisResets or 0,self.nativeSunOff and 'OFF (ours)' or 'ON (A/B: double sun)',
            localLight.x,localLight.y,localLight.z,math.deg(math.asin(math.max(-1,math.min(1,light.y)))))
    end
    -- H1 OPENING FILL draw (TRAIL_REVIEW3 section 114): the native housing meshes again, ADDITIVE, with only the opening
    -- light the engine's uniform ambient cannot know (visorHousingFill.hlsl). Called from the glass 'pre' stack.
    -- N-1 NIGHT OCCLUSION (section 239): native housing colour x opening visibility at night (multiply, before the fill).
    -- Night weight from the sun luminance (same LO / HI as the section 234 handover, independent of its toggle).
    function st:nightWeight()
        local c=ac.getSim().lightColor
        local lum=.2126*c.r+.7152*c.g+.0722*c.b
        local lo=r.RAIN_VISOR_LAYER_H2_NIGHT_LUM_LO or .05
        local hi=math.max(r.RAIN_VISOR_LAYER_H2_NIGHT_LUM_HI or .5,lo+1e-3)
        local t=math.max(0,math.min(1,(lum-lo)/(hi-lo)))
        return 1-t*t*(3-2*t)
    end
    function st:drawNightOcclusion(sim,pose,inverse,target)
        self.nightDraws=0
        local debug=r.RAIN_VISOR_LAYER_NIGHT_OCC_DEBUG==true
        local w=self:nightWeight()*math.max(0,r.RAIN_VISOR_LAYER_NIGHT_OCC or 1)
        self.nightWeightValue=w
        if r.RAIN_VISOR_LAYER_NIGHT_OCC_ON==false or (w<.005 and not debug) then return end
        self.nightParams=self.nightParams or {}
        for _,id in ipairs(FILL_IDS) do
            local e=d.editor(names[id])
            if e and e.targetMesh and #e.targetMesh==1 and e.visible~=false then   -- E-1 cloth meshes included
                local ref=e.targetMesh
                local p=self.nightParams[id]
                if not p then
                    p={async=true,transform='original',mesh=ref,shader=shader('visorHousingOcclusion'),textures={},values={}}
                    self.nightParams[id]=p
                end
                p.mesh=ref
                p.textures.txFillHit=self.dirHit;p.textures.txFillSurface=self.dirSurface;p.textures.txFillAO=self.aoDA
                local v=p.values
                v.gOptEye=sim.cameraPosition;v.gOptPose=pose;v.gOptPoseInverse=inverse
                v.gOptBakePose=self.bakePose;v.gOptBakeEye=self.bakeEye;v.gOptBakeView=self.view;v.gOptBakeProjection=self.projection
                v.gOptBakeScale=target.x/(self.w or 512);v.gFillWiden=self.fillWiden or 1.6;v.gFillID=id
                v.gNightWeight=math.min(w,1);v.gNightRef=r.RAIN_VISOR_LAYER_NIGHT_OCC_REF or .5
                v.gNightFloor=r.RAIN_VISOR_LAYER_NIGHT_OCC_FLOOR or .1;v.gNightDebug=debug and 1 or 0
                render.setBlendMode(debug and render.BlendMode.Opaque or render.BlendMode.BlendMultiply)
                render.setDepthMode(render.DepthMode.ReadOnlyLessEqual);render.setCullMode(render.CullMode.None)
                local visible=ref:isVisible(1)
                local ok,result=pcall(function() ref:setVisible(true,false);return render.mesh(p) end)
                ref:setVisible(visible,false)
                if not ok then error(result) end
                if result~=false then self.nightDraws=self.nightDraws+1 end
            end
        end
    end
    function st:drawFill()
        if r.RAIN_VISOR_LAYER_H1_FILL==false or not self.fillReady or not self.ready then return end
        local sim=ac.getSim();local pose=d.pose();if not pose then return end
        local inverse=pose:inverse();local target=render.getRenderTargetSize()
        local okN,errN=pcall(self.drawNightOcclusion,self,sim,pose,inverse,target)
        self.nightError=not okN and tostring(errN) or nil
        local debug=math.floor((r.RAIN_VISOR_LAYER_H1_DEBUG or 0)+.5)
        self.fillParams=self.fillParams or {}
        self.fillDraws=0
        -- section 237 (SS-1): half-res copy of the current frame for the screen-space gloss (A = far mask)
        local ssOn=r.RAIN_VISOR_LAYER_SS_GLOSS~=false
        local ssReady=false
        if ssOn then
            local w,h=math.max(1,math.floor(target.x/2)),math.max(1,math.floor(target.y/2))
            if not self.ssScene or self.ssW~=w or self.ssH~=h then
                if self.ssScene then self.ssScene:dispose() end
                self.ssScene=canvas(w,h,7);self.ssScene:setName('H1 screen-space gloss source (section 237)');self.ssW,self.ssH=w,h
            end
            local near=math.max(sim.cameraClipNear or .05,.001)
            local ok,res=pcall(function()
                local done=self.ssScene:updateSceneWithShader({async=true,blendMode=render.BlendMode.Opaque,
                    textures={txInput='dynamic::hdr',txDepthIn='dynamic::depth'},
                    values={gNear=near,gFar=math.max(sim.cameraClipFar or 5000,near+1),
                        gReversed=r.RAIN_GLASS_DEPTH_REVERSED and 1 or 0,
                        gMinDepth=math.max(r.RAIN_VISOR_LAYER_SS_MIN_DEPTH or 1.5,.05)},shader=[[
                    float4 main(PS_IN pin) {
                        float d=txDepthIn.SampleLevel(samPointClamp,pin.Tex,0).r;
                        if(gReversed>.5)d=1-d;
                        float z=d>.99999?10000:gNear*gFar/max(gFar-d*(gFar-gNear),1e-7);
                        return float4(max(txInput.SampleLevel(samLinearClamp,pin.Tex,0).rgb,0),saturate((z-gMinDepth)/gMinDepth));
                    }]]})
                if done==false then return false end
                return self.ssScene:mipsUpdate()~=false
            end)
            ssReady=ok and res==true
            if ssReady then self.ssReadyFrame=sim.frame end   -- section 238: the reflection's gloss reads it in 'post'
            self.ssStatus=ok and (ssReady and 'ready' or 'pending') or ('error: '..tostring(res))
        end
        local side=sim.cameraUp:clone():cross(sim.cameraLook):normalize()
        local tanY=math.tan(math.rad(sim.cameraFOV)*.5)
        for _,id in ipairs(FILL_IDS) do
            local e=d.editor(names[id])
            if e and e.targetMesh and #e.targetMesh==1 and e.visible~=false and not cspActive(names[id]) then   -- section 131
                local ref=e.targetMesh;local material=materials[files[id]]
                local p=self.fillParams[id]
                if not p then
                    p={async=true,transform='original',mesh=ref,shader=shader('visorHousingFill'),textures={},values={}}
                    self.fillParams[id]=p
                end
                p.mesh=ref
                p.textures.txFillHit=self.dirHit;p.textures.txFillSurface=self.dirSurface
                p.textures.txFillSH=self.shDA;p.textures.txFillAO=self.aoDA
                p.textures.txFillDiffuse=root..((material and material.txDiffuse) or 'neutral_normal.png')
                -- section 191 (R1): the band's own normal map (same file as the KN5 BODY_GLASSLINE_2K_txNormal)
                local bandNM=id==2 and (r.RAIN_VISOR_LAYER_BAND_NM or 1.0) or 0
                p.textures.txFillNormal=bandNM>0 and (root..'rubber_txNormal.dds') or false
                local v=p.values
                v.gOptEye=sim.cameraPosition;v.gOptPose=pose;v.gOptPoseInverse=inverse
                v.gOptBakePose=self.bakePose;v.gOptBakeEye=self.bakeEye;v.gOptBakeView=self.view;v.gOptBakeProjection=self.projection
                v.gOptBakeScale=target.x/(self.w or 512)
                v.gFillID=id
                v.gFillKd=math.max(property(ref,'ksDiffuse',.4),0)
                v.gFillKs=math.max(property(ref,'ksSpecular',0),0)
                local exponent=math.max(property(ref,'ksSpecularEXP',16),0)
                v.gFillSpecMip=math.min(math.max(math.sqrt(2/(exponent+2))*7,0),7)
                local bandMip=r.RAIN_VISOR_LAYER_BAND_GLOSS_MIP or -1
                if id==2 and bandMip>=0 then v.gFillSpecMip=bandMip end   -- section 191: band gloss sharpness override
                v.gFillNM=bandNM;v.gFillNMFlipY=(r.RAIN_VISOR_LAYER_BAND_NM_FLIP_Y==true) and 1 or 0
                -- section 192 (R1b): black rubber (Lambert + GGX) in the band's H2a sun instead of the native ksPerPixelNM terms
                v.gBandMat=(id==2 and r.RAIN_VISOR_LAYER_BAND_MAT~=false) and 1 or 0
                v.gBandAlbedo=r.RAIN_VISOR_LAYER_BAND_ALBEDO or .045
                v.gBandRough=r.RAIN_VISOR_LAYER_BAND_ROUGH or .09
                v.gBandF0=r.RAIN_VISOR_LAYER_BAND_F0 or .04
                v.gFillGain=r.RAIN_VISOR_LAYER_H1_GAIN or 1.0
                v.gFillMip=r.RAIN_VISOR_LAYER_H1_MIP or 3.0
                -- C1e: sky gloss only on the hard surfaces (frame, rubber); fabric / face / balaclava read as matte
                -- section 189 (R0): the band (2) has its own gain for the A/B; the frame (1) keeps H1_SPEC
                v.gFillSpec=(id==2) and (r.RAIN_VISOR_LAYER_H1_SPEC_BAND or 0.22) or (id==1) and (r.RAIN_VISOR_LAYER_H1_SPEC or 1.0) or 0.0
                v.gFillVisK=r.RAIN_VISOR_LAYER_H1_VIS_K or 1.27
                v.gFillBent=r.RAIN_VISOR_LAYER_H1_BENT or 1.0
                -- section 237 (SS-1): screen-space gloss (frame + band) along R, cubemap fallback
                local ss=ssReady and v.gFillSpec>0
                p.textures.txFillScene=ss and self.ssScene or false
                v.gSSOn=ss and 1 or 0
                v.gSSSide=side;v.gSSUp=sim.cameraUp;v.gSSLook=sim.cameraLook
                v.gSSTan=tanY;v.gSSAspect=target.x/math.max(target.y,1)
                v.gSSMipBias=r.RAIN_VISOR_LAYER_SS_MIP_BIAS or 1.5
                v.gSSGain=r.RAIN_VISOR_LAYER_SS_GAIN or 1.0
                v.gSSEdge=r.RAIN_VISOR_LAYER_SS_EDGE or .08
                v.gFillDebug=debug
                v.gFillWiden=self.fillWiden or 1.6
                v.gFillGamma=r.RAIN_VISOR_LAYER_H1_GAMMA or 1.0
                -- H2a sun (section 122): authored native terms (property() returns them while the engine copy is 0)
                local sunOn=h2Active() and self.h2EyeOn and self.sunVisReady and self.sunVisA   -- 278: eye gate
                p.textures.txH2SunVis=sunOn and self.sunVisA or false
                p.textures.txH2External=(sunOn and self.sunReady and self.sunA) or false
                v.gH2SunOn=sunOn and 1 or 0
                v.gH2SunSize=vec2(self.sunVisW or 1,self.sunVisH or 1)
                -- H2b (section 126): fleece / knit model on BODY_FABRIC_TRACE (3) and DRIVER_BALAKLAVA (5)
                local fab=H2B[id]
                local h2b=fab and r.RAIN_VISOR_LAYER_H2B~=false
                v.gH2bOn=h2b and 1 or 0
                p.textures.txH2FiberA=h2b and (d.folder..'/texture/GLASS/FX/fabric_fiber_a.dds') or false
                p.textures.txH2FiberB=h2b and (d.folder..'/texture/GLASS/FX/fabric_fiber_b.dds') or false
                v.gH2bAlbedo=fab and (r['RAIN_VISOR_LAYER_H2B2_ALBEDO_'..fab.key] or fab.albedo) or 0
                v.gH2bMeanLum=fab and fab.meanLum or 1
                v.gH2bScale=fab and (r['RAIN_VISOR_LAYER_H2B2_SCALE_'..fab.key] or fab.scale) or 1
                v.gH2bContrast=r.RAIN_VISOR_LAYER_H2B2_CONTRAST or .7
                v.gH2bBump=r.RAIN_VISOR_LAYER_H2B2_BUMP or .6
                v.gH2bGlint=4.0*(r.RAIN_VISOR_LAYER_H2B2_GLINT or 1.0)   -- section 127 prototype values x the slider
                v.gH2bFuzz=1.2*(r.RAIN_VISOR_LAYER_H2B2_FUZZ or 1.0)
                v.gH2bForward=.8*(r.RAIN_VISOR_LAYER_H2B2_FORWARD or 1.0)
                -- H2a-2 (section 124): txMaps scale the native specular (CSP applyTxMaps)
                local maps=material and material.txMaps
                p.textures.txH2Maps=maps and (root..maps) or false
                v.gH2HasMaps=maps and 1 or 0
                v.gH2ExternalReady=(sunOn and self.sunReady) and 1 or 0
                local sunGain=r.RAIN_VISOR_LAYER_H2_SUN_GAIN or 1.0
                -- section 234: our sun x the share not handed back to the engine (night: the native terms carry all lights)
                local share=self.nativeSunOff and (self.sunShareValue or 1) or 1
                v.gH2Sun=rgb(sim.lightColor.r*sunGain*share,sim.lightColor.g*sunGain*share,sim.lightColor.b*sunGain*share)
                v.gH2LightW=(-sim.lightDirection):normalize()
                v.gH2Exp=exponent
                v.gH2SunSpec=math.max(property(ref,'sunSpecular',0),0)
                v.gH2SunExp=math.max(property(ref,'sunSpecularEXP',0),0)
                v.gH2SpecGain=r.RAIN_VISOR_LAYER_H2_SPEC or 1.0
                render.setBlendMode(debug>0 and render.BlendMode.Opaque or render.BlendMode.BlendAdd)
                render.setDepthMode(render.DepthMode.ReadOnlyLessEqual);render.setCullMode(render.CullMode.None)
                local visible=ref:isVisible(1)
                local ok,result=pcall(function() ref:setVisible(true,false);return render.mesh(p) end)
                ref:setVisible(visible,false)
                if not ok then error(result) end
                if result~=false then self.fillDraws=self.fillDraws+1 end
            end
        end
        if self.fillDraws>0 then self.fillDrawFrame=sim.frame end
        render.setBlendMode(render.BlendMode.BlendPremultiplied);render.setDepthMode(render.DepthMode.ReadOnly)
    end
    -- E-A0 (TRAIL_REVIEW3 section 165): the engine's own cascade-shadow visibility drawn over the housing meshes (debug,
    -- opaque). Same encoding as H1 debug 4 (R visibility / G N.L / B 1), so it compares 1:1 with the BVH capture of section
    -- 164. Independent of H1 and of E-1: it draws whatever mesh is there (CSP cloth or native).
    function st:drawEngineShadowDebug()
        local mode=math.floor((r.RAIN_VISOR_LAYER_EA_DEBUG or 0)+.5)
        if mode<=0 then return end
        self.eaParams=self.eaParams or {}
        local drawn=0
        for _,id in ipairs(FILL_IDS) do
            local e=d.editor(names[id])
            local ref=e and e.targetMesh
            if ref and #ref==1 then
                local p=self.eaParams[id]
                if not p then
                    p={async=true,transform='original',mesh=ref,shader=shader('e1EngineShadow'),textures={},values={}}
                    self.eaParams[id]=p
                end
                p.mesh=ref
                p.values.gEADebug=mode
                p.values.gEABiasMult=r.RAIN_VISOR_LAYER_EA_BIAS or 1
                p.values.gEATwoSided=r.RAIN_VISOR_LAYER_EA_TWO_SIDED==true and 1 or 0
                p.values.gEAWorldPos=math.floor((tonumber(r.RAIN_VISOR_LAYER_EA_WORLD_POS) or 1)+.5)
                render.setBlendMode(render.BlendMode.Opaque)
                render.setDepthMode(render.DepthMode.ReadOnlyLessEqual);render.setCullMode(render.CullMode.None)
                local visible=ref:isVisible(1)
                local ok,result=pcall(function() ref:setVisible(true,false);return render.mesh(p) end)
                ref:setVisible(visible,false)
                if not ok then error(result) end
                if result~=false then drawn=drawn+1 end
            end
        end
        self.eaStatus=string.format('E-A0 engine shadow debug: mode %d, %d mesh(es) drawn',mode,drawn)
        render.setBlendMode(render.BlendMode.BlendPremultiplied);render.setDepthMode(render.DepthMode.ReadOnly)
    end
    -- E-A1 (TRAIL_REVIEW3 section 169): the sun the engine shadow map takes away from the E-1 (CSP cloth) housing, added
    -- back on top of the engine's shading: sun x N.L x max(0, BVH x far occluders - engine) x cloth BRDF (e1SunFill.hlsl).
    -- L1 (TRAIL_REVIEW3 section 186): helmet bounce light. A grid of sun rays traced through the helmet BVH from outside
    -- (visorL1Scatter.hlsl): the rays that land inside through the opening x visor transmission x albedo of the receiver,
    -- averaged by the canvas mips; E-A1 reads the 1x1 mip as a uniform interior irradiance. Helmet frame (KN5 model space,
    -- section 186 measurement): x +-0.14, y -0.19..0.14, z -0.19..0.17 m -> centre (0, -0.02, -0.01), disc radius 0.3 m.
    local L1_CENTER=vec3(0,-.02,-.01)
    local L1_RADIUS,L1_DISTANCE,L1_GRID=.3,.45,64
    function st:updateL1Scatter(pose,sim)
        if r.RAIN_VISOR_LAYER_L1~=true then
            if self.l1Buf then self.l1Buf:dispose();self.l1Buf=nil end
            self.l1Status='L1: off';return false
        end
        local light=(-sim.lightDirection):normalize()
        if light.y<-.02 then self.l1Status='L1: sun below the horizon';return false end
        if not self.l1Buf then
            self.l1Mips=math.floor(math.log(L1_GRID)/math.log(2))+1
            self.l1Buf=canvas(L1_GRID,L1_GRID,self.l1Mips)
        end
        local p=self.l1Params
        if not p then
            p={async=true,blendMode=render.BlendMode.Opaque,textures={},values={},
                shader=shader('visorOpticsTrace')..'\n'..shader('visorL1Scatter')}
            self.l1Params=p
        end
        bindScene(p,pose)
        p.textures.txOptBandDiffuse=d.folder..'/texture/GLASS/FX/ext_txBand.png'
        local v=p.values
        v.gL1LightWorld=light;v.gL1CenterWorld=pose:transformPoint(L1_CENTER)
        v.gL1Radius=L1_RADIUS;v.gL1Distance=L1_DISTANCE
        -- receiver albedo by BVH id (2 rubber band, 3 fabric, 4 face / skin, 5 balaclava, 6 camera, 8 camera fabric)
        local function rho(key,def) local a=r['RAIN_VISOR_LAYER_L1_RHO_'..key] or def;return a end
        local skin=rho('FACE',.3)
        v.gL1Rho2=vec3(1,1,1)*rho('RUBBER',.04);v.gL1Rho3=vec3(1,1,1)*rho('FABRIC',.08)
        v.gL1Rho4=vec3(skin*1.35,skin*.95,skin*.75)   -- skin: warm, mean = the slider value
        v.gL1Rho5=vec3(1,1,1)*rho('BALA',.12);v.gL1Rho6=vec3(1,1,1)*.04;v.gL1Rho8=vec3(1,1,1)*rho('FABRIC',.08)
        if not ready(self.l1Buf:updateSceneWithShader(p)) then self.l1Status='L1: shader compiling';return false end
        if self.l1Buf:mipsUpdate()==false then self.l1Status='L1: mips pending';return false end
        -- E = P f / (A (1 - rho_mean f)), P = mean x disc area (square grid of side 2R)
        local f=r.RAIN_VISOR_LAYER_L1_CLOSURE or .6
        local area=r.RAIN_VISOR_LAYER_L1_AREA or .44
        local rhoMean=r.RAIN_VISOR_LAYER_L1_RHO_MEAN or .11
        self.l1Norm=(2*L1_RADIUS)^2*f/(area*math.max(1-rhoMean*f,.05))
        self.l1OpenRel=pose:transformPoint(L1_CENTER)-sim.cameraPosition
        self.l1Status=string.format('L1: drawn | %dx%d sun rays, closure %.2f, interior %.2f m2, rho mean %.2f -> E = %.3f x mean',
            L1_GRID,L1_GRID,f,area,rhoMean,self.l1Norm)
        return true
    end
    -- Needs the H1 interior bake and the H2a BVH sun buffer (H1 opening fill + H2 sun on; fill / gloss gains may be 0).
    function st:drawSunFillEA1()
        if r.RAIN_VISOR_LAYER_EA1~=true then self.ea1Status='E-A1: off';return end
        if not (self.fillReady and self.ready and self.dirHit and self.dirSurface and self.sunVisReady and self.sunVisA) then
            self.ea1Status='E-A1: waiting for the H1 bake / H2 sun buffer (H1 opening fill + H2 sun must be on)';return
        end
        local sim=ac.getSim()
        -- section 174: the sun buffer stops updating when H1 opening fill / H2 sun are off (or the fill pass stops), while
        -- sunVisReady / sunVisA stay: drawing then would use the last frame's visibility, frozen while the head / car / sun move
        local interval=math.max(1,math.floor((r.RAIN_VISOR_LAYER_H2_SUN_INTERVAL or 1)+.5))
        if not self.sunVisFrame or sim.frame-self.sunVisFrame>interval+3 then
            self.ea1Status='E-A1: paused, the H2 sun buffer is not updating (H1 opening fill + H2 sun must be on)';return
        end
        local pose=d.pose();if not pose then return end
        local inverse=pose:inverse();local target=render.getRenderTargetSize()
        local debug=math.floor((r.RAIN_VISOR_LAYER_EA1_DEBUG or 0)+.5)
        local fx=d.folder..'/texture/GLASS/FX/'
        local ea2=r.RAIN_VISOR_LAYER_EA2~=false
        self.ea1Params=self.ea1Params or {}
        local l1On=self:updateL1Scatter(pose,sim)==true
        local drawn=0
        for _,id in ipairs(CSP_IDS) do
            local name=names[id];local e=d.editor(name);local ref=e and e.targetMesh
            -- section 175: per mesh (fabric CSP_* / balaclava BALA_*); the balaclava keeps its authored txDiffuse, which this
            -- pass cannot read, so it is off there unless asked for (BALA_EA1) and then uses a flat albedo (BALA_EA_ALBEDO)
            if ref and #ref==1 and cspActive(name) and mk(name,'EA1',id==3)==true then
                local inputSet=math.floor((mk(name,'INPUT',0))+.5)
                local detail=inputSet==2 and fx..'fabric_fleece_detail_v4.dds' or inputSet==1 and fx..'fabric_fleece_detail.dds' or nil
                -- E-A2 (section 171): the same txNormalDetail the E-1 apply path sets (input set 2 / 1 / ours v2); CSP's own
                -- carpet / fabric (detail selector 1 / 2 without an input set) are not reachable by file here
                local cspDetailSel=math.floor((mk(name,'DETAIL',0))+.5)
                -- section 185: the balaclava is thick sewn wool -> its own authored knit maps (the KN5's txDiffuse / txNormal, already
                -- extracted for the BVH in texture/GLASS/E1_GEOMETRY); the fleece tile stays off there unless asked for (EA_FLEECE)
                local knit=id==5 and mk(name,'EA_KNIT',true)==true
                local normalDetail=ea2 and (not knit or mk(name,'EA_FLEECE',true)==true)
                    and (inputSet==2 and fx..'fabric_fleece_pbr_v4.dds' or inputSet==1 and fx..'fabric_fleece_pbr_v3.dds'
                    or cspDetailSel==0 and fx..'fabric_fleece_pbr.dds') or nil
                local p=self.ea1Params[id]
                if not p then
                    p={async=true,transform='original',mesh=ref,shader=shader('e1SunFill'),textures={},values={}}
                    self.ea1Params[id]=p
                end
                p.mesh=ref
                p.textures.txFillHit=self.dirHit;p.textures.txFillSurface=self.dirSurface
                p.textures.txH2SunVis=self.sunVisA
                p.textures.txEADetail=detail or false
                p.textures.txEANormalDetail=normalDetail or false
                local knitTex=d.folder..'/texture/GLASS/E1_GEOMETRY/'
                p.textures.txEAKnitDiffuse=knit and knitTex..'balaklava_txDiffuse.png' or false
                p.textures.txEAKnitNormal=knit and knitTex..'balaklava_txNormal.png' or false
                local v=p.values
                -- section 186: L1 bounce light (same pass)
                p.textures.txL1Scatter=l1On and self.l1Buf or false
                v.gL1On=l1On and 1 or 0
                v.gL1Lod=(self.l1Mips or 1)-1
                v.gL1Norm=self.l1Norm or 0
                v.gL1Gain=r.RAIN_VISOR_LAYER_L1_GAIN or 1
                v.gL1DebugGain=r.RAIN_VISOR_LAYER_L1_DEBUG_GAIN or 10
                v.gL1OpenRel=self.l1OpenRel or vec3(0,0,0)
                v.gEAKnit=knit and 1 or 0
                v.gEAKnitNormal=mk(name,'EA_KNIT_NORMAL',1.57)
                v.gEAKnitFlipY=mk(name,'EA_KNIT_FLIP_Y',false)==true and 1 or 0
                v.gEAKnitCavity=mk(name,'EA_KNIT_CAVITY',.6)
                v.gEAKnitWrap=mk(name,'EA_KNIT_WRAP',.24)
                v.gEAKnitFuzz=mk(name,'EA_KNIT_FUZZ',.26)
                v.gOptEye=sim.cameraPosition;v.gOptPose=pose;v.gOptPoseInverse=inverse
                v.gOptBakePose=self.bakePose;v.gOptBakeEye=self.bakeEye;v.gOptBakeView=self.view;v.gOptBakeProjection=self.projection
                v.gOptBakeScale=target.x/(self.w or 512)
                v.gFillID=id;v.gFillWiden=self.fillWiden or 1.6
                v.gH2SunSize=vec2(self.sunVisW or 1,self.sunVisH or 1)
                v.gEAWorldPos=math.floor((tonumber(r.RAIN_VISOR_LAYER_EA_WORLD_POS) or 1)+.5)
                v.gEABiasMult=r.RAIN_VISOR_LAYER_EA_BIAS or 1
                v.gEAFarDist=r.RAIN_VISOR_LAYER_EA1_FAR or .35
                local sunGain=r.RAIN_VISOR_LAYER_H2_SUN_GAIN or 1.0
                v.gEASun=rgb(sim.lightColor.r*sunGain,sim.lightColor.g*sunGain,sim.lightColor.b*sunGain)
                v.gEAHasDetail=detail and 1 or 0
                v.gEADetailScale=mk(name,'DETAIL_SCALE',18)
                -- knit: authored txDiffuse x this mesh's brightness (the engine's ksDiffuse) x a relative gain
                v.gEAAlbedo=knit and mk(name,'BRIGHTNESS',.3)*mk(name,'EA_KNIT_GAIN',.48)
                    or inputSet>=1 and mk(name,'INPUT_ALBEDO',.125) or mk(name,'EA_ALBEDO',.1)
                v.gEASheen=mk(name,'SHEEN',1)
                v.gEASheenRough=1-mk(name,'SMOOTHNESS',0)
                v.gEAGain=r.RAIN_VISOR_LAYER_EA1_GAIN or 1
                v.gEA1Debug=debug
                v.gEAHasNormalDetail=normalDetail and 1 or 0
                -- nePBR: pbNormalDetailPBRMults.x (0.5) x |detailNormalBlend| (CSP detail intensity)
                v.gEANormalStrength=.5*mk(name,'DETAIL_INTENSITY',1)*(r.RAIN_VISOR_LAYER_EA2_NORMAL or 1)
                v.gEANormalFlipY=r.RAIN_VISOR_LAYER_EA2_FLIP_Y==true and 1 or 0
                v.gEAOcclusion=ea2 and (r.RAIN_VISOR_LAYER_EA2_OCCLUSION or 1) or 0
                v.gEASheenNVFloor=ea2 and (r.RAIN_VISOR_LAYER_EA2_NV_FLOOR or .25) or 0
                -- section 242 (E-A1b): multiply draw first (engine sun removed where the helmet shades the cloth), then the
                -- additive E-A1. Off at night (the sun / ambient ratio the factor assumes no longer holds).
                local leakGain=(r.RAIN_VISOR_LAYER_EA1_LEAK_GAIN or 1)*(1-self:nightWeight())
                local leak=r.RAIN_VISOR_LAYER_EA1_LEAK~=false and debug==0 and leakGain>.005
                v.gEALeakAmbient=r.RAIN_VISOR_LAYER_EA1_LEAK_AMBIENT or .25
                v.gEALeakGain=leakGain
                render.setDepthMode(render.DepthMode.ReadOnlyLessEqual);render.setCullMode(render.CullMode.None)
                local visible=ref:isVisible(1)
                local ok,result=pcall(function()
                    ref:setVisible(true,false)
                    if leak then
                        v.gEALeak=1;render.setBlendMode(render.BlendMode.BlendMultiply)
                        if render.mesh(p)==false then return false end
                    end
                    v.gEALeak=0
                    render.setBlendMode(debug>0 and render.BlendMode.Opaque or render.BlendMode.BlendAdd)
                    return render.mesh(p)
                end)
                ref:setVisible(visible,false)
                if not ok then error(result) end
                if result~=false then drawn=drawn+1 end
            end
        end
        self.ea1Status=string.format('E-A1: %d E-1 mesh(es) drawn%s',drawn,drawn==0 and ' (E-1 off?)' or '')
        render.setBlendMode(render.BlendMode.BlendPremultiplied);render.setDepthMode(render.DepthMode.ReadOnly)
    end
    function st:updateExternalProbe()
        if not d.probeEnsure then return end
        local probe=d.probeEnsure()
        if not probe or not probe.prepared then self.probeReady=false;return end
        if self.probeOwner~=probe.root or self.probeKey~=probe.captureKey then
            if self.probeShot then self.probeShot:dispose();self.probeExpected:dispose() end
            self.probeOwner=probe.root;self.probeKey=probe.captureKey;self.probeReady=false
            self.probeShot=ac.GeometryShot(probe.captureRefs,vec2(32,32),6,true,
                render.AntialiasingMode.None,render.TextureFormat.R16G16B16A16.Float)
            self.probeShot:setOriginalLighting(true);self.probeShot:setShadersType(render.ShadersType.Main)
            self.probeShot:setOpaqueAlphaFix(true)
            self.probeExpectedParams={mesh=probe.captureRefs,async=true,transform='original',
                shader=shader('visorOpticsProbe'),textures={},values={}}
            self.probeExpected=ac.GeometryShot({opaque=function() self.probeExpectedPending=safeDraw(self.probeExpectedParams)==false end},
                vec2(32,32),6,true,render.AntialiasingMode.None,render.TextureFormat.R16G16B16A16.Float)
            for _,shot in ipairs({self.probeShot,self.probeExpected}) do
                shot:setSky(false);shot:setParticles(false);shot:setClearColor(rgbm(0,0,0,0));shot:setClippingPlanes(.001,2)
            end
        end
        if self.probeTime and os.clock()-self.probeTime<.1 and self.probeReady then return end
        self.probeReady=false
        local sim=ac.getSim();local light=(-sim.lightDirection):normalize();local pose=d.pose()
        if not pose then return end
        local center=pose:transformPoint(vec3())
        local origin=center+light*.5;local up=math.abs(light.y)<.9 and vec3(0,1,0) or vec3(1,0,0)
        up=(up-light*up:dot(light)):normalize()
        self.probeExpectedParams.values.gOptLightWorld=light
        if not ready(d.probeUpdate(self.probeShot,probe.captureRefs,origin,-light,up,75)) then return false end
        self.probeExpectedPending=false
        local updated=d.probeUpdate(self.probeExpected,probe.captureRefs,origin,-light,up,75)
        if not ready(updated) or not ready(not self.probeExpectedPending) then return false end
        if not ready(self.probeShot:mipsUpdate()) then return false end;if not ready(self.probeExpected:mipsUpdate()) then return false end
        self.probeReady=true;self.probeTime=os.clock()
    end
    function st:updateSun(sim)
        local light=(-sim.lightDirection):normalize()
        -- CSP vec3:cross()/normalize() mutate their receiver. Sim vectors are
        -- const views; writing cameraUp throws before *any* tier can draw.
        local side=sim.cameraUp:clone():cross(sim.cameraLook):normalize()
        local z=light:dot(sim.cameraLook);local tan=math.tan(math.rad(sim.cameraFOV)*.5)
        local aspect=d.width()/math.max(d.height(),1)
        -- section 250c: side (= up x look) points to screen LEFT -> minus (was mirrored: the screen sun depth test looked at the
        -- mirror point of the sun)
        local sunUV=vec2(.5-light:dot(side)/math.max(z,.0001)/tan/aspect*.5,
            .5-light:dot(sim.cameraUp)/math.max(z,.0001)/tan*.5)
        local onScreen=z>0 and sunUV.x>0 and sunUV.x<1 and sunUV.y>0 and sunUV.y<1
        local now=os.clock()
        if not self.shadowTime or now-self.shadowTime>.1 then
            self.shadowTime=now;self.externalShadow=1;self.shadowStatus='No track raycast available'
            if physics and physics.raycastTrack then
                local ok,distance=pcall(physics.raycastTrack,sim.cameraPosition+light*.3,light,5000)
                if ok then self.externalShadow=distance and distance>=0 and 0 or 1;self.shadowStatus='Track collision shadow scalar' end
            end
        end
        self.sunA=self.sunA or canvas(1,1,1);self.sunB=self.sunB or canvas(1,1,1)
        if not self.sunReady then self.sunA:clear(rgbm(self.externalShadow,self.externalShadow,1,1)) end   -- B = probe world shadow (section 231b): 1 until measured
        if not ready(self.sunB:updateSceneWithShader({async=true,blendMode=render.BlendMode.Opaque,shader=shader('visorOpticsSun'),
            textures={txOptDepth='dynamic::depth',txOptPrevious=self.sunA,txOptProbe=self.probeReady and self.probeShot or false,
                txOptProbeExpected=self.probeReady and self.probeExpected or false},values={gOptExternalShadow=self.externalShadow,
                gOptProbeReady=self.probeReady and 1 or 0,gOptSunLum=.2126*sim.lightColor.r+.7152*sim.lightColor.g+.0722*sim.lightColor.b,
                gOptProbeGain=r.RAIN_VISOR_OPTICS_SHADOW_PROBE_GAIN,
                gOptSunOnScreen=onScreen and 1 or 0,gOptSunUV=sunUV,gOptInvTarget=vec2(1/d.width(),1/d.height()),
                gOptDepthNear=sim.cameraClipNear or .0035,gOptDepthFar=sim.cameraClipFar or 30000,
                gOptSunNearSkip=r.RAIN_VISOR_OPTICS_SUN_NEAR_SKIP or .35,   -- section 221
                gOptReversedDepth=r.RAIN_GLASS_DEPTH_REVERSED and 1 or 0,
                gOptSunBlend=1}})) then return false end -- current-frame visibility; no delayed light trigger
        self.sunA,self.sunB=self.sunB,self.sunA;self.sunReady=true
        if self.probeReady then self.shadowStatus='Native engine-shadow scalar probe (32x32, 10 Hz)' end
        return light,side
    end
    function st:needsComposite()
        if not r.RAIN_VISOR_OPTICS_ENABLED then return false end
        if r.RAIN_VISOR_OPTICS_DEBUG>0 then return true end
        local interior=r.RAIN_VISOR_OPTICS_TIER>=1 and
            (r.RAIN_VISOR_OPTICS_REFLECTION_GAIN>0 or r.RAIN_VISOR_OPTICS_DOUBLE_GAIN>0)
        -- legacy dust / smudge / scratch glare removed (TRAIL_REVIEW3 section 107): only ghosts remain here
        local glare=r.RAIN_VISOR_OPTICS_GHOST~=false and (r.RAIN_VISOR_OPTICS_GHOST_GAIN>0 or (r.RAIN_VISOR_OPTICS_GHOST_SUN_GAIN or 1)>0)   -- section 245, 252
        return interior or glare
    end
    -- section 250c (G-3d'): lamp REGIONS for the ghost. Section 250 drew a gaussian per [LIGHT_n] point, but those are
    -- illumination points (often no visible fixture), and the visible lamps of a track are night-emissive MATERIALS
    -- (Yas Marina: focos_altos / bajos / gradas_luces in [MATERIAL_ADJUSTMENT_n] with ksEmissive). Now the CPU projects
    -- known lamp boxes to screen rectangles and the shader takes the ghost source from the real scene HDR only inside
    -- them: the lamp's own image (rows of bulbs, glare, occlusion) without picking emitters by brightness elsewhere.
    -- Boxes: meshes of ksEmissive material adjustments + LIGHT_SERIES meshes / materials (getStaticAABB per mesh),
    -- [LIGHT_n] points (+-0.4 m), other cars' headlights (front of the body AABB).
    local GHOST_LAMPS=16
    local function iniNumbers(v)
        if type(v)=='table' then v=table.concat(v,',') end
        local t={};for x in tostring(v or ''):gmatch('[-+]?%d*%.?%d+[eE]?[-+]?%d*') do local n=tonumber(x);if n then t[#t+1]=n end end
        return t
    end
    local function iniText(v) if type(v)=='table' then return table.concat(v,',') end return tostring(v or '') end
    local function iniNames(v)
        local t={};for raw in iniText(v):gmatch('[^,]+') do local x=raw:match('^%s*(.-)%s*$');if x~='' then t[#t+1]=x end end;return t
    end
    function st:ghostLampBoxes()
        if self.lampBoxes then return self.lampBoxes end
        local boxes={};self.lampBoxes=boxes
        local ok,ini=pcall(ac.INIConfig.trackConfig)
        if not ok or not ini or not ini.sections then self.ghostLampStatus='Track config: not readable';return boxes end
        local counts={emissive=0,series=0,points=0}
        local function addMeshes(filter,w,always,kind)
            local okF,refs=pcall(ac.findMeshes,filter);if not okF or not refs then return end
            for i=1,refs:size() do
                local okA,mn,mx=pcall(function() local m=refs:at(i);return m:getStaticAABB() end)
                if okA and mn and mx and mx.x>=mn.x then
                    boxes[#boxes+1]={mn=mn:clone(),mx=mx:clone(),w=w,always=always};counts[kind]=counts[kind]+1
                end
            end
        end
        for name,sec in pairs(ini.sections) do
            local always=iniText(sec.CONDITION):upper():find('ALWAYS',1,true)~=nil
            if (iniNumbers(sec.ACTIVE)[1] or 1)~=0 then
                if name:match('^MATERIAL_ADJUSTMENT_') then
                    for k=0,9 do
                        if iniText(sec['KEY_'..k]):lower()=='ksemissive' then
                            local v=iniNumbers(sec['VALUE_'..k]);local w=#v>=3 and (.2126*v[1]+.7152*v[2]+.0722*v[3])*(v[4] or 1) or 1
                            for _,m in ipairs(iniNames(sec.MATERIALS)) do addMeshes('material:'..m,w,always,'emissive') end
                            for _,m in ipairs(iniNames(sec.MESHES)) do addMeshes(m,w,always,'emissive') end
                            break
                        end
                    end
                elseif name:match('^LIGHT_SERIES_') then
                    local c=iniNumbers(sec.COLOR);local w=#c>=3 and (.2126*c[1]+.7152*c[2]+.0722*c[3])*(c[4] or 1) or 1
                    for _,m in ipairs(iniNames(sec.MESHES)) do addMeshes(m,w,always,'series') end
                    for _,m in ipairs(iniNames(sec.MATERIALS)) do addMeshes('material:'..m,w,always,'series') end
                elseif name:match('^LIGHT_%d+$') then
                    local p=iniNumbers(sec.POSITION)
                    if #p>=3 then
                        local c=iniNumbers(sec.COLOR);local w=#c>=3 and (.2126*c[1]+.7152*c[2]+.0722*c[3])*(c[4] or 1) or 1
                        boxes[#boxes+1]={mn=vec3(p[1]-.4,p[2]-.4,p[3]-.4),mx=vec3(p[1]+.4,p[2]+.4,p[3]+.4),w=w,always=always}
                        counts.points=counts.points+1
                    end
                end
            end
        end
        self.ghostLampStatus=string.format('Lamp boxes: %d emissive meshes, %d series meshes, %d [LIGHT_n]',counts.emissive,counts.series,counts.points)
        return boxes
    end
    -- screen UV of a camera-relative point; gOptCameraSide (= up x look) points to screen LEFT (section 250c: the debug-34
    -- rings were mirrored about the vertical centre line against the ghosts, which use world directions only)
    local function screenUV(rx,ry,rz,side,up,look,tanX,tanY)
        local z=rx*look.x+ry*look.y+rz*look.z;if z<=.05 then return nil end
        return .5-(rx*side.x+ry*side.y+rz*side.z)/z/tanX*.5,.5-(rx*up.x+ry*up.y+rz*up.z)/z/tanY*.5,z
    end
    function st:ghostLampValues(v,sim)
        local boxes=self:ghostLampBoxes()
        local cam,look,up=sim.cameraPosition,sim.cameraLook,sim.cameraUp
        local side=up:clone():cross(look):normalize()
        local tanY=math.tan(math.rad(sim.cameraFOV)*.5);local tanX=tanY*d.width()/math.max(d.height(),1)
        local night=self:nightWeight()
        local cand=self.lampCand or {};self.lampCand=cand;local n=0
        local pad=.004
        local function add(mn,mx,w)
            if w<=0 then return end
            local u0,v0,u1,v1,zMin=1e9,1e9,-1e9,-1e9,1e9
            for c=0,7 do
                local x=(c%2==0) and mn.x or mx.x;local y=(math.floor(c/2)%2==0) and mn.y or mx.y;local z=(c<4) and mn.z or mx.z
                local u,vv,zz=screenUV(x-cam.x,y-cam.y,z-cam.z,side,up,look,tanX,tanY)
                if not u then return end   -- a corner behind the camera: skip (rare for lamps ahead)
                u0,v0,u1,v1,zMin=math.min(u0,u),math.min(v0,vv),math.max(u1,u),math.max(v1,vv),math.min(zMin,zz)
            end
            if u1<0 or v1<0 or u0>1 or v0>1 then return end
            n=n+1;local c=cand[n] or {};cand[n]=c
            c.u0,c.v0,c.u1,c.v1=math.max(u0-pad,0),math.max(v0-pad,0),math.min(u1+pad,1),math.min(v1+pad,1)
            c.w=w;c.e=w/(zMin*zMin)
        end
        for i=1,#boxes do local b=boxes[i];add(b.mn,b.mx,b.always and 1 or night) end
        if (r.RAIN_VISOR_OPTICS_GHOST_HEADLIGHT or 40)>0 then
            for i=1,(sim.carsCount or 1)-1 do
                local car=ac.getCar(i)
                if car and car.headlightsActive and car.isActive~=false then
                    local cnt,size=car.aabbCenter,car.aabbSize
                    local f=car.bodyTransform:transformPoint(vec3(cnt.x,cnt.y,cnt.z+size.z*.5))
                    local hw=vec3(size.x*.5,size.y*.3,size.x*.5)
                    -- only when the front faces the camera
                    if car.look:dot(cam-f)>0 then add(f-hw,f+hw,1) end
                end
            end
        end
        for i=n+1,#cand do cand[i]=nil end
        table.sort(cand,function(a,b) return a.e>b.e end)
        for k=0,GHOST_LAMPS-1 do
            local c=cand[k+1]
            v['gOptLR'..k]=c and vec4(c.u0,c.v0,c.u1,c.v1) or vec4(0,0,0,0)
            v['gOptLW'..k]=c and vec4(c.w,0,0,1) or vec4(0,0,0,0)
        end
        self.ghostLampFrame=string.format('on screen %d (top %d sent), night %.2f',n,math.min(n,GHOST_LAMPS),night)
    end
    function st:draw(scene,maxMip)
        if not self:needsComposite() then return end
        local sim=ac.getSim();local pose=d.pose();if not pose then return end
        local e=d.editor('GLASS_INT_FX');if not e or not e.targetMesh or #e.targetMesh~=1 or e.visible==false then return end
        -- section 210: profiling-only split of the E7 composite (bright / radiance / draw; d.measure = st.measure)
        local M=d.measure or function(_,f,...) return f(...) end
        local light,side=self:updateSun(sim);if light==false then return false end;local inverse=pose:inverse()
        local localLight=inverse:transformVector(light):normalize()
        local opening=self.bakeLook and self.bakePose:inverse():transformVector(self.bakeLook):normalize()
            or inverse:transformVector(sim.cameraLook):normalize()
        local worldUp=inverse:transformVector(vec3(0,1,0)):normalize()
        local sun=rgb(sim.lightColor.r,sim.lightColor.g,sim.lightColor.b)
        local tint=stack.tintRatio()   -- section 229: visor stack T(active) / T(clear) (was TINT_R/G/B)
        -- R-5a (section 230): ksDiffuse of each traced mesh (hit id 1..8; the saved original when H2a zeroed it at runtime)
        local kd,ka={},{}
        local refl=reflMaterials()   -- R-5b (section 233)
        for i=1,8 do
            local e=d.editor(names[i]);local ok=e and e.targetMesh and #e.targetMesh==1
            kd[i]=ok and math.max(propertyFast(e.targetMesh,'ksDiffuse',.4),0) or .4
            ka[i]=ok and math.max(propertyFast(e.targetMesh,'ksAmbient',.4),0) or .4
        end
        -- section 238: the direct view's H1 gloss keys for the reflected frame (1) / band (2): ksSpecular x spec gain, mip
        local gloss={}
        for i=1,2 do
            local e=d.editor(names[i]);local ok=e and e.targetMesh and #e.targetMesh==1
            local ks=ok and math.max(propertyFast(e.targetMesh,'ksSpecular',0),0) or 0
            local exponent=ok and math.max(propertyFast(e.targetMesh,'ksSpecularEXP',16),0) or 16
            local mip=math.min(math.max(math.sqrt(2/(exponent+2))*7,0),7)
            if i==2 and (r.RAIN_VISOR_LAYER_BAND_GLOSS_MIP or -1)>=0 then mip=r.RAIN_VISOR_LAYER_BAND_GLOSS_MIP end
            local gain=i==2 and (r.RAIN_VISOR_LAYER_H1_SPEC_BAND or .22) or (r.RAIN_VISOR_LAYER_H1_SPEC or 1)
            gloss[i]={k=ks*gain,mip=mip}
        end
        -- R-5c (section 243): L1 SH irradiance of the cubemap for the reflected interior's ambient (4 x 1, every frame)
        local envSH=r.RAIN_VISOR_OPTICS_ENV_SH~=false
        if envSH then
            self.envSHCanvas=self.envSHCanvas or canvas(4,1,1)
            self.envSHParams=self.envSHParams or {async=true,blendMode=render.BlendMode.Opaque,shader=shader('visorEnvSH'),textures={},values={}}
            self.envSHParams.values.gEnvMip=r.RAIN_VISOR_OPTICS_ENV_SH_MIP or 5
            local ok,res=pcall(function() return self.envSHCanvas:updateSceneWithShader(self.envSHParams) end)
            envSH=ok and res~=false
            self.envSHStatus=ok and (envSH and 'ready' or 'pending') or ('error: '..tostring(res))
        else self.envSHStatus='off (6 cubemap taps)' end
        local glossOn=r.RAIN_VISOR_OPTICS_R5_GLOSS~=false and r.RAIN_VISOR_LAYER_H1_FILL~=false
        local ssNow=glossOn and r.RAIN_VISOR_LAYER_SS_GLOSS~=false and self.ssScene and self.ssReadyFrame==sim.frame
        local camSide=sim.cameraUp:clone():cross(sim.cameraLook):normalize()
        if self.ready and r.RAIN_VISOR_OPTICS_TIER>=1 then
            if M('Glass/E7/reflection sun (BVH)',self.updateReflSun,self,pose)==false then self.reflSunReady=false end   -- section 220
            self.lighting=self.lighting or {async=true,blendMode=render.BlendMode.Opaque,shader='#define OPT_LIGHTING 1\n'..shader('rainVisorOptics'),textures={},values={}}
            local p=self.lighting;p.textures={txOptHit=self.hit,txOptSurface=self.surface,txOptMaterial=self.material,
                txOptSH=self.shA,txOptAO=self.aoA,txOptSunVisibility=self.sunA,txOptScene=scene,txOptGlass=self.glass,
                txOptReflSun=self.reflSunReady and self.reflSunA or false,   -- section 220
                txOptSSScene=ssNow and self.ssScene or false,   -- section 238
                txOptEnvSH=envSH and self.envSHCanvas or false}   -- section 243
            p.values={gOptLocalLight=localLight,gOptSun=sun,gOptTint=tint,gOptPose=pose,
                gOptOpeningLocal=opening,gOptWorldUpLocal=worldUp,
                gOptOpeningCosLo=r.RAIN_VISOR_LAYER_SHADOW_COS_LO or -.05,
                gOptOpeningCosHi=r.RAIN_VISOR_LAYER_SHADOW_COS_HI or .35,
                gOptEyeLocal=self.eyeLocal,gOptBakeProjectionInverse=self.projection:inverse(),
                gOptBakeViewInverse=self.view:inverse(),gOptBakePoseInverse=self.bakePose:inverse(),
                gOptSky=sim.skyColor or rgb(1,1,1),gOptHorizon=sim.horizonColor or sim.fogColor or rgb(1,1,1),
                gOptSceneMaxMip=maxMip,gOptAmbient=r.RAIN_VISOR_OPTICS_AMBIENT,gOptAmbientAO=r.RAIN_VISOR_OPTICS_AMBIENT_AO,
                gOptBounce=r.RAIN_VISOR_LAYER_SUN_BOUNCE,
                -- R-5a (section 230): interior lighting = the direct-view housing (shared H1 keys)
                gOptR5=r.RAIN_VISOR_OPTICS_R5_LIGHT~=false and 1 or 0,
                -- R-5b (section 233): direct-view materials on the reflected band / fabric
                gOptBandMat=refl.band and 1 or 0,gOptBandAlbedo=r.RAIN_VISOR_LAYER_BAND_ALBEDO or .045,
                gOptBandRough=r.RAIN_VISOR_LAYER_BAND_ROUGH or .09,gOptBandF0=r.RAIN_VISOR_LAYER_BAND_F0 or .04,
                -- section 235: with the detail baked the material already holds flat x detail -> no override
                gOptFabricFlat=(refl.fabricTxD and not refl.fabricDetail) and 1 or 0,gOptFabricTxD=refl.fabricTxD or vec3(),
                gOptKdA=vec4(kd[1],kd[2],kd[3],kd[4]),gOptKdB=vec4(kd[5],kd[6],kd[7],kd[8]),
                gOptKaA=vec4(ka[1],ka[2],ka[3],ka[4]),gOptKaB=vec4(ka[5],ka[6],ka[7],ka[8]),
                -- section 236: the reflection's engine ambient follows the housing's native ksAmbient keep factor
                gOptEngineAmbientK=(r.RAIN_VISOR_OPTICS_ENGINE_AMBIENT or 1)*math.max(0,r.RAIN_VISOR_LAYER_H2_AMBIENT_KEEP or 1),
                gOptEnvGain=r.RAIN_VISOR_OPTICS_ENV_GAIN or 1,   -- own gain: H1 (direct view) may be 0 in the user's ini
                gOptEnvMip=r.RAIN_VISOR_LAYER_H1_MIP or 3,
                gOptEnvSHOn=envSH and 1 or 0,gOptEnvChroma=r.RAIN_VISOR_OPTICS_ENV_CHROMA or .35,   -- section 243
                gOptEnvVisK=r.RAIN_VISOR_LAYER_H1_VIS_K or 1.27,gOptEnvBent=r.RAIN_VISOR_LAYER_H1_BENT or 1,
                gOptBounceBase=r.RAIN_VISOR_LAYER_BOUNCE_BASE or .29,
                gOptReflSunOn=self.reflSunReady and 1 or 0,gOptReflSunMaxMip=(self.reflSunMips or 1)-1,   -- section 220
                gOptBounceEntryK=r.RAIN_VISOR_OPTICS_BOUNCE_ENTRY_K or 4,
                gOptReflTrackShadow=r.RAIN_VISOR_OPTICS_REFL_TRACK_SHADOW==true and 1 or 0,   -- section 223
                -- section 231: world shadows from the engine shadow map beyond the screen-space ray's reach
                gOptWorldShadowOn=r.RAIN_VISOR_OPTICS_REFL_WORLD_SHADOW~=false and 1 or 0,
                gOptWorldShadowKnee=r.RAIN_VISOR_OPTICS_WORLD_SHADOW_KNEE or .5,   -- section 231b: probe knee
                gOptWorldShadowMapOn=r.RAIN_VISOR_OPTICS_REFL_WORLD_SHADOW_MAP~=false and 1 or 0,   -- section 231c: default on
                gOptWorldShadowClouds=r.RAIN_VISOR_OPTICS_REFL_WORLD_SHADOW_CLOUDS~=false and 1 or 0,   -- section 231d
                -- section 231e: own offset (was SS_RANGE 2 m -> the point left cascade 0 and the edge smeared ahead);
                -- .35 m = just outside the shell (E-A1 EA1_FAR)
                gOptWorldShadowSkip=r.RAIN_VISOR_OPTICS_WORLD_SHADOW_SKIP or .35,
                -- section 238: environment gloss on the reflected frame / band (+ section 237 screen-space frame)
                gOptGlossOn=glossOn and 1 or 0,gOptGlossFrame=gloss[1].k,gOptGlossBand=gloss[2].k,
                gOptGlossMipFrame=gloss[1].mip,gOptGlossMipBand=gloss[2].mip,
                gOptSSOn=ssNow and 1 or 0,gOptSSSide=camSide,gOptSSUp=sim.cameraUp,gOptSSLook=sim.cameraLook,
                gOptSSTan=math.tan(math.rad(sim.cameraFOV)*.5),gOptSSAspect=d.width()/math.max(d.height(),1),
                gOptSSMipBias=r.RAIN_VISOR_LAYER_SS_MIP_BIAS or 1.5,gOptSSGain=r.RAIN_VISOR_LAYER_SS_GAIN or 1,
                gOptSSEdge=r.RAIN_VISOR_LAYER_SS_EDGE or .08,
                gOptFrameBackOn=r.RAIN_VISOR_OPTICS_FRAME_BACK_DARK~=false and 1 or 0,   -- section 218
                gOptFrameBackAlbedo=r.RAIN_VISOR_OPTICS_FRAME_BACK_ALBEDO or .03,
                gOptDebug=r.RAIN_VISOR_OPTICS_DEBUG}
            if M('Glass/E7/radiance',function()
                if not ready(self.radiance:updateSceneWithShader(p)) then return false end;if not ready(self.radiance:mipsUpdate()) then return false end
            end)==false then return false end
            -- R-1' (section 215), the only reflection model (section 219). A step not ready yet only withholds the
            -- reflection (lensActive false); it never blocks the rest of the composite (ghosts) nor falls back.
            if self.lensReady then
                local ok=true
                if ok and M('Glass/E7/lens smooth',self.updateLensSmooth,self)==false then ok=false;self.lensWait='lens smoothing' end
                if ok and M('Glass/E7/pupil',self.updatePupil,self,scene,maxMip)==false then ok=false;self.lensWait='pupil' end
                if ok and M('Glass/E7/lens blur',self.updateLensBlur,self)==false then ok=false;self.lensWait='lens blur' end
                self.lensBlurDone=ok
                if ok then self.lensWait=nil end
            end
            if M('Glass/E7/exterior (R-3)',self.updateExterior,self,pose)==false then self.exteriorReady=false end   -- section 228
            if self.statsRequested and not self.statsPending then self:readStats(scene,maxMip,localLight) end
        end
        local stackOk=stack.update()~=false and stack.lut~=nil   -- section 226
        self.composite=self.composite or {async=true,transform='original',shader='#define OPT_LIGHTING 0\n'..shader('rainVisorOptics'),textures={},values={}}
        local p=self.composite;p.mesh=e.targetMesh
        p.textures={txOptScene=scene,txOptSunVisibility=self.sunA,

            txOptHit=self.ready and self.hit or false,txOptSurface=self.ready and self.surface or false,
            txOptGlass=self.ready and self.glass or false,txOptSH=self.ready and self.shA or false,
            txOptAO=self.ready and self.aoA or false,txOptRadiance=self.ready and self.radiance or false,
            txOptLens=self:lensActive() and self.lensCov or false,txOptSceneDepth='dynamic::depth',txOptLensBlur=self:lensActive() and self.lensBlur or false,
            txOptPupil=self:lensActive() and self.pupilA or false,txOptStack=stackOk and stack.lut or false,
            txOptExterior=self.exteriorReady and self.exterior or false}   -- section 228
        local target=render.getRenderTargetSize();local h=d.height();local tan=math.tan(math.rad(sim.cameraFOV)*.5)
        local delta=self.ready and inverse:transformPoint(sim.cameraPosition)-self.eyeLocal or vec3()
        local cameraDelta=self.ready and self.view:transformVector(self.bakePose:transformVector(delta)) or vec3()
        p.values={gOptEye=sim.cameraPosition,gOptPose=pose,gOptPoseInverse=inverse,
            gOptBakePose=self.bakePose or pose,gOptBakeEye=self.bakeEye or sim.cameraPosition,
            gOptBakeView=self.view or pose,gOptBakeProjection=self.projection or pose,
            gOptEyeDeltaProjection=vec2(cameraDelta.x/tan/(d.width()/h)*.5,-cameraDelta.y/tan*.5),
            gOptInvTarget=vec2(1/target.x,1/target.y),gOptProjectionScale=vec2(.5/tan/(d.width()/h),.5/tan),
            gOptCameraSide=side,gOptCameraUp=sim.cameraUp,gOptLightWorld=light,gOptLocalLight=localLight,
            gOptSun=sun,gOptTier=r.RAIN_VISOR_OPTICS_TIER,gOptInteriorReady=self.ready and 1 or 0,
            gOptSceneMaxMip=maxMip,gOptRadianceMaxMip=(self.mips or 1)-1,
            gOptBakeScale=target.x/(self.w or 512),
            gOptThickness=r.RAIN_VISOR_OPTICS_THICKNESS,gOptReflectionGain=r.RAIN_VISOR_OPTICS_REFLECTION_GAIN,
            gOptDoubleGain=r.RAIN_VISOR_OPTICS_DOUBLE_GAIN,
            -- G-2 (section 245): physical external ghost (stack R1 x G, curvature x thickness separation)
            gOptGhostOn=r.RAIN_VISOR_OPTICS_GHOST~=false and 1 or 0,gOptGhostGain=r.RAIN_VISOR_OPTICS_GHOST_GAIN,
            gOptGhostSunGain=r.RAIN_VISOR_OPTICS_GHOST_SUN_GAIN or 1,   -- section 252: sun ghost apart from the lamp ghosts
            gOptGhostGeometry=r.RAIN_VISOR_OPTICS_GHOST_GEOMETRY or 1,
            gOptGhostSunBlur=r.RAIN_VISOR_OPTICS_GHOST_SUN_BLUR or .5,   -- section 249: analytic sun ghost
            gOptGhostLightBlur=r.RAIN_VISOR_OPTICS_GHOST_LIGHT_BLUR or 1,   -- section 250c: lamp ghost = scene mip (defocus)
            gOptGhostLightGain=r.RAIN_VISOR_OPTICS_GHOST_LIGHT_GAIN or 200,
            gOptGhostLightThreshold=r.RAIN_VISOR_OPTICS_GHOST_LIGHT_THRESHOLD or 2,
            -- section 251 (G-3b / G-3c): wedge, astigmatic stretch, tear-off layers with film colour
            gOptGhostWedge=r.RAIN_VISOR_OPTICS_GHOST_WEDGE or 0,gOptGhostWedgeAngle=r.RAIN_VISOR_OPTICS_GHOST_WEDGE_ANGLE or 90,
            gOptGhostStretch=r.RAIN_VISOR_OPTICS_GHOST_STRETCH or 1,gOptGhostStretchAngle=r.RAIN_VISOR_OPTICS_GHOST_STRETCH_ANGLE or 0,
            gOptGhostTearoffs=math.floor((r.RAIN_VISOR_OPTICS_GHOST_TEAROFFS or 0)+.5),
            gOptGhostTearoffGap=(r.RAIN_VISOR_OPTICS_GHOST_TEAROFF_GAP_MM or .5)*.001,
            gOptGhostCoatingNm=r.RAIN_VISOR_OPTICS_GHOST_COATING_NM or 180,
            gOptGhostCoatingSpread=r.RAIN_VISOR_OPTICS_GHOST_COATING_SPREAD or .15,
            gOptPCN=r.RAIN_VISOR_OPTICS_STACK_PC_N or 1.586,
            gOptDebug=r.RAIN_VISOR_OPTICS_DEBUG,

            gOptLensOn=self:lensActive() and self.lensBlur and 1 or 0,gOptLensScale=r.RAIN_VISOR_OPTICS_LENS_SCALE or 1,
            -- section 216: housing rejection by scene depth when drawn after V-D (hardware depth test off there)
            gOptDepthTestOn=1,gOptCameraLook=sim.cameraLook,
            gOptDepthNear=sim.cameraClipNear or .0035,gOptDepthFar=sim.cameraClipFar or 30000,
            gOptDepthReversed=r.RAIN_GLASS_DEPTH_REVERSED and 1 or 0,
            gOptDepthTolerance=r.RAIN_VISOR_OPTICS_DEPTH_TOLERANCE or .004,
            gOptStackOn=stackOk and 1 or 0,
            -- R-3 (section 227): exterior seen by the reflected rays that leave the helmet
            gOptExteriorOn=(r.RAIN_VISOR_OPTICS_EXTERIOR~=false and self.exteriorReady) and 1 or 0,
            gOptExteriorGain=r.RAIN_VISOR_OPTICS_EXTERIOR_GAIN or 1}
        if r.RAIN_VISOR_OPTICS_GHOST~=false then self:ghostLampValues(p.values,sim)   -- section 250c
        else for k=0,GHOST_LAMPS-1 do p.values['gOptLR'..k]=vec4(0,0,0,0);p.values['gOptLW'..k]=vec4(0,0,0,0) end end
        if d.nativeOcclusion then d.nativeOcclusion(p) end
        -- R-1' (section 215): always drawn by st:drawDeferred after V-D (section 219: the in-stack draw is retired)
        -- section 226: coat on -> one multiply draw of the transmitted scene before the reflection
        local transmit=nil
        if stackOk and stack.coated() and r.RAIN_VISOR_OPTICS_STACK_TRANSMIT~=false then
            self.transmitParams=self.transmitParams or {async=true,transform='original',
                shader='#define OPT_LIGHTING 0\n#define OPT_TRANSMIT 1\n'..shader('rainVisorOptics'),textures={},values={}}
            transmit=self.transmitParams;transmit.mesh=e.targetMesh;transmit.textures=p.textures;transmit.values=p.values
        end
        self.deferred={p=p,editor=e,frame=sim.frame,transmit=transmit}
        self.draws=self.draws+1;self.drawTier=r.RAIN_VISOR_OPTICS_TIER
    end
    function st:readStats(scene,maxMip,localLight)
        self.statsCanvas=self.statsCanvas or canvas(15,1,1,render.TextureFormat.R32.Float)   -- section 247c: 10-14 ghost knee
        if not ready(self.statsCanvas:updateSceneWithShader({async=true,blendMode=render.BlendMode.Opaque,shader=shader('visorOpticsStats'),textures={
            txOptHit=self.hit,txOptAO=self.aoA,txOptSH=self.shA,txOptSunVisibility=self.sunA,
            txOptScene=scene,txOptRadiance=self.radiance},values={gOptSceneMaxMip=maxMip,gOptLocalLight=localLight,
                gOptRadianceMaxMip=(self.mips or 1)-1}})) then return false end
        self.statsRequested=false;self.statsPending=true;self.statsError=nil
        local generation=self.statsGeneration or 0;local key=self.key
        self.statsCanvas:accessData(function(err,data)
            if generation~=(self.statsGeneration or 0) then if data then data:dispose() end;return end
            self.statsPending=false
            if err then self.statsError=err;if data then data:dispose() end;return end
            if not data then self.statsError='No diagnostics data returned';return end
            if key==self.key then
                self.stats={};for i=0,14 do self.stats[i+1]=data:floatValue(i,0) end
            end
            data:dispose()
        end)
    end
    -- 276: image quality presets. High (1536) is the tuned reference and keeps every current value. Other levels change
    -- the bake width; the values measured in BAKE PIXELS that stand for physical sizes (lens covariance smoothing, visor
    -- roughness floor) scale with it, so the look stays the same and only the sampling gets finer / coarser. Higher levels
    -- spend more blur taps (finer radiance MIP inside the ellipse: less blockiness on the sharper bake), lower ones fewer.
    -- The H2a sun buffer is relative to the bake; it keeps at least the High buffer's width (its cost is ~0.03 ms there).
    st.QUALITY={
        {name='Low',width=512,taps=12},{name='Medium',width=1024,taps=16},{name='High (recommended)',width=1536,taps=24},
        {name='Very High',width=2048,taps=32},{name='Ultra',width=4096,taps=48}}
    function st:applyQuality(level)
        level=math.max(0,math.min(#st.QUALITY-1,math.floor((level or 2)+.5)))
        local q=st.QUALITY[level+1];local k=q.width/1536
        r.RAIN_VISOR_OPTICS_QUALITY=level
        r.RAIN_VISOR_OPTICS_WIDTH=q.width
        r.RAIN_VISOR_OPTICS_LENS_TAPS=q.taps
        r.RAIN_VISOR_OPTICS_LENS_SMOOTH_PX=math.floor(32*k+.5)
        r.RAIN_VISOR_OPTICS_LENS_ROUGH_PX=math.max(1,math.floor(100*k+.5)/100)
        r.RAIN_VISOR_LAYER_H2_SUN_SCALE=math.max(.1,math.floor(15360/q.width+.5)/100)
        return q
    end
    function st:ui()
        ui.separator();ui.text('Cached visor optics (HDR)')
        local changed=false
        do   -- 276: quality preset (sets bake width, lens taps / smoothing / roughness floor, H2a sun buffer scale)
            local level=math.max(0,math.min(#st.QUALITY-1,math.floor((r.RAIN_VISOR_OPTICS_QUALITY or 2)+.5)))
            ui.text('Image quality:');ui.sameLine()
            for i,q in ipairs(st.QUALITY) do
                if i>1 then ui.sameLine() end
                if ui.radioButton(q.name..'##rvOptQ',level==i-1) then self:applyQuality(i-1);changed=true end
            end
            local q=st.QUALITY[level+1]
            if r.RAIN_VISOR_OPTICS_WIDTH~=q.width or r.RAIN_VISOR_OPTICS_LENS_TAPS~=q.taps then
                ui.textWrapped(string.format('  (custom: bake %d px, %d taps differ from the %s preset)',r.RAIN_VISOR_OPTICS_WIDTH,r.RAIN_VISOR_OPTICS_LENS_TAPS or 24,q.name))
            end
        end
        if ui.checkbox('Enable cached visor optics',r.RAIN_VISOR_OPTICS_ENABLED) then
            r.RAIN_VISOR_OPTICS_ENABLED=not r.RAIN_VISOR_OPTICS_ENABLED;changed=true
            if not self:bakeWanted() then self:dispose() end   -- 276: the fill keeps the bake
        end
        if not r.RAIN_VISOR_OPTICS_ENABLED then if changed then d.dirty() end;return end
        for _,item in ipairs({{'External ghost: visor double internal reflection (physical; section 245)','GHOST'}}) do
            local key='RAIN_VISOR_OPTICS_'..item[2]
            if ui.checkbox(item[1],r[key]) then r[key]=not r[key];changed=true end
        end
        for _,s in ipairs({
            {'Tier: 0 off / 1 interior reflection','TIER',0,1,'%.0f'},
            {'Debug mode','DEBUG',0,34,'%.0f'},
            {'Bake width','WIDTH',128,4096,'%.0f px'}, {'Trace range','TRACE_RANGE',.1,3,'%.2f m'},
            {'Material normal influence (estimated lighting)','MATERIAL_NORMAL',0,2,'%.2f'},
            {'Printed band transmission (glass: visor stack)','BAND_TRANSMISSION',0,1,'%.2f'},
            {'Old ambient fill (R-5a off only)','AMBIENT',0,2,'%.2f'}, {'Reflection gain','REFLECTION_GAIN',0,10,'%.2f'},
            {'Old ambient AO weighting (R-5a off only)','AMBIENT_AO',0,1,'%.2f'},
            {'Interior sun bounce (indirect)','RAIN_VISOR_LAYER_SUN_BOUNCE',0,1,'%.2f'},
            {'Indirect sun base (shaded, open hemisphere)','RAIN_VISOR_LAYER_BOUNCE_BASE',0,1,'%.2f'},
            {'Internal double-image gain','DOUBLE_GAIN',0,5,'%.2f'},
            {'Visor thickness','THICKNESS',0,.010,'%.4f m'},
            {'Lamp ghost gain (1 = physical: stack R1 x G; night lamps)','GHOST_GAIN',0,5,'%.4f'},
            {'Sun ghost gain (1 = physical; section 252)','GHOST_SUN_GAIN',0,5,'%.4f'},
            {'External ghost separation (1 = thickness x curvature; negative flips)','GHOST_GEOMETRY',-3,3,'%.2f'},
            {'  sun ghost spread (deg radius; sun disc 0.27; section 249)','GHOST_SUN_BLUR',.27,3,'%.2f'},
            {'  lamp ghost gain (night exposure compensation; track [LIGHT_n] + headlights; section 250b)','GHOST_LIGHT_GAIN',0,2000,'%.0f'},
            {'  lamp ghost blur (scene MIP of the lamp image; section 250c)','GHOST_LIGHT_BLUR',0,4,'%.2f'},
            {'  lamp pixel threshold (x frame mean; only brighter pixels inside lamp boxes)','GHOST_LIGHT_THRESHOLD',0,500,'%.0f'},
            {'  other cars headlights as lamp boxes (0 = off)','GHOST_HEADLIGHT',0,1,'%.0f'},
            {'  wedge angle between faces (deg; 0 = parallel; section 251)','GHOST_WEDGE',0,.5,'%.3f'},
            {'  wedge direction on screen (deg; 0 right, 90 up)','GHOST_WEDGE_ANGLE',-180,180,'%.0f'},
            {'  astigmatic stretch (major / minor; 1 = round)','GHOST_STRETCH',1,8,'%.2f'},
            {'  stretch axis on screen (deg; 0 = horizontal)','GHOST_STRETCH_ANGLE',-90,90,'%.0f'},
            {'  tear-off sheets (extra ghost layers)','GHOST_TEAROFFS',0,4,'%.0f'},
            {'  tear-off spacing (mm between sheets)','GHOST_TEAROFF_GAP_MM',.02,3,'%.2f'},
            {'  tear-off coating thickness (nm; sets the ghost colour)','GHOST_COATING_NM',0,600,'%.0f'},
            {'  coating thickness change per sheet (colour per layer)','GHOST_COATING_SPREAD',0,1,'%.2f'},
            {'Shadow probe calibration','SHADOW_PROBE_GAIN',.1,4,'%.2f'},
            {'  probe world shadow knee (fallback; probe below this = full shade; section 231b)','WORLD_SHADOW_KNEE',.05,1,'%.2f'},
            {'  world shadow lookup offset toward the sun (m; section 231e)','WORLD_SHADOW_SKIP',.1,2,'%.2f'},
        }) do
            local key=s[2]:match('^RAIN_') and s[2] or 'RAIN_VISOR_OPTICS_'..s[2]
            local value,edit=ui.slider(s[1],r[key],s[3],s[4],s[5])
            if edit then r[key]=(s[2]=='TIER' or s[2]=='DEBUG' or s[2]=='WIDTH') and math.floor(value+.5) or value;changed=true end
        end
        -- R-1' (section 215): eye lens (pupil bundle) for the reflection, auto pupil, composite after V-D
        ui.separator();ui.text("R-1' eye lens (reflection only; TRAIL_REVIEW3 section 215)")
        for _,item in ipairs({{'Reflection sun (BVH per texel) + screen-space shadow ray (halo / chassis; section 222)','SS_SHADOW'},
            {'  + world shadow per texel from the engine shadow map, finest cascade (grandstand / buildings; section 231d)','REFL_WORLD_SHADOW_MAP'},
            {'    + cloud shadow (template, coarse; section 231d)','REFL_WORLD_SHADOW_CLOUDS'},
            {'  + world shadow fallback when the map is off: engine-lit probe, one value (section 231b)','REFL_WORLD_SHADOW'},
            {'  + track raycast shadow (camera point; section 223)','REFL_TRACK_SHADOW'},
            {'Auto pupil (Moon-Spencer)','PUPIL_AUTO'},{'Frame back face = dark shell inside (section 218)','FRAME_BACK_DARK'},
            {'R-5c environment ambient = smooth SH irradiance (off = old 6 cubemap taps; section 243)','ENV_SH'},
            {'R-5b reflected frame / band environment gloss (= direct view H1 gloss + screen-space; section 238)','R5_GLOSS'},
            {'R-5a interior lighting = direct-view housing (cubemap x SH, txD x ksDiffuse; off = old frameLum; section 230)','R5_LIGHT'},
            {'R-5b reflected band / fabric = direct-view materials (black rubber GGX, CSP cloth input; section 233)','R5_MATERIALS'},
            {'  + fabric fleece detail (E-1 txDetail / txNormalDetail tiles; section 235)','R5_FABRIC_DETAIL'},
            {'R-3 exterior through the escaping reflected rays (cubemap; section 227)','EXTERIOR'}}) do
            local key='RAIN_VISOR_OPTICS_'..item[2];local on=r[key]~=false
            if ui.checkbox(item[1],on) then r[key]=not on;changed=true end
        end
        for _,s in ipairs({{'  manual pupil','PUPIL_MM',1,8,'%.1f mm',3},{'  min pupil','PUPIL_MIN_MM',1,8,'%.1f mm',2},
            {'  max pupil','PUPIL_MAX_MM',1,9,'%.1f mm',7},{'  luminance scale (game -> cd/m2)','PUPIL_LUM_SCALE',1,5000,'%.0f',200},
            {'  constriction time','PUPIL_TAU_CONSTRICT',.05,2,'%.2f s',.3},{'  dilation time','PUPIL_TAU_DILATE',.2,20,'%.1f s',3},
            {'  lens blur scale','LENS_SCALE',0,3,'%.2f',1},{'  reflection focus (0 = infinity; re-bakes)','LENS_FOCUS_M',0,1,'%.3f m',0},{'  shell inside albedo','FRAME_BACK_ALBEDO',0,.3,'%.3f',.03},{'  bounce entry (mean traced sun x k)','BOUNCE_ENTRY_K',0,16,'%.1f',4},{'  R-5a environment gain (1 = physical)','ENV_GAIN',0,4,'%.2f',1},{'  R-5a engine ambient (x ksAmbient, as the direct view)','ENGINE_AMBIENT',0,2,'%.2f',1},{'  R-5c environment colour (0 = engine ambient colour, 1 = cubemap / sky)','ENV_CHROMA',0,1,'%.2f',.35},{'  R-5c environment blur (cubemap mip of the SH projection)','ENV_SH_MIP',2,8,'%.1f',5},{'  R-5b fabric fleece normal (x E-1 strength; re-bakes)','R5_FABRIC_NORMAL',0,3,'%.2f',1},{'  exterior gain','EXTERIOR_GAIN',0,4,'%.2f',1},{'  exterior cubemap mip','EXTERIOR_MIP',0,6,'%.1f',0},{'  external sun: ignore occluders nearer than','SUN_NEAR_SKIP',0,1,'%.2f m',.35},
            {'  screen shadow ray length','SS_RANGE',.3,6,'%.1f m',2},{'  screen shadow thickness','SS_THICKNESS',.02,.6,'%.2f m',.15},{'  roughness floor','LENS_ROUGH_PX',1,16,'%.1f px',1},
            {'  blur taps','LENS_TAPS',4,48,'%.0f',24},{'  lens smoothing (sigma)','LENS_SMOOTH_PX',1,96,'%.0f px',32},
            {'  housing depth tolerance','DEPTH_TOLERANCE',.001,.02,'%.3f m',.004},{'  miss classify range','CLASS_RANGE',.1,1,'%.2f m',.4}}) do
            local key='RAIN_VISOR_OPTICS_'..s[2]
            local value,edit=ui.slider(s[1],r[key] or s[6],s[3],s[4],s[5])
            if edit then r[key]=s[2]=='LENS_TAPS' and math.floor(value+.5) or value;changed=true end
        end
        if stack.ui() then changed=true end   -- R-2' (section 226)
        if self.pupilInfo then
            ui.text(string.format('  pupil %.2f mm (target %.2f) | adapting L %.4f game = %.1f cd/m2',self.pupilInfo.pupil,
                self.pupilInfo.target,self.pupilInfo.lum,self.pupilInfo.lum*(r.RAIN_VISOR_OPTICS_PUPIL_LUM_SCALE or 200)))
        end
        ui.text('  lens: '..(self:lensActive() and 'active' or ('waiting: '..(self.lensWait or (self.ready and 'lens bake' or 'reflection bake')))))
        ui.sameLine()
        if ui.button('Rebuild lens') then self.lensReady=false;self.lensCov=nil;self.lensBlurDone=false end
        ui.textWrapped('Debug: 0 final / 1 IDs / 2 AO / 3 SH / 10 HDR radiance / 12 HDR reflection / 13 HDR ghosts + exterior / 15 ambient fill / 17 external ghost x100 / 18 ghost separation (R px / 64, G ratio x100) / 20 misses: glass orange, opening cyan, range red, incomplete magenta, hits grey, hits seen through the visor blue (darker = lower transmission) / 21 lens blur size (major px / 64) / 22 lens direction (hue) + anisotropy / 23 pupil (mm / 8) / 24 composite rejection: red housing depth, yellow outside bake, magenta glass distance mismatch, green valid / 25 hit face: yellow frame front, red frame back, purple other back / 26 reflected sun: R final, G helmet / near (BVH x SS ray), B world shadow (map, or probe) / 27 global external sun: R full, G track raycast / 28 stack LUT (x4) / 29 exterior radiance / 30 exterior weight / 31 world shadow cascade (0 red, 1 green, 2 blue, 3 yellow, none grey; dark = shadow) / 32 frame / band environment gloss x4 (section 238) / 33 reflection contrast over the background (white = 10 %, red = above; section 241) / 34 lamp ghost boxes: green outlines = lamp regions sent to the shader, over the ghost x100 (section 250c). Other numbers are unused.')
        ui.textWrapped('Cached E1 uses geometric INT normals. Ghosts: own toggle (section 245). Zero reflection, double-image and Final effect gains bypass the additional draw. Scratch / dust moved to the COAT layer (S1).')
        if self.w then
            ui.text(string.format('Actual bake: %dx%d | %d MIPs | buffers ~%.0f MiB',self.w,self.h,self.mips,
                self.w*self.h*(36+32+8*4/3)/1048576))
        end
        -- section 175: the housing lighting / material controls moved out of this glass (INT_FX) UI into the housing mesh
        -- editors (KN5 tab -> "Click to Edit" on BAND_INNER / BODY_FABRIC_TRACE / DRIVER_BALAKLAVA): common lighting is
        -- shown in each of them, texture keys only on their own mesh
        ui.separator()
        ui.textWrapped('Housing lighting (H1 / H2a / E-A) and housing materials (E-1 fabric, balaclava, H2b): KN5 tab -> "Click to Edit" on E1BAND / E1FABRIC / KN5BALA.')
        if ui.button('Rebake cached optics') then
            self:disposeBake();self.pendingKey=nil;self.pendingParts=nil;self.completedKey=nil
            if d.recheck then d.recheck() end
        end
        ui.textWrapped(self.error or self.status)
        ui.text(string.format('Bake starts: %d | completed: %d | progress: %d/44',self.bakes,self.completedBakes,self.step))
        ui.text(string.format('Composite draws: %d | last tier: %s',self.draws,tostring(self.drawTier or '-')))
        if self.ghostLampStatus then ui.text(self.ghostLampStatus..(self.ghostLampFrame and (' | '..self.ghostLampFrame) or '')) end   -- section 250
        ui.textWrapped('Last cache change: '..(self.lastInvalidation or 'None'))
        ui.textWrapped(self.shadowStatus or 'Sun visibility pending')
        if self.ready and ui.button('Read lighting diagnostics') then self.statsRequested=true end
        if self.statsPending or self.statsRequested then ui.text('Lighting diagnostics pending') end
        if self.statsError then ui.textWrapped('Lighting diagnostics: '..self.statsError) end
        if self.stats then
            local s=self.stats
            ui.text(string.format('Sampled hit %.1f%% | AO %.3f | SH %.3f | external sun %.3f',s[1]*100,s[2],s[3],s[4]))
            ui.text(string.format('HDR mean: scene %.3f | hit radiance %.3f',s[5],s[6]))
            ui.text(string.format('Hit radiance MIP 1 / 2 / 4: %.3f / %.3f / %.3f',s[7],s[8],s[9]))
            if s[11] then   -- section 247c
                local key=s[12] or 0
                ui.text(string.format('Scene: mean %.4g | robust %.4g | log key %.4g | brightest block %.4g',s[5],s[11],key,s[13] or 0))
                ui.text(string.format('Scene: centre px %.4g (%.2fx key) | bad blocks %d/16',
                    s[14] or 0,(s[14] or 0)/math.max(key,1e-6),math.floor((s[15] or 0)+.5)))
            end
        end
        if changed then d.dirty() end
    end
    -- section 175: housing UI, drawn in the material editor of each housing mesh (realvisor.lua drawMaterialEditorWindow).
    -- Common lighting (shared keys, same values whichever mesh shows them) + the texture keys of that mesh only.
    local function uiSlider(label,key,lo,hi,fmt,def,isInt)
        local cur=r[key];if cur==nil then cur=def or 0 end
        local v,edit=ui.slider(label,cur,lo,hi,fmt)
        if edit then r[key]=isInt and math.floor(v+.5) or v;return true end
        return false
    end
    local function uiCheck(label,key,defOn)
        local on;if defOn then on=r[key]~=false else on=r[key]==true end
        if ui.checkbox(label,on) then r[key]=not on;return true end
        return false
    end
    local HOUSING={BAND_INNER=true,BODY_FABRIC_TRACE=true,DRIVER_BALAKLAVA=true}
    function st:isHousingMesh(name) return HOUSING[name]==true end
    -- section 176: the reason the KN5 material's legacy parameters do not apply (nil = they apply)
    function st:legacyReplaced(name)
        local c=cspState[name]
        if c then return 'E-1 replaced the shader with nePBR_MultiMap_Cloth ('..tostring(c.shader or 'nePBR_MultiMap_Cloth')..')' end
        return nil
    end
    function st:housingCommonUI()
        local L='RAIN_VISOR_LAYER_';local c=false
        ui.text('H1 opening fill (sky / car light through the visor opening; bake shared by H2a / E-A1; section 114)')
        c=uiCheck('Opening fill',L..'H1_FILL',true) or c
        for _,s in ipairs({{'  fill gain (test range)','H1_GAIN',0,50,'%.2f'},{'  environment blur (cubemap mip)','H1_MIP',0,8,'%.1f'},
            {'  sky gloss (frame) gain','H1_SPEC',0,4,'%.2f'},{'  sky gloss (rubber band) gain','H1_SPEC_BAND',0,20,'%.2f'},
            {'  band normal map strength (0 = off; KN5 crease / end caps)','BAND_NM',0,3,'%.2f'},
            {'  band gloss sharpness: cubemap mip (-1 = from ksSpecularEXP, 1.2)','BAND_GLOSS_MIP',-1,6,'%.1f'},{'  gloss visibility sharpness','H1_VIS_K',.5,6,'%.2f'},
            {'  bent-normal share','H1_BENT',0,1,'%.2f'},{'  albedo gamma (1 = CSP txDiffuse as stored)','H1_GAMMA',1,2.2,'%.2f'},
            {'  bake frustum widening (rebakes)','H1_WIDEN',1,2.5,'%.2f'},{'  direct bake trace range (m, rebakes)','H1_RANGE',.12,1,'%.2f'}}) do
            c=uiSlider(s[1],L..s[2],s[3],s[4],s[5]) or c
        end
        c=uiCheck('  band normal map: flip Y',L..'BAND_NM_FLIP_Y',false) or c
        c=uiCheck('  band rubber material (black albedo + rough GGX sun; off = native 13 % grey + Blinn 63)',L..'BAND_MAT',true) or c
        c=uiSlider('    band albedo (native = 0.13)',L..'BAND_ALBEDO',0,.2,'%.3f',.045) or c
        c=uiSlider('    band roughness (GGX)',L..'BAND_ROUGH',.05,1,'%.2f',.09) or c
        c=uiSlider('    band F0',L..'BAND_F0',.01,.1,'%.3f',.04) or c
        c=uiCheck('  screen-space gloss: current frame along the reflection (night lights / billboards; cubemap off-screen; section 237)',L..'SS_GLOSS',true) or c
        c=uiSlider('    blur: mip bias over the cubemap mip',L..'SS_MIP_BIAS',-2,5,'%.1f',1.5) or c
        c=uiSlider('    gain',L..'SS_GAIN',0,4,'%.2f',1.0) or c
        c=uiSlider('    near cut (m; closer pixels = helmet / cockpit -> cubemap)',L..'SS_MIN_DEPTH',.2,10,'%.1f',1.5) or c
        c=uiSlider('    screen edge fade',L..'SS_EDGE',.01,.3,'%.2f',.08) or c
        ui.text('    screen-space source: '..tostring(self.ssStatus or 'off'))
        c=uiSlider('  debug: 0 off / 1 fill only / 2 AO, refl vis, open / 3 coverage reasons / 4 H2 sun vis / 5 H2b / 6 sky gloss only / 7 band normal map / 8 screen-space share',L..'H1_DEBUG',0,8,'%.0f',0,true) or c
        ui.text(string.format('  interior bake %s (%d/42) | fill draws %d%s',self.fillReady and 'ready' or 'pending',self.fillStep or 0,
            self.fillDraws or 0,self.fillError and (' | '..self.fillError) or ''))
        ui.separator();ui.text('H2a housing sun (BVH helmet visibility; section 122)')
        c=uiCheck('H2 sun: helmet-shadowed sun (fill meshes; buffer also feeds E-A1)',L..'H2_SUN',true) or c
        c=uiCheck('  engine sun off on fill meshes (uncheck = A/B double sun)',L..'H2_NATIVE_SUN_OFF',true) or c
        -- section 234: night handover (the engine's dynamic lights need the native ksDiffuse)
        c=uiCheck('  night handover: low sun -> engine terms back (dynamic lights; section 234)',L..'H2_NIGHT_HANDOVER',true) or c
        c=uiSlider('    sun luminance: engine only at / below',L..'H2_NIGHT_LUM_LO',0,2,'%.3f') or c
        c=uiSlider('    sun luminance: ours only at / above',L..'H2_NIGHT_LUM_HI',0,5,'%.3f') or c
        c=uiSlider('  engine ambient keep on fill meshes (x ksAmbient; H1 fill = occluded ambient; section 236)',L..'H2_AMBIENT_KEEP',0,1,'%.2f') or c
        ui.text(string.format('    now: sun luminance %.3f -> our share %.2f, native terms x %.2f',self.sunLum or -1,
            self.sunShareValue or 1,self.nativeSunOff and 1-(self.sunShareValue or 1) or 1))
        -- section 239: N-1 night occlusion
        c=uiCheck('  night occlusion: native housing x opening visibility at night (map ambient lights; section 239)',L..'NIGHT_OCC_ON',true) or c
        c=uiSlider('    strength',L..'NIGHT_OCC',0,1,'%.2f',1) or c
        c=uiSlider('    opening AO for full light (lower = more stays lit)',L..'NIGHT_OCC_REF',.05,1,'%.2f',.5) or c
        c=uiSlider('    floor (closed interior keeps this share)',L..'NIGHT_OCC_FLOOR',0,1,'%.2f',.1) or c
        c=uiCheck('    debug: R factor / G visibility / B night weight (opaque)',L..'NIGHT_OCC_DEBUG',false) or c
        ui.text(string.format('    night weight %.2f, draws %d%s',self.nightWeightValue or 0,self.nightDraws or 0,
            self.nightError and (' | '..self.nightError) or ''))
        for _,s in ipairs({{'  sun gain','H2_SUN_GAIN',0,4,'%.2f'},{'  specular gain (native Blinn)','H2_SPEC',0,2,'%.2f'},
            {'  penumbra cone','H2_SUN_SOFT_DEG',0,6,'%.1f deg'},{'  temporal blend','H2_SUN_BLEND',.05,1,'%.2f'},
            {'  history reset angle','H2_SUN_RESET_DEG',.5,15,'%.1f deg'},{'  buffer scale (of the bake; cost ~ scale^2)','H2_SUN_SCALE',.1,1,'%.2f'},
            {'  ray normal offset','H2_SUN_OFFSET',0,.006,'%.4f m'}}) do
            c=uiSlider(s[1],L..s[2],s[3],s[4],s[5]) or c
        end
        c=uiSlider('  update interval','RAIN_VISOR_LAYER_H2_SUN_INTERVAL',1,8,'%.0f frames',1,true) or c
        ui.textWrapped('  '..(self.sunVisStatus or 'H2 sun pending'))
        -- section 182: matching two setups by eye is unreliable; store one and read the difference while moving
        if self.sunVisLight then
            if ui.button('  store helmet-space sun + camera as reference') then
                self.sunRef=self.sunVisLight:clone();self.sunRefCam=self.sunVisCam and self.sunVisCam:clone()
            end
            if self.sunRef then
                local ang=math.deg(math.acos(math.max(-1,math.min(1,self.sunRef:dot(self.sunVisLight)))))
                local cm=(self.sunRefCam and self.sunVisCam) and (self.sunVisCam-self.sunRefCam):length()*100 or -1
                ui.sameLine();ui.text(string.format('reference: sun %.1f deg off, camera %.1f cm off (helmet space)',ang,cm))
            end
        end
        ui.separator();ui.text('E-A1 sun fill on the E-1 meshes: engine-shadowed sun added back (BVH x far occluders - engine; section 169)')
        c=uiCheck('E-A1 (needs H1 opening fill + H2 sun)',L..'EA1',false) or c
        c=uiSlider('  gain##ea1Gain',L..'EA1_GAIN',0,3,'%.2f',1) or c
        c=uiSlider('  far-occluder probe distance (m, 0 = off)',L..'EA1_FAR',0,1,'%.2f',.35) or c
        -- section 242 (E-A1b)
        c=uiCheck('  remove the engine sun where the helmet shades the cloth (multiply; section 242)',L..'EA1_LEAK',true) or c
        c=uiSlider('    ambient / other light vs full sun (keeps shade from going black)',L..'EA1_LEAK_AMBIENT',.02,1,'%.2f',.25) or c
        c=uiSlider('    strength (x day weight)',L..'EA1_LEAK_GAIN',0,1,'%.2f',1) or c
        c=uiSlider('  debug: 0 off / 1 R BVH G engine B far / 2 added light / 3 fibre structure / 4 L1 scatter / 5 R leak factor G added',L..'EA1_DEBUG',0,5,'%.0f',0,true) or c
        c=uiCheck('  E-A2: follow each mesh\'s normal detail / occlusion (off = smooth cloth, A/B)',L..'EA2',true) or c
        c=uiCheck('  E-A2: flip detail normal Y',L..'EA2_FLIP_Y',false) or c
        c=uiSlider('  E-A2 normal strength (x mesh detail intensity x 0.5)',L..'EA2_NORMAL',0,4,'%.2f',1) or c
        c=uiSlider('  E-A2 occlusion (txNormalDetail B)',L..'EA2_OCCLUSION',0,1,'%.2f',1) or c
        c=uiSlider('  E-A2 sheen N.V floor (rim)',L..'EA2_NV_FLOOR',0,1,'%.2f',.25) or c
        ui.textWrapped('  '..(self.ea1Status or 'E-A1: off'))
        -- section 186: L1 bounce light, drawn in the E-A1 pass (needs E-A1 on)
        ui.separator();ui.text('L1 helmet bounce light: sun entering the opening, bounced by face / balaclava / fabric (section 186)')
        c=uiCheck('L1 scatter (in the E-A1 pass)',L..'L1',false) or c
        if r[L..'L1']==true then
            c=uiSlider('  gain##l1Gain',L..'L1_GAIN',0,10,'%.2f',1) or c
            c=uiSlider('  cavity closure (share of bounced light kept inside)',L..'L1_CLOSURE',0,.95,'%.2f',.6) or c
            c=uiSlider('  interior area (m2; bounce spread over it)',L..'L1_AREA',.1,1,'%.2f',.44) or c
            c=uiSlider('  mean interior albedo (multi-bounce)',L..'L1_RHO_MEAN',0,.5,'%.2f',.11) or c
            c=uiSlider('  albedo: face (skin, warm)',L..'L1_RHO_FACE',0,.6,'%.2f',.3) or c
            c=uiSlider('  albedo: balaclava',L..'L1_RHO_BALA',0,.6,'%.2f',.12) or c
            c=uiSlider('  albedo: fabric',L..'L1_RHO_FABRIC',0,.6,'%.2f',.08) or c
            c=uiSlider('  albedo: rubber band',L..'L1_RHO_RUBBER',0,.6,'%.2f',.04) or c
            c=uiSlider('  E-A1 debug 4 gain',L..'L1_DEBUG_GAIN',1,100,'%.0f',10) or c
        end
        ui.textWrapped('  '..(self.l1Status or 'L1: off'))
        ui.separator();ui.text('E-A0 engine sun visibility debug (cascade shadow array; section 165)')
        c=uiSlider('  debug: 0 off / 1 R vis G N.L / 2 cascade / 3 inside 0-1-2 / 4 shadowTex0',L..'EA_DEBUG',0,4,'%.0f',0,true) or c
        c=uiSlider('  bias multiplier (also E-A1)',L..'EA_BIAS',0,4,'%.2f',1) or c
        c=uiCheck('  two-sided N.L',L..'EA_TWO_SIDED',false) or c
        c=uiSlider('  shadow position: 0 PosC / 1 + camera / 2 + shifted camera',L..'EA_WORLD_POS',0,2,'%.0f',1,true) or c
        ui.textWrapped('  '..((r.RAIN_VISOR_LAYER_EA_DEBUG or 0)>0 and self.eaStatus or 'E-A0: off'))
        ui.separator();ui.text('H2b fleece / knit (fill-pass fabric when E-1 is off; section 126) -- shared look')
        c=uiCheck('H2b (needs the H2 sun)',L..'H2B',true) or c
        for _,s in ipairs({{'  texture contrast','H2B2_CONTRAST',0,2,'%.2f'},{'  clump bump','H2B2_BUMP',0,1.5,'%.2f'},{'  fuzz glow (x1.2)','H2B2_FUZZ',0,4,'%.2f'},
            {'  strand glints (x4)','H2B2_GLINT',0,4,'%.2f'},{'  backlit strands (x0.8)','H2B2_FORWARD',0,4,'%.2f'}}) do
            c=uiSlider(s[1],L..s[2],s[3],s[4],s[5]) or c
        end
        return c
    end
    local function e1MaterialUI(self,name)
        local P='RAIN_VISOR_LAYER_'..MESH_KEY[name];local c=false
        local function sl(label,key,lo,hi,fmt,def) c=uiSlider(label,P..key,lo,hi,fmt,def) or c end
        local fabric=name=='BODY_FABRIC_TRACE'
        if fabric then
            c=uiCheck('E-1: engine draws the fabric with the CSP cloth shader (A/B vs H2b)','RAIN_VISOR_LAYER_CSP_CLOTH',false) or c
            c=uiCheck('  E-1b: flat base normal (drop the projection-baked txNormal)',P..'CLEAN_NORMAL',true) or c
        else
            c=uiCheck('E-1: engine draws the balaclava with the CSP cloth shader (authored knit texture kept)','RAIN_VISOR_LAYER_CSP_BALAKLAVA',false) or c
            c=uiCheck('  flat base normal (off = keep the authored txNormal)',P..'CLEAN_NORMAL',false) or c
        end
        c=uiCheck('  neutral txMaps (authored txMaps B scales reflectance / sheen)',P..'NEUTRAL_MAPS',true) or c
        local det=math.floor((mk(name,'DETAIL',0))+.5)
        if ui.button('  fuzz / detail normal: '..(CSP_DETAIL[det] or '?')) then r[P..'DETAIL']=(det+1)%3;c=true end
        if fabric then
            local inputSet=math.floor((mk(name,'INPUT',0))+.5)
            local SETS={[0]='authored (+ E-1b options)','ours v3 (strands; read as snakeskin)','ours v4 cotton clumps (section 135)'}
            if ui.button('  E-1c input set: '..(SETS[inputSet] or '?')) then r[P..'INPUT']=(inputSet+1)%3;c=true end
            if inputSet>=1 then
                sl('    input albedo (flat txDiffuse)','INPUT_ALBEDO',0,1,'%.3f',.125)
                sl('    diffuse alpha (detail mask test: 0 / 1)','DIFFUSE_ALPHA',0,1,'%.2f',0)
            end
        end
        sl('  brightness (ksDiffuse)','BRIGHTNESS',0,1,'%.3f',.3)
        local cs=mk(name,'COLOR_SOURCE',1)
        local v,edit=ui.slider('  colour source (0.1 raw / 1 normalised)',cs,.1,1,'%.1f')
        if edit then r[P..'COLOR_SOURCE']=v<.55 and .1 or 1;c=true end
        sl('  reflectance','REFLECTANCE',0,1,'%.2f',.5)
        sl('  smoothness','SMOOTHNESS',0,1,'%.2f',0)
        sl('  sheen colour (grey; fuzz)','SHEEN',0,3,'%.2f',1)
        sl('  subsurface (warm)','SUBSURFACE',0,1,'%.2f',0)
        sl('  detail scale (tiles / UV)','DETAIL_SCALE',2,80,'%.1f',fabric and 18 or 21)
        sl('  detail intensity','DETAIL_INTENSITY',0,3,'%.2f',1)
        if fabric then sl('  flat albedo (0 = authored txDiffuse)','FLAT_ALBEDO',0,1,'%.3f',0) end
        if not fabric then
            ui.text('E-A1 on the balaclava')
            c=uiCheck('  draw E-A1 here',P..'EA1',true) or c
            -- section 185: thick sewn wool, from the authored knit maps (texture/GLASS/E1_GEOMETRY, = the KN5's)
            c=uiCheck('  knit wool (authored txDiffuse / txNormal; off = flat albedo)',P..'EA_KNIT',true) or c
            if mk(name,'EA_KNIT',true)==true then
                sl('    tone gain (x brightness above)','EA_KNIT_GAIN',0,3,'%.2f',.48)
                sl('    knit normal strength','EA_KNIT_NORMAL',0,3,'%.2f',1.57)
                c=uiCheck('    flip knit normal Y',P..'EA_KNIT_FLIP_Y',false) or c
                sl('    stitch cavity (dark rows between loops)','EA_KNIT_CAVITY',0,1,'%.2f',.6)
                sl('    yarn wrap (light inside the thick yarn)','EA_KNIT_WRAP',0,1,'%.2f',.24)
                sl('    fibre fuzz (grazing rim)','EA_KNIT_FUZZ',0,2,'%.2f',.26)
                c=uiCheck('    add the fleece detail on top (fuzz over the knit)',P..'EA_FLEECE',true) or c
            else
                sl('    E-A1 flat albedo','EA_ALBEDO',0,.5,'%.3f',.05)
            end
        end
        ui.text('H2b (when E-1 is off on this mesh)')
        local H=fabric and 'FABRIC' or 'BALAKLAVA'
        c=uiSlider('  H2b albedo','RAIN_VISOR_LAYER_H2B2_ALBEDO_'..H,.005,.25,'%.3f',fabric and .035 or .045) or c
        c=uiSlider('  H2b fibre scale (tiles / UV)','RAIN_VISOR_LAYER_H2B2_SCALE_'..H,4,60,'%.1f',fabric and 18 or 21) or c
        ui.textWrapped('  '..(self.cspStatus or 'E-1 CSP cloth: off'))
        return c
    end
    local showCommon={}
    function st:housingUI(name)
        if not HOUSING[name] then return end
        ui.text('Housing lighting / material (RealVisor runtime keys, section 175)')
        if not self:bakeWanted() then ui.textWrapped('Opening fill is off: H2a / E-A1 need its bake.') end   -- 276
        local changed=false
        if name=='BAND_INNER' then
            ui.textWrapped('Band: lit by the common H1 opening fill / H2a sun below; its texture is the KN5 material above.')
        else
            ui.separator();ui.text(name=='BODY_FABRIC_TRACE' and 'Fabric material (this mesh only; CSP_* keys)' or 'Balaclava material (this mesh only; BALA_* keys)')
            changed=e1MaterialUI(self,name) or changed
        end
        ui.separator()
        if ui.checkbox('Show common housing lighting (H1 / H2a / E-A; shared by all housing meshes)',showCommon[name]==true) then
            showCommon[name]=not showCommon[name]
        end
        if showCommon[name] then changed=self:housingCommonUI() or changed end
        if changed then d.dirty() end
    end
    return st
end
