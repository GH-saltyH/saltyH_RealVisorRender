------------------------------------------------------------
-- Real Visor Overlay
local strDisplayName = 'Real Visor Overlay'
local strAppNameInternal = 'RealVisor'
-- Version: 0.10.0
local strVersion= '0.11.0'
local appNameDebug = '[RealVisor_v' .. strVersion .. ']'

------------------------------------------------------------
-- LEGACY-0 (docs/RAINFX_LEGACY_REMOVAL_PLAN.md, stage 0): execution trace. Counts every Lua function entry by
-- source:linedefined (local functions and module functions included) through debug.sethook('call'). Dev only:
-- the hook costs CPU on every call. Armed by the flag file tmp/legacy_trace.on, so load-time code is recorded too
-- (RainFX tab -> 'Legacy trace'). Saved as tmp/legacy_trace_<time>_<label>.txt; docs/tools/legacy_trace_report.py
-- merges the files and lists the functions never entered. Off (no flag file): this block costs one fileExists.
------------------------------------------------------------
RV_TRACE = { on = false, counts = {}, calls = 0, folder = ac.getFolder(ac.FolderID.ScriptOrigin) }   -- global
RV_TRACE.flag = RV_TRACE.folder .. '/tmp/legacy_trace.on'
RV_TRACE.start = function()
    if not (debug and debug.sethook and debug.getinfo) then RV_TRACE.status = 'debug.sethook unavailable'; return end
    local counts, getinfo = RV_TRACE.counts, debug.getinfo
    debug.sethook(function()
        local i = getinfo(2, 'S')
        if i and i.what == 'Lua' then
            local k = i.source .. ':' .. i.linedefined
            counts[k] = (counts[k] or 0) + 1
        end
    end, 'c')
    RV_TRACE.on = true; RV_TRACE.t0 = os.time(); RV_TRACE.status = 'recording'
end
RV_TRACE.stop = function()
    if debug and debug.sethook then debug.sethook() end
    RV_TRACE.on = false; RV_TRACE.status = 'stopped'
end
RV_TRACE.save = function(label)
    local name = string.format('%s/tmp/legacy_trace_%s_%s.txt', RV_TRACE.folder, os.date('%Y%m%d_%H%M%S'),
        (label or 'session'):gsub('[^%w_%-]', '_'))
    local f = io.open(name, 'wb')
    if not f then RV_TRACE.status = 'cannot write ' .. name; return end
    local n = 0
    for k, c in pairs(RV_TRACE.counts) do f:write(c, '\t', k, '\n'); n = n + 1 end
    f:close()
    RV_TRACE.status = string.format('saved %d functions -> %s', n, name)
end
if io.fileExists(RV_TRACE.flag) then RV_TRACE.start() end

------------------------------------------------------------
-- PERF-1 PROFILER (docs/RAINFX_V2_PERF.md). Every render.on / render.onSceneReady callback registered by this
-- script, script.update and windowMain are timed while profiling is on (RainFX tab -> 'Performance profile';
-- Render Stats shows 'RV <event> L<line>' with CPU and GPU). Off: one boolean test per callback.
------------------------------------------------------------
RV_PROF = { on = false, cpu = {}, order = {}, depth = 0 }   -- global: the main chunk is near the 200-local limit
RV_PROF.add = function(tag, ms)
    local e = RV_PROF.cpu[tag]
    if not e then e = { ms = 0, acc = 0, peak = 0 }; RV_PROF.cpu[tag] = e; RV_PROF.order[#RV_PROF.order + 1] = tag end
    e.acc = e.acc + ms
end
RV_PROF.frame = function()
    for _, e in pairs(RV_PROF.cpu) do
        e.ms = e.ms * 0.95 + e.acc * 0.05
        e.peak = math.max(e.peak * 0.995, e.acc)
        e.acc = 0
    end
end
do
    local origOn, origReady = render.on, render.onSceneReady
    local serial = 0
    local function label(kind, fn)
        serial = serial + 1
        local gi = debug and debug.getinfo
        local ok, info = false, nil
        if gi then ok, info = pcall(gi, fn, 'S') end
        local line = ok and type(info) == 'table' and info.linedefined or serial
        return string.format('RV %s L%d', kind, line)
    end
    local function wrap(tag, fn)
        return function(...)
            if not RV_PROF.on then return fn(...) end
            local t0 = os.preciseClock()
            local a, b, c
            if RV_PROF.depth == 0 and render.measure then
                RV_PROF.depth = 1
                local ok, err = pcall(render.measure, tag, function(...) a, b, c = fn(...) end, ...)
                RV_PROF.depth = 0
                if not ok then error(err) end
            else
                a, b, c = fn(...)
            end
            RV_PROF.add(tag, (os.preciseClock() - t0) * 1000)
            return a, b, c
        end
    end
    render.on = function(ev, fn, ...) return origOn(ev, wrap(label(tostring(ev), fn), fn), ...) end
    render.onSceneReady = function(fn, ...) return origReady(wrap(label('sceneReady', fn), fn), ...) end
end
--
-- Author: saltyH
-- CSP Target: 0.3.0-preview477+
--
-- Tested on AC 1.16 / CSP 0.3.0-preview542
--
-- Focus:
-- v0.8.0 RainFX2 drops / tails, visor optics (V-D defocus, E7 reflections, ghosts), housing lighting
-- v0.6.0 Custom Shader 
--  RainFX, RenderPass Improvements (Newer upscaler compatible)
------------------------------------------------------------

------------------------------------------------------------
-- Persistent settings
------------------------------------------------------------

local scriptSettings = ac.INIConfig.scriptSettings()


--------------------------------------------------------
-- Path
--------------------------------------------------------
local appFolder = 
    ac.dirname()
    -- ac.getFolder(ac.FolderID.ACApps) .. '/lua/realvisor/'


    --------------------------------------------------------
    -- Path: Textures
    --------------------------------------------------------
    
    local textureRainSurfaceNormal = appFolder .. '/texture/RAINFX_ObjNormal_BoundaryMask.dds'
    local textureRainBoundaryMask = appFolder .. '/texture/RAINFX_ObjNormal_BoundaryMask.dds'
    -- Script-global table avoids the LuaJIT limit on chunk-level locals.
    rainDynamicSceneCopyState = {}
    -- Main-camera hooks must not run inside our offscreen GeometryShots.
    -- Restore the scope on pending and error exits as well as successful draws.
    rainDynamicSceneCopyState.captureUpdate=function(shot,...)
        local st=rainDynamicSceneCopyState
        st.offscreenCaptureActive=(st.offscreenCaptureActive or 0)+1
        local ok,result=pcall(shot.update,shot,...)
        st.offscreenCaptureActive=st.offscreenCaptureActive-1
        if not ok then error(result) end
        return result
    end
    rainDynamicSceneCopyState.loadRuntimeModule=function(name)
        local st=rainDynamicSceneCopyState
        st.moduleFactories=st.moduleFactories or {};st.moduleErrors=st.moduleErrors or {}
        if st.moduleFactories[name] then return st.moduleFactories[name] end
        if st.moduleErrors[name] then return nil,st.moduleErrors[name] end
        local ok,factory=pcall(dofile,appFolder..'/'..name)
        if not ok or type(factory)~='function' then
            local message='Required runtime module '..name..': '..tostring(factory)
            st.moduleErrors[name]=message;ac.warn(appNameDebug..' '..message)
            return nil,message
        end
        st.moduleFactories[name]=factory;return factory
    end
    -- A simulation frame can contain more than one rendered view (captures,
    -- VR eyes, pause/redraw). Completion belongs to a main view, not sim.frame.
    rainDynamicSceneCopyState.beginMainView=function()
        local st=rainDynamicSceneCopyState
        if (st.offscreenCaptureActive or 0)>0 then return end
        local sim=ac.getSim();if not sim then return end
        local size=render.getRenderTargetSize()
        st.mainViewSerial=(st.mainViewSerial or 0)+1
        st.mainViewFrame=sim.frame;st.mainViewW=math.floor(size.x);st.mainViewH=math.floor(size.y)
        st.mainViewKey=table.concat({sim.frame,st.mainViewSerial,st.mainViewW,st.mainViewH},':')
    end
    rainDynamicSceneCopyState.renderViewKey=function()
        local st=rainDynamicSceneCopyState
        if (st.offscreenCaptureActive or 0)>0 then return nil end
        local sim=ac.getSim();if not sim then return nil end
        local size=render.getRenderTargetSize();local w,h=math.floor(size.x),math.floor(size.y)
        if st.mainViewFrame==sim.frame then
            if w~=st.mainViewW or h~=st.mainViewH then
                st.viewSkipReason='Different render target: '..w..'x'..h;return nil
            end
            st.viewSkipReason=nil;return st.mainViewKey
        end
        -- RainFX v2 rev20 crash guard: a view rendered before this frame's main view (car mirrors,
        -- another car's windscreen pass) with a different target size must not re-create the
        -- full-res glass source canvases (dispose/re-create churn while still bound).
        if st.mainViewW and (w~=st.mainViewW or h~=st.mainViewH) then
            st.viewSkipReason='Untracked view with another target size: '..w..'x'..h;return nil
        end
        return table.concat({sim.frame,'untracked',w,h},':')
    end
    render.on('main.track.opaque',rainDynamicSceneCopyState.beginMainView)

    
    --------------------------------------------------------
    -- Path: Settings
    --------------------------------------------------------
    
    local settingsFile = 
    appFolder .. '/settings.ini'

    local MESH_VISIBILITY_SECTION = 'MESH_VISIBILITY'

    -- Forward declaration: profile persistence and KN5 setup share the same
    -- mesh descriptors defined in the material-editor section below.
    local MATERIAL_EDITORS
    
    
    --------------------------------------------------------
    -- Path: Shaders
    --------------------------------------------------------
    
    local shaders = {

        -- LEGACY-2: RAINFXVISOR (rainVisorScreen) and RAINFXDYNAMICDROP (rainVisorDynamicDrop) went with v1
        {
            ID = 'RAINFXVISORLAYER',
            PATH = appFolder .. '/shaders/rainVisorLayer.hlsl',
            LOADED = false,
            HLSL = nil,
        },
    }
        

local cfg = scriptSettings:mapConfig({

    --------------------------------------------------------
    -- Active profile
    --------------------------------------------------------

    GENERAL = {
        ACTIVE = 1,
        ENABLE = 1,
    },


    --------------------------------------------------------
    -- Profile 1
    --  Real World Aspect        -- F1 TV Visor Cam
    --  46 Inch 16:9             -- 46 Inch 16:9    
    --  FOV (vertical) 51.03°,   -- FOV 39°
    --  Eye distance 60cm        -- 60cm
    --------------------------------------------------------

    PROFILE_1 = {
        PITCH = 1.5600,
        YAW   = 0.0000,
        ROLL  = 0.0000,

        OFFSET_X = 0.0000,
        OFFSET_Y = 0.0433,
        OFFSET_Z = -0.0792,

        SCALE = 1.0000,

        NEARCLIP = 0.0031,
        
        ENABLE_MOTION   = 1,
        
        MOTION_GAIN_X   = 0.00009,
        MOTION_GAIN_Y   = 0.00006,
        MOTION_GAIN_Z   = 0.00007,
        
        MOTION_SMOOTHING = 30.0,
        MOTION_SHARPNESS = 1.11,
        
        MOTION_LIMIT_X  = 0.025,
        MOTION_LIMIT_Y  = 0.020,
        MOTION_LIMIT_Z  = 0.020,        

        HIDE_DRIVER_HELMET = 1,
    },


    --------------------------------------------------------
    -- Profile 2
    --  F1 TV Visor Cam
    --  46 Inch 16:9    
    --  FOV 45°
    --  60cm    
    --------------------------------------------------------

    PROFILE_2 = {
        PITCH = -6.76,
        YAW   = 0.0000,
        ROLL  = 0.0000,

        OFFSET_X = 0.0000,
        OFFSET_Y = 0.0433,
        OFFSET_Z = 0.03040,

        SCALE = 1.0000,

        NEARCLIP = 0.0080,

        ENABLE_MOTION   = 0,
        
        MOTION_GAIN_X   = 0.00009,
        MOTION_GAIN_Y   = 0.00006,
        MOTION_GAIN_Z   = 0.00007,
        
        MOTION_SMOOTHING = 30.0,
        MOTION_SHARPNESS = 1.11,
        
        MOTION_LIMIT_X  = 0.025,
        MOTION_LIMIT_Y  = 0.020,
        MOTION_LIMIT_Z  = 0.020,

        HIDE_DRIVER_HELMET = 1,
    },
    

    --------------------------------------------------------
    -- Profile 3
    --  Onboard cam Driver helmet view    
    --------------------------------------------------------

    PROFILE_3 = {
        PITCH = -6.76,
        YAW   = 0.0000,
        ROLL  = 0.0000,

        OFFSET_X = 0.0000,
        OFFSET_Y = 0.0433,
        OFFSET_Z = 0.03040,

        SCALE = 1.0000,

        NEARCLIP = 0.0010,

        ENABLE_MOTION   = 0,
        
        MOTION_GAIN_X   = 0.00009,
        MOTION_GAIN_Y   = 0.00006,
        MOTION_GAIN_Z   = 0.00007,
        
        MOTION_SMOOTHING = 30.0,
        MOTION_SHARPNESS = 1.11,
        
        MOTION_LIMIT_X  = 0.025,
        MOTION_LIMIT_Y  = 0.020,
        MOTION_LIMIT_Z  = 0.020,

        HIDE_DRIVER_HELMET = 1,
    },
    
    --------------------------------------------------------
    -- Runtime / development settings
    --
    -- These are intentionally NOT profile-dependent.
    --------------------------------------------------------
    
    RUNTIME = {
        ENABLED = true,
        
        MODEL_PATH =
        'visors/visor_release_include_face&valaklava.kn5',      -- 275: release KN5 (face + balaclava), 11 runtime-replaced textures slimmed
        

        --------------------------------------------------------
        -- Visor Model Debug Controls
        --------------------------------------------------------
        
        DEBUG_DELTAPOS  = false,
        DEBUG_ROTATION  = false,
        DEBUG_HEAD      = false,
        DEBUG_TIMER     = 0.10,
        
        
        --------------------------------------------------------
        -- G-Force Motion
        --------------------------------------------------------

        DEBUG_MOTION    = false,
        
        
        --------------------------------------------------------
        -- Material Parameter Prototype
        --------------------------------------------------------
        
        -- Experimental: some 'bool' jstyle shader parameters may actually need
        -- to be sent as 0/1 floats rather than Lua true/false to take effect.
        -- Toggle this in the material editor window while testing
        
        MATERIAL_BOOL_AS_NUMBER = true,
        

        --------------------------------------------------------
        -- Glass stack / visor layers
        --------------------------------------------------------

        -- LEGACY-1 (removal plan stage 1): the glass stack (visor layers, RainFX2, V-D, E7) has one driver, glassFrame,
        -- registered at this stage (main.smoke by default). Read at load.
        RAIN_GLASS_STACK_DRAW_AT_SMOKE = true,
        RAIN_GLASS_STACK_DRAW_AT_TRACK = false,
        -- Visor layer V1 (docs/RAINFX_VISOR_LAYER.md): the visor KN5 parts are hidden in the scene and drawn by our
        -- shaders. Housing opaque with depth, then glass back to front (coating, rain, GLASS_EXT, GLASS_INT).
        -- LEGACY-4: the P1 post-overlay path (RAIN_VISOR_OVERLAY, archived since s53) is gone.
        RAIN_VISOR_LAYER = true,
        -- s53 (docs/RAINFX_VISOR_LAYER.md §17): the visor stack is drawn IN THE SCENE (glassFrame). Housing opaque
        -- with depth, then glass back to front around the rain mesh. HDR output.
        RAIN_VISOR_SCENE_STACK = true,
        RAIN_VISOR_LAYER_SUN_HDR = 1.01,       -- x sim.lightColor (HDR) in the scene stack
        RAIN_VISOR_LAYER_AMBIENT = 0.83,      -- x frame-mean luminance (s45)
        RAIN_VISOR_LAYER_AMBIENT_SAT = 0.35,  -- sky/horizon chroma kept
        RAIN_VISOR_LAYER_AMBIENT_FLOOR = 0.35, -- downward faces x this
        RAIN_VISOR_LAYER_LIGHT_FLIP = true,   -- toward light = -sim.lightDirection
        -- s46 helmet shadow for interior parts (fabric, glass line): the
        -- shell blocks the sun unless it shines in through the visor
        -- opening, i.e. comes from in front of the head (camera look).
        RAIN_VISOR_LAYER_HELMET_SHADOW = true, -- s50: off, the scene-shadow probe is the shadow source
        RAIN_VISOR_LAYER_SHADOW_COS_LO = -0.05, -- dot(toLight, forward): dark
        RAIN_VISOR_LAYER_SHADOW_COS_HI = 0.35,  -- fully lit through the opening
        RAIN_VISOR_LAYER_INTERIOR_AMBIENT = 0.44, -- ambient x this inside (s47: was 0.6)
        -- s47 scattered light inside the helmet (hard-coded estimate):
        -- sun bounce = sun x SUN_BOUNCE x (BOUNCE_BASE + (1-BASE) x sunVis)
        -- opening   = frame-mean luminance x OPENING (scene through the visor)
        RAIN_VISOR_LAYER_SUN_BOUNCE = 0.04,
        RAIN_VISOR_LAYER_BOUNCE_BASE = 0.13,
        RAIN_VISOR_LAYER_OPENING = 1.00,
        -- s48: interior hemisphere / opening light keep this much sky chroma
        -- (0 = neutral grey; s47 tinted the interior with the sky tone).
        RAIN_VISOR_LAYER_INTERIOR_SKY_CHROMA = 1.0,
        RAIN_VISOR_LAYER_AMBIENT_MIP = 10.0,
        RAIN_VISOR_LAYER_SUN = 0.50,          -- x light colour (normalised)
        RAIN_VISOR_LAYER_GLASS_ALPHA = 0.00,  -- faint film of the glass layers
        -- E1 stage 1: custom surface visibility only, no reflection/source.
        RAIN_VISOR_LAYER_E1_SURFACE_TEST = false,
        RAIN_VISOR_LAYER_E1_TEST_MESH = 0, -- 0 coating, 1 INT, 2 EXT
        RAIN_VISOR_LAYER_E1_TEST_STAGE = 1, -- 0 normal slot, 1 final/read depth, 2 final/depth off
        RAIN_VISOR_LAYER_E1_TEST_ALPHA = 0.5,
        -- Stage 2 is an isolated source preview; never composited on glass.
        RAIN_VISOR_LAYER_E1_SOURCE_PREVIEW = false,
        RAIN_VISOR_LAYER_E1_SOURCE_MODE = 0, -- 0 lit, 1 shared aperture weight
        RAIN_VISOR_LAYER_E1_SOURCE_OFFSET = -0.05, -- metres toward opening
        RAIN_VISOR_LAYER_E1_SOURCE_HEIGHT = 0.06, -- metres upward in helmet coordinates
        RAIN_VISOR_LAYER_E1_SOURCE_PITCH = 0.2, -- positive degrees look downward
        RAIN_VISOR_LAYER_E1_ANCHOR_SAVED = false,
        RAIN_VISOR_LAYER_E1_ANCHOR_X = 0.0,
        RAIN_VISOR_LAYER_E1_ANCHOR_Y = 0.0,
        RAIN_VISOR_LAYER_E1_ANCHOR_Z = 0.0,
        RAIN_VISOR_LAYER_E1_MULTIVIEW = true, -- experiment A: manual source selection
        RAIN_VISOR_LAYER_E1_REFLECTION_CAMERA = true, -- BVH colour from reflected current eye
        RAIN_VISOR_LAYER_E1_REFLECTION_PLANE_Z = 0.164, -- representative visor plane, helmet local metres
        RAIN_VISOR_LAYER_E1_REFLECTION_PLANE_PITCH = -17.8,
        RAIN_VISOR_LAYER_E1_REFLECTION_PLANE_YAW = 0,
        RAIN_VISOR_LAYER_E1_SOURCE_SLOT = 0, -- 0 centre / 1 left / 2 right
        RAIN_VISOR_LAYER_E1_SOURCE_SPACING = 0, -- metres, helmet-local X
        RAIN_VISOR_LAYER_E1_SIDE_QUALITY = 3,
        RAIN_VISOR_LAYER_E1_SOURCE_FOV = 75,
        RAIN_VISOR_LAYER_E1_SOURCE_QUALITY = 1, -- 0:384, 1:768, 2:1536, 3:3072 wide
        RAIN_VISOR_LAYER_E1_SOURCE_SUN_WEIGHT = 1.0,
        RAIN_VISOR_LAYER_E1_PRIMARY = false,
        RAIN_VISOR_LAYER_E1_PRIMARY_MODE = 0, -- 0 final, 1 coverage, 2 Fresnel, 3 image, 4 relative gate
        RAIN_VISOR_LAYER_E1_PRIMARY_GAIN = 2.54,
        RAIN_VISOR_LAYER_E1_PRIMARY_MIP = 0.96,
        RAIN_VISOR_LAYER_E1_PRIMARY_THRESHOLD = 0.56,
        RAIN_VISOR_LAYER_E1_PRIMARY_KNEE = 0.97,
        RAIN_VISOR_LAYER_E1_PRIMARY_MEAN_FLOOR = 0.001,
        RAIN_VISOR_LAYER_E1_HIGHLIGHT_FIXED_REFERENCE = false,
        RAIN_VISOR_LAYER_E1_HIGHLIGHT_ISOLATION = 0.0, -- remove reference luminance without shifting hue
        RAIN_VISOR_LAYER_E1_PRIMARY_PARALLAX = false,
        RAIN_VISOR_LAYER_E1_PRIMARY_TRACE_RANGE = 0.35,
        RAIN_VISOR_LAYER_E1_PRIMARY_TRACE_SAMPLES = 32, -- measured cost/quality baseline
        RAIN_VISOR_LAYER_E1_PRIMARY_RESOLVE_BLUR = 0, -- reflection-space pixels; 0 bypasses resolve
        RAIN_VISOR_LAYER_E1_PRIMARY_RESOLVE_SCALE = 0.84, -- linear resolution of traced reflection
        RAIN_VISOR_LAYER_REFERENCE_HOUSING = true,
        RAIN_VISOR_LAYER_NATIVE_HOUSING = true, -- KN5-authored native materials; no automatic replacements
        RAIN_VISOR_LAYER_NATIVE_SCENE_PASS = false, -- archived HDR capture/custom output experiment
        RAIN_VISOR_LAYER_NATIVE_DIRECT_ONLY = false, -- diagnose direct light vs sky ambient/reflections
        RAIN_VISOR_LAYER_NATIVE_DEDICATED_SHADOWS = false, -- comparison; default shares scene shadow set
        RAIN_VISOR_LAYER_NATIVE_GLASS_SHADOWS = false, -- glass transmission must not become an opaque sun shadow
        RAIN_VISOR_LAYER_NATIVE_SHELL_SHADOW = false, -- physical FRAME_MAIN caster, no colour output
        RAIN_VISOR_LAYER_NATIVE_AMBIENT = 1.0,
        RAIN_VISOR_LAYER_NATIVE_DIFFUSE = 0.6,
        RAIN_VISOR_LAYER_NATIVE_FRESNEL = 0.04,
        RAIN_VISOR_LAYER_NATIVE_FRESNEL_MAX = 0.5,
        RAIN_VISOR_LAYER_E1_GEOMETRY_TRACE = true, -- preserved BVH comparison; resume capture-depth path
        RAIN_VISOR_LAYER_E1_GEOMETRY_WIDTH = 511, -- colour reprojection experiment resolution
        RAIN_VISOR_LAYER_E1_COLOUR_TOLERANCE = 0.0055, -- source metric-depth agreement, metres
        RAIN_VISOR_LAYER_OPTICS = true, -- E2/E3 prototype, inner glass only
        RAIN_VISOR_CASTER_TRIM = true, -- section 254: screws / wings cast no shadow
        RAIN_VISOR_FRAME_DOUBLE_SHADOW = true, -- 284: FRAME_MAIN casts from both faces (shell shadows its interior)
        RAIN_VISOR_CASTER_CLEANUP = true, -- section 252: hidden native meshes and helper copies cast no shadow
        RAIN_VISOR_LAYER_RIM_SRC_VD = false, -- section 252 / 254: true = rim reads the V-D background (one copy less, but no water / band in the rim)
        RAIN_VISOR_OPTICS_ENABLED = true,
        RAIN_VISOR_OPTICS_TIER = 1,
        RAIN_VISOR_OPTICS_DEBUG = 0,
        RAIN_VISOR_OPTICS_WIDTH = 1536,
        RAIN_VISOR_OPTICS_QUALITY = 2,   -- 276: 0 Low 512 / 1 Medium 1024 / 2 High 1536 (reference) / 3 Very High 2048 / 4 Ultra 4096
        RAIN_VISOR_OPTICS_AMBIENT_AO = 0.48,
        RAIN_VISOR_OPTICS_TRACE_RANGE = 0.33,
        RAIN_VISOR_OPTICS_MATERIAL_NORMAL = 1,
        RAIN_VISOR_OPTICS_BAND_TRANSMISSION = 0.05,
        RAIN_VISOR_OPTICS_AMBIENT = 0.65,
        RAIN_VISOR_OPTICS_ENV_GAIN = 1.0,   -- R-5a: pi x AO x visible-cone cubemap, physical at 1
        RAIN_VISOR_OPTICS_ENGINE_AMBIENT = 1.0,   -- R-5a: engine ambient (txD x ksAmbient x ambient), as on the native housing
        RAIN_VISOR_OPTICS_R5_LIGHT = true,
        RAIN_VISOR_OPTICS_R5_GLOSS = true,
        RAIN_VISOR_OPTICS_ENV_SH = true,   -- section 243 (R-5c): smooth L1 SH irradiance for the reflected interior's ambient
        RAIN_VISOR_OPTICS_ENV_SH_MIP = 5,
        RAIN_VISOR_OPTICS_ENV_CHROMA = 0.19,   -- section 238: reflected frame / band environment gloss
        RAIN_VISOR_OPTICS_R5_MATERIALS = true,   -- R-5b (section 233): reflected band / fabric = direct-view materials
        RAIN_VISOR_OPTICS_R5_FABRIC_DETAIL = true,   -- section 235: fleece detail tiles in the reflected fabric
        RAIN_VISOR_OPTICS_R5_FABRIC_NORMAL = 1.0,    -- section 235: x the E-1 normal detail strength (rebake on change)   -- R-5a (TRAIL_REVIEW3 section 230): interior lighting = direct-view housing
        RAIN_VISOR_OPTICS_REFLECTION_GAIN = 1,
        RAIN_VISOR_OPTICS_DOUBLE_GAIN = 1,
        RAIN_VISOR_OPTICS_THICKNESS = 0.003,
        -- R-0 / R-1' (TRAIL_REVIEW3 section 215): miss classes, pupil-bundle eye lens, auto pupil, composite after V-D
        RAIN_VISOR_OPTICS_CLASS_RANGE = 0.4,
        RAIN_VISOR_OPTICS_PUPIL_AUTO = true,
        RAIN_VISOR_OPTICS_PUPIL_MM = 3.0,
        RAIN_VISOR_OPTICS_PUPIL_MIN_MM = 2.0,
        RAIN_VISOR_OPTICS_PUPIL_MAX_MM = 7.0,
        RAIN_VISOR_OPTICS_PUPIL_LUM_SCALE = 300,
        RAIN_VISOR_OPTICS_PUPIL_TAU_CONSTRICT = 0.3,
        RAIN_VISOR_OPTICS_PUPIL_TAU_DILATE = 3.0,
        RAIN_VISOR_OPTICS_LENS_SCALE = 0.8,
        RAIN_VISOR_OPTICS_LENS_FOCUS_M = 0.106,
        RAIN_VISOR_OPTICS_FRAME_BACK_DARK = true,   -- section 218
        RAIN_VISOR_OPTICS_BOUNCE_ENTRY_K = 4.0,
        RAIN_VISOR_OPTICS_SUN_NEAR_SKIP = 0.35,
        RAIN_VISOR_OPTICS_SS_SHADOW = true,         -- section 222: per-texel screen-space shadow ray for the reflection
        RAIN_VISOR_OPTICS_SS_RANGE = 2.0,
        RAIN_VISOR_OPTICS_SS_THICKNESS = 0.15,
        RAIN_VISOR_OPTICS_REFL_TRACK_SHADOW = false,
        RAIN_VISOR_OPTICS_REFL_WORLD_SHADOW = true,   -- section 231b: world shadow from the engine-lit probe
        RAIN_VISOR_OPTICS_REFL_WORLD_SHADOW_MAP = true,   -- section 231d: per-texel shadow map, finest cascade
        RAIN_VISOR_OPTICS_REFL_WORLD_SHADOW_CLOUDS = true,
        RAIN_VISOR_OPTICS_WORLD_SHADOW_SKIP = 0.35,   -- section 231e
        RAIN_VISOR_OPTICS_WORLD_SHADOW_KNEE = 0.5,
        -- R-2' visor layer stack (TRAIL_REVIEW3 section 226): 1 clear, 2 light smoke, 3 dark smoke, 4 iridium blue,
        -- 5 iridium gold, 6 user RGB
        RAIN_VISOR_OPTICS_STACK_PRESET = 1,
        RAIN_VISOR_OPTICS_STACK_PC_N = 1.586,
        RAIN_VISOR_OPTICS_STACK_PC_T = 0.98,
        RAIN_VISOR_OPTICS_STACK_TINT_R = 0.5,
        RAIN_VISOR_OPTICS_STACK_TINT_G = 0.5,
        RAIN_VISOR_OPTICS_STACK_TINT_B = 0.5,
        RAIN_VISOR_OPTICS_STACK_MIRROR = 0,
        RAIN_VISOR_OPTICS_STACK_MIRROR_R = 0.2,
        RAIN_VISOR_OPTICS_STACK_MIRROR_G = 0.2,
        RAIN_VISOR_OPTICS_STACK_MIRROR_B = 0.2,
        RAIN_VISOR_OPTICS_STACK_MIRROR_IN = 0.06,
        -- section 263: Config tab tint (LAST = preset restored by 'Tinted visor'), user gradient, exterior tint pass
        RAIN_VISOR_OPTICS_STACK_LAST = 3,
        RAIN_VISOR_OPTICS_STACK_MIRROR_GRAD = 0,
        RAIN_VISOR_OPTICS_STACK_MIRROR2_R = 0.2,
        RAIN_VISOR_OPTICS_STACK_MIRROR2_G = 0.08,
        RAIN_VISOR_OPTICS_STACK_MIRROR2_B = 0.12,
        RAIN_VISOR_DESIGN = 'default',
        RAIN_VISOR_OPTICS_TINT_EXT = true,
        RAIN_VISOR_OPTICS_TINT_EXT_AMOUNT = 1.0,
        RAIN_VISOR_OPTICS_TINT_EXT_GAIN = 1.0,
        RAIN_VISOR_OPTICS_TINT_EXT_MIP = 0.5,
        RAIN_VISOR_OPTICS_TINT_EXT_NATIVE_SUB = 1.0,
        RAIN_VISOR_OPTICS_TINT_EXT_CLEAR_T = 1.0,
        -- 263f: GLASS_EXT_MRR UVs are NEGATIVE (v -0.975 top .. -0.017 bottom edge, read from the KN5; the band takes the
        -- top ~20 %). Renamed keys so the old 0 / 1 saved in settings_mats.ini do not override the new range.
        RAIN_VISOR_OPTICS_TINT_EXT_GRAD_TOP_V = -0.78,
        RAIN_VISOR_OPTICS_TINT_EXT_GRAD_BOTTOM_V = -0.05,
        RAIN_VISOR_OPTICS_TINT_EXT_NORMAL_SIGN = 1,
        RAIN_VISOR_OPTICS_TINT_EXT_USE_BAND = true,
        RAIN_VISOR_OPTICS_TINT_EXT_DEBUG = false,
        RAIN_VISOR_OPTICS_TINT_EXT_DEPTH_OFF = false,
        RAIN_VISOR_OPTICS_TINT_EXT_PUSH = 0.002,
        -- section 264: exterior glass look for every preset (clear included) + clean *_MRR surfaces (outside only)
        RAIN_VISOR_OPTICS_MRR_CLEAN = true,              -- texture/GLASS/MRR swaps (COAT / INT / EXT)
        RAIN_VISOR_OPTICS_MRR_CLEAN_COCKPIT = true,      -- 264a: also in the cockpit (car mirrors); false = outside only
        RAIN_VISOR_OPTICS_TINT_EXT_PATH_K = 2.0,         -- through-view transmission: in and back out (2) / single (1)
        RAIN_VISOR_OPTICS_TINT_EXT_SHADE = 0.55,         -- the helmet shell's shade on the interior seen from outside
        RAIN_VISOR_OPTICS_TINT_EXT_NATIVE_SUB_CLEAR = 0.0,   -- native reflection to subtract under the clear EXT texture
        RAIN_VISOR_OPTICS_TINT_EXT_SUN_GAIN = 55.0,
        RAIN_VISOR_OPTICS_TINT_EXT_SUN_EXP = 424.0,
        -- section 266: interior luminance cap (outside view). Unshadowed night / tunnel lights light the face through the
        -- helmet shell; the through-view interior is capped at what the environment can light it to (K x env radiance).
        RAIN_VISOR_OPTICS_TINT_EXT_LUM_CAP = true,
        RAIN_VISOR_OPTICS_TINT_EXT_LUM_K = 0.03,          -- interior albedo: capped radiance = K x (env + sun / pi)
        RAIN_VISOR_OPTICS_TINT_EXT_ENV_MIP = 6.0,        -- cubemap mip for the environment radiance around the visor
        RAIN_VISOR_OPTICS_TINT_EXT_LUM_DEBUG = false,    -- pass 0 tints the capped part red (cap factor in G / B)
        -- section 266b: glass highlights (outside view): visor waviness, light-source lobe, a broad sun lobe
        RAIN_VISOR_OPTICS_TINT_EXT_WAVE = 0.009,          -- normal tilt amplitude (txNoise); 0 = optically flat
        RAIN_VISOR_OPTICS_TINT_EXT_WAVE_SCALE = 0.5,     -- noise tiles across the visor UV
        RAIN_VISOR_OPTICS_TINT_EXT_HL_GAIN = 1.11,        -- light-source highlight (cubemap texels above HL_REL x the surroundings)
        RAIN_VISOR_OPTICS_TINT_EXT_HL_REL = 5.2,
        RAIN_VISOR_OPTICS_TINT_EXT_HL_MIP = 0.8,         -- blurrier mip = broader glint
        RAIN_VISOR_OPTICS_TINT_EXT_SUN_GAIN2 = 0.5,     -- broad sun lobe under the sharp glint
        RAIN_VISOR_OPTICS_TINT_EXT_SUN_EXP2 = 84.0,
        -- section 266c
        RAIN_VISOR_OPTICS_TINT_EXT_HL_MAX = 8.0,         -- highlight boost cap (x the cubemap texel); night lamps need the boost
        RAIN_VISOR_OPTICS_TINT_EXT_HL_DEBUG = false,     -- green = where the highlight fires (pass 0 off)
        RAIN_VISOR_OPTICS_TINT_EXT_T_CHROMA = 0.0,       -- mirror transmission colour: 0 = grey loss, 1 = the complement (teal for red)
        -- section 266b: the clear tear-off tabs (GLASS_STICKER_MRR) as a thin film (shaders/visorStickerFilm.hlsl)
        RAIN_VISOR_OPTICS_STICKER_FILM = true,
        RAIN_VISOR_OPTICS_STICKER_FILM_T = 0.86,         -- transmittance (body; Fresnel reflection comes on top)
        RAIN_VISOR_OPTICS_STICKER_FILM_R0 = 0.044,       -- PET normal reflectance
        RAIN_VISOR_OPTICS_STICKER_FILM_MIP = 0.5,
        RAIN_VISOR_OPTICS_STICKER_FILM_WAVE = 0.015,
        RAIN_VISOR_OPTICS_STICKER_FILM_WAVE_SCALE = 33.6,
        RAIN_VISOR_OPTICS_STICKER_FILM_EDGE = 1.03,       -- cut-edge line brightness
        RAIN_VISOR_OPTICS_STICKER_FILM_EDGE_PX = 0.5,    -- mask gradient -> line width
        RAIN_VISOR_OPTICS_STICKER_FILM_HAZE = 0.13,      -- scattered light in the film (slight milkiness)
        RAIN_VISOR_OPTICS_STICKER_FILM_DEBUG = false,    -- cyan = film coverage
        RAIN_VISOR_OPTICS_COAT_FILM = true,              -- 266c: GLASS_COAT_MRR (the tear-off sheet) drawn by the same film pass
        RAIN_VISOR_OPTICS_STICKER_FILM_INK = 2.0,        -- 266c/d: engraved logo on the sheet (mask G): clearer than the film
        RAIN_VISOR_OPTICS_COAT_FILM_ADHESION = 1.0,      -- 266d/h: sheet centre adhesion pattern (0 = clean centre, 1 = full)
        RAIN_VISOR_OPTICS_COAT_FILM_NORMAL = 1.03,        -- 266h: sheet normal map strength (user-baked, COAT_MRR UV)
        RAIN_VISOR_OPTICS_FRAME_RAIN = true,             -- 268c: CSP car rain (drops, streaks, tiny) on FRAME_MAIN
        RAIN_VISOR_OPTICS_FRAME_RAIN_EXPOSURE = 1.0,     -- 268c: x the car wetness (CSP per-vertex rain occlusion stand-in)
        RAIN_VISOR_OPTICS_FRAME_RAIN_SHADOW = true,      -- 268c: CSP rain shadow map (no drops under cover)
        RAIN_VISOR_OPTICS_FRAME_RAIN_DEBUG = false,      -- 268c: show the drop mask (green) instead
        RAIN_VISOR_HEAD_SHRINK = 0.40,                   -- 268r/268w: 'Hide driver head' scale of the RIG_Head child nodes (CSP stops drawing it below ~0.38)
        RAIN_VISOR_OPTICS_MRR_INT_SPEC = 0.6,            -- GLASS_INT_MRR gloss outside (shows the riser normal)
        RAIN_VISOR_OPTICS_MRR_INT_SPEC_EXP = 300.0,
        RAIN_VISOR_OPTICS_MRR_INT_FRESNEL_MAX = 0.3,
        RAIN_VISOR_OPTICS_EYE_GATE = true,       -- 263c: eye stack only with the eye inside the visor
        RAIN_VISOR_OPTICS_EYE_INSIDE_M = 0.3,
        RAIN_VISOR_OPTICS_STACK_TRANSMIT = true,
        RAIN_VISOR_OPTICS_EXTERIOR = true,        -- R-3 (section 227): exterior in the escaping reflected rays
        RAIN_VISOR_OPTICS_EXTERIOR_GAIN = 1.0,
        RAIN_VISOR_OPTICS_EXTERIOR_MIP = 0.0,   -- section 228: set in the game
        RAIN_VISOR_OPTICS_FRAME_BACK_ALBEDO = 0.03,
        RAIN_VISOR_OPTICS_LENS_ROUGH_PX = 1.0,
        RAIN_VISOR_OPTICS_LENS_TAPS = 24,
        RAIN_VISOR_OPTICS_LENS_SMOOTH_PX = 32,      -- section 216
        RAIN_VISOR_OPTICS_DEPTH_TOLERANCE = 0.004,  -- section 216
        RAIN_VISOR_OPTICS_GHOST = true,        -- section 245 (G-2): physical external ghost
        RAIN_VISOR_OPTICS_GHOST_GAIN = 0.0007,      -- lamp ghosts; 1 = stack R1 x G (night lamps tuned down, section 251b)
        RAIN_VISOR_OPTICS_GHOST_SUN_GAIN = 1,       -- section 252: sun ghost apart; 1 = physical
        RAIN_VISOR_OPTICS_GHOST_GEOMETRY = 0.23,  -- 1 = 4 t tan(theta_r) x curvature
        RAIN_VISOR_OPTICS_GHOST_SUN_BLUR = 0.82, -- section 249: analytic sun ghost spread (deg radius)
        RAIN_VISOR_OPTICS_GHOST_LIGHT_GAIN = 19, -- section 250c: x lamp image inside lamp boxes (night exposure compensation)
        RAIN_VISOR_OPTICS_GHOST_LIGHT_BLUR = 1.78,       -- section 250c: scene mip of the lamp image (defocus)
        RAIN_VISOR_OPTICS_GHOST_LIGHT_THRESHOLD = 39,  -- section 250c: x frame mean, inside lamp boxes only
        RAIN_VISOR_OPTICS_GHOST_HEADLIGHT = 1,        -- section 250c: other cars' headlights as lamp boxes (0 = off)
        RAIN_VISOR_OPTICS_GHOST_WEDGE = 0.106,            -- section 251 (G-3b): face wedge angle (deg), constant ghost direction
        RAIN_VISOR_OPTICS_GHOST_WEDGE_ANGLE = 0,     -- screen direction of the wedge (deg; 0 right, 90 up)
        RAIN_VISOR_OPTICS_GHOST_STRETCH = 1,          -- astigmatic stretch (major / minor)
        RAIN_VISOR_OPTICS_GHOST_STRETCH_ANGLE = 0,    -- stretch axis (deg; 0 = horizontal)
        RAIN_VISOR_OPTICS_GHOST_TEAROFFS = 1,         -- section 251 (G-3c): tear-off sheets = extra ghost layers
        RAIN_VISOR_OPTICS_GHOST_TEAROFF_GAP_MM = 1.84,
        RAIN_VISOR_OPTICS_GHOST_COATING_NM = 165,     -- tear-off coating thickness -> ghost colour
        RAIN_VISOR_OPTICS_GHOST_COATING_SPREAD = 0.15,
        RAIN_VISOR_OPTICS_SHADOW_PROBE_GAIN = 1,


        RAIN_VISOR_LAYER_EXT_RELIEF = 1.01,
        -- O1 DEPTH CLAIM (docs/RAINFX_V2_TRAIL_REVIEW3.md section 89): glass layers that own their pixel write depth after 'post'
        -- (alpha >= _A) so the CSP car glass drawn after every hookable stage cannot blend its water over them (RainFX2 does
        -- the same for its drops). Per mesh: the EXT band and the INT optics on; the faint full-area coat off (a full-area
        -- claim would remove the windscreen behind the whole visor).
        RAIN_VISOR_LAYER_DEPTH_CLAIM = true,
        RAIN_VISOR_LAYER_DEPTH_CLAIM_A = 0.05,   -- user 2026-11-30: 0.05-0.5 look alike (band edge slightly wider); low = the whole drawn optics
        RAIN_VISOR_LAYER_DEPTH_CLAIM_GLASS_EXT_FX = true,
        RAIN_VISOR_LAYER_DEPTH_CLAIM_GLASS_INT_FX = true,
        RAIN_VISOR_LAYER_DEPTH_CLAIM_GLASS_COAT_FX = false,


        -- INT rim optics R2h (TRAIL_REVIEW3 sections 90a-101; the legacy E2/E3 relief optics were removed in section 101)
        RAIN_VISOR_LAYER_RIM_PREVIEW = false,   -- R1 (TRAIL_REVIEW3 section 91): rim field preview (crease red .. inner blue, top rim green)
        -- step at the band's inner liner, then cliff + gentle lens: delta(u) = DEV exp(-u / CLIFF_W) + END u^POWER
        RAIN_VISOR_LAYER_RIM_DEV_DEG = 1.5,   -- R2h: cliff deviation right behind the liner (deg)
        RAIN_VISOR_LAYER_RIM_END_DEG = 7.7,    -- R2h: gentle lens deviation at the outer edge (grows outward: stretch)
        RAIN_VISOR_LAYER_RIM_POWER = 2.83,      -- R2h: gentle lens growth power
        RAIN_VISOR_LAYER_RIM_CLIFF_W = 0.143,   -- R2h: cliff width (share of the band behind the liner, e-folding)
        RAIN_VISOR_LAYER_RIM_CLIFF_BLUR = 1.93, -- R2h: blur in the cliff (mip; thick material)
        RAIN_VISOR_LAYER_RIM_SMEAR_K = 1.03,    -- R2h: smear = the deviation a pixel spans x this
        RAIN_VISOR_LAYER_RIM_STEP_TEX = 1.89,   -- R2e: step width in rim-field texels from the smooth inner edge
        -- V-D0 WHOLE-VISOR DEFOCUS (TRAIL_REVIEW3 sections 139-142, roadmap 8): thin-lens CoC as RAINFX_V2_DEFOCUS_PLAN
        -- section 2 (A 1.2 mm, zf 0.12 m = the drop-defocus prototype values); off by default (A/B)
        RAIN_VISOR_LAYER_VD = true,
        RAIN_VISOR_LAYER_VD_APERTURE_MM = 1.38,
        RAIN_VISOR_LAYER_VD_FOCUS_M = 0.166,
        RAIN_VISOR_LAYER_VD_GAIN = 1.0,
        RAIN_VISOR_LAYER_VD_MAX_PX = 5,         -- CoC radius cap (render-target px)
        RAIN_VISOR_LAYER_VD_TAPS = 12,   -- section 209: 12 adopted (gather ~0.058 ms per tap; 24 -> 12 = -0.65..0.70 ms, look alike at real size)
        RAIN_VISOR_LAYER_VD_NEAR_SLACK = 1.5,    -- depth < visor distance x this (+1 cm) = visor content (claimed depth)
        RAIN_VISOR_LAYER_VD_OPEN_NEAR_M = 0.45,  -- section 176: no visor at the pixel -> near (housing) only within this (m)
        -- section 178: V-D per camera (ac.CameraMode / ac.DrivableCamera); the helmet camera's lens = cockpit only by default
        RAIN_VISOR_LAYER_VD_CAM_COCKPIT = true,
        RAIN_VISOR_LAYER_VD_CAM_CAR = false,
        RAIN_VISOR_LAYER_VD_CAM_CHASE = false,
        RAIN_VISOR_LAYER_VD_CAM_CHASE2 = false,
        RAIN_VISOR_LAYER_VD_CAM_BONNET = false,
        RAIN_VISOR_LAYER_VD_CAM_BUMPER = false,
        RAIN_VISOR_LAYER_VD_CAM_DASH = false,
        RAIN_VISOR_LAYER_VD_CAM_TRACK = false,
        RAIN_VISOR_LAYER_VD_CAM_HELICOPTER = false,
        RAIN_VISOR_LAYER_VD_CAM_ONBOARD_FREE = false,
        RAIN_VISOR_LAYER_VD_CAM_FREE = false,
        RAIN_VISOR_LAYER_VD_CAM_IMAGE_GENERATOR = false,
        RAIN_VISOR_LAYER_VD_CAM_START = false,
        RAIN_VISOR_LAYER_VD_CAM_OTHER = false,
        RAIN_VISOR_LAYER_VD_EXCLUDE_RIM = true,  -- section 141: the INT rim lens body keeps its (far) refraction image sharp
        RAIN_VISOR_LAYER_VD_COVER = 1e-05,        -- V-D0c: |S - B| / brightness at which a visor layer fully covers (0 = additive)
        RAIN_VISOR_LAYER_VD_DEBUG = 0,
        -- V-D EVAL (TRAIL_REVIEW3 section 207): tools that judge V-D savings before they are built (all off: no cost)
        RAIN_VISOR_LAYER_VD_EVAL_CLASS = false,  -- hybrid class shares (sampled, 2 Hz); debug 7 = class map
        RAIN_VISOR_LAYER_VD_HALF_MIN_PX = 3.0,   -- half-res candidate: own CoC at least this (px)
        RAIN_VISOR_LAYER_VD_HALF_EDGE_PX = 2.0,  -- class / kind boundary reach (px): candidates next to full pixels stay full
        RAIN_VISOR_LAYER_VD_AB = false,          -- second gather (candidate) into a canvas, difference vs the frame (debug 8 / 9)
        RAIN_VISOR_LAYER_VD_AB_TAPS = 12,        -- candidate taps
        RAIN_VISOR_LAYER_VD_AB_LOD_BIAS = 0.0,   -- candidate mip bias
        RAIN_VISOR_LAYER_VD_AB_THR = 0.02,       -- relative difference counted as visible
        RAIN_VISOR_LAYER_VD_AB_GAIN = 20.0,      -- debug 8 view gain
        RAIN_VISOR_LAYER_RIM_STEP_K = 0.72,     -- R2e: step strength (0 = only the lens)
        RAIN_VISOR_LAYER_RIM_STEP_N = 1,       -- R2f: risers (connected lines parallel to the smooth edge)
        RAIN_VISOR_LAYER_RIM_RISER = 0.57,     -- R2f: riser share of each step cell
        RAIN_VISOR_LAYER_RIM_OUTER = true,     -- section 255: the same step / risers at the band's outer edge
        RAIN_VISOR_LAYER_RIM_INC_K = 1.0,      -- R2e: incidence exponent (1 = physical 1 / cos; lower = sides bend like the top)
        RAIN_VISOR_LAYER_RIM_RADIAL_K = 0.0,   -- R2g: deviation direction: 0 = edge normal .. 1 = radial from the visor centre (bends lines)
        RAIN_VISOR_LAYER_RIM_CENTRE_U = 0.4982, RAIN_VISOR_LAYER_RIM_CENTRE_V = 0.5788,   -- R2g: window centroid in the INT UV (bake print)
        RAIN_VISOR_LAYER_RIM_STEP_DEG = 14.2,  -- riser deviation (deg): the scene it fans into one line
        RAIN_VISOR_LAYER_RIM_REFLECT = 0.29,    -- riser Fresnel reflection gain
        RAIN_VISOR_LAYER_RIM_SPEC = 4.8,       -- riser sun glint
        RAIN_VISOR_LAYER_RIM_BLUR = 1.27,       -- lens blur right after the step (mip)
        RAIN_VISOR_LAYER_RIM_SIGN = 1.0,       -- R2b: +1 = the rim shows the scene beyond it (top rim: the sky / halo above)
        RAIN_VISOR_LAYER_RIM_BAND_OVERLAY = false,   -- R2c: re-project the EXT band texture into the rim samples (the capture already holds it)
        RAIN_VISOR_LAYER_OPTICS_BRIGHTNESS = 1.00,          -- rim optics brightness (effect gain; section 101)
        RAIN_VISOR_LAYER_OPTICS_CONVEX_TINT = 0.41,         -- 0 clear, 1 black; authored convex area only (section 101)
        -- H1 OPENING FILL (TRAIL_REVIEW3 sections 113-114): additive sky / car light through the visor opening on the native
        -- housing (engine ambient is uniform, so the materials keep ksAmbient ~0.05); needs the E7 cached-optics bake
        RAIN_VISOR_LAYER_H1_FILL = true,
        RAIN_VISOR_LAYER_H1_GAIN = 0.0,
        RAIN_VISOR_LAYER_H1_MIP = 4,      -- cubemap mip per tap (C1e: 6 taps over the visible cone, so less blur per tap)
        RAIN_VISOR_LAYER_H1_SPEC = 0.88,     -- sky gloss on the frame (x ksSpecular x Fresnel x reflected visibility)
        RAIN_VISOR_LAYER_H1_SPEC_BAND = 1.66, -- section 189 (R0): the same sky gloss on the rubber band (BAND_INNER), own gain (193: tuned)
        RAIN_VISOR_LAYER_BAND_NM = 1.0,     -- section 191 (R1): band normal map strength in the fill pass (0 = off, A/B)
        RAIN_VISOR_LAYER_BAND_NM_FLIP_Y = false,
        RAIN_VISOR_LAYER_BAND_GLOSS_MIP = -1, -- band sky gloss cubemap mip (-1 = from ksSpecularEXP 63 -> 1.2)
        RAIN_VISOR_LAYER_SS_GLOSS = true,      -- section 237 (SS-1): frame / band gloss from the current frame along R (cubemap fallback)
        RAIN_VISOR_LAYER_SS_MIP_BIAS = 1.5,
        RAIN_VISOR_LAYER_SS_GAIN = 0.31,
        RAIN_VISOR_LAYER_SS_MIN_DEPTH = 1.5,
        RAIN_VISOR_LAYER_SS_EDGE = 0.08,
        RAIN_VISOR_LAYER_EA1_LEAK = true,   -- section 242 (E-A1b): engine sun removed where the helmet shades the E-1 cloth
        RAIN_VISOR_LAYER_EA1_LEAK_AMBIENT = 0.25,
        RAIN_VISOR_LAYER_EA1_LEAK_GAIN = 1.0,
        RAIN_VISOR_LAYER_NIGHT_OCC_ON = true,   -- section 239 (N-1): native housing x opening visibility at night
        RAIN_VISOR_LAYER_NIGHT_OCC = 1.0,
        RAIN_VISOR_LAYER_NIGHT_OCC_REF = 0.82,
        RAIN_VISOR_LAYER_NIGHT_OCC_FLOOR = 0.1,
        RAIN_VISOR_LAYER_NIGHT_OCC_DEBUG = false,
        RAIN_VISOR_LAYER_BAND_MAT = true,   -- section 192 (R1b): black rubber (albedo + GGX) for the band's sun; false = native
        RAIN_VISOR_LAYER_BAND_ALBEDO = 0.005, -- linear albedo (native txD 0.102 x ksDiffuse 0.4 x pi = 0.13)
        RAIN_VISOR_LAYER_BAND_ROUGH = 0.09, -- GGX roughness (section 193: tuned; keeps the thin low-sun highlight)
        RAIN_VISOR_LAYER_BAND_F0 = 0.04,
        RAIN_VISOR_LAYER_H1_VIS_K = 1.27,    -- reflected-direction visibility from the opening SH (sharpness; section 193: tuned)
        RAIN_VISOR_LAYER_H1_BENT = 1.0,     -- environment along the bent normal (1) or the surface normal (0)
        RAIN_VISOR_LAYER_H1_DEBUG = 0,      -- 1 fill only (opaque) / 2 AO, reflected visibility, open fraction
        RAIN_VISOR_LAYER_H1_GAMMA = 1,    -- C1b: albedo as CSP uses txDiffuse (1); 2.2 = linearised
        RAIN_VISOR_LAYER_H1_WIDEN = 1.39,    -- C1b: direct bake frustum x this (head turns inside the helmet keep data)
        RAIN_VISOR_LAYER_H1_RANGE = 0.4,    -- C1d: direct bake trace range (m); the reflection range 0.12 m missed the chin bar
        -- H2a HOUSING SUN (TRAIL_REVIEW3 section 122): per-frame BVH sun visibility at direct-bake resolution; the fill pass
        -- draws the sun on the fill meshes and their native sun terms are zeroed at runtime (needs H1_FILL)
        RAIN_VISOR_LAYER_H2_SUN = true,
        RAIN_VISOR_LAYER_H2_MIRROR_ENGINE_SUN = true,     -- 280: car mirrors get the engine sun back (no fill pass there)
        RAIN_VISOR_LAYER_H2_EYE_MAX_M = 0.08,         -- 278: camera farther than this from the bake eye -> engine sun
        RAIN_VISOR_LAYER_H2_NATIVE_SUN_OFF = true,   -- off = A/B (engine sun AND ours: double sun, diagnostic only)
        RAIN_VISOR_LAYER_H2_NIGHT_HANDOVER = true,   -- section 234: low sun -> native terms back (engine dynamic lights at night)
        RAIN_VISOR_LAYER_H2_NIGHT_LUM_LO = 0.05,     -- sun luminance at / below which the engine draws everything
        RAIN_VISOR_LAYER_H2_NIGHT_LUM_HI = 0.5,      -- sun luminance at / above which our BVH sun draws it all
        RAIN_VISOR_LAYER_H2_AMBIENT_KEEP = 1.0,      -- section 236: native ksAmbient x this on the fill meshes (A/B)
        RAIN_VISOR_LAYER_H2_SUN_GAIN = 1.0,
        RAIN_VISOR_LAYER_H2_SPEC = 1.0,              -- native ksSpecular / sunSpecular Blinn gain in our sun term
        RAIN_VISOR_LAYER_H2_SUN_SOFT_DEG = 1.5,      -- jitter cone radius (penumbra; the helmet BVH is coarse)
        RAIN_VISOR_LAYER_H2_SUN_BLEND = 0.35,        -- temporal blend of the jittered rays
        RAIN_VISOR_LAYER_H2_SUN_RESET_DEG = 3.0,     -- sun moved this much in helmet space -> no history (blend 1)
        RAIN_VISOR_LAYER_H2_SUN_INTERVAL = 1,        -- frames between updates (cost / lag trade)
        RAIN_VISOR_LAYER_H2_SUN_SCALE = 0.1,        -- section 123: sun buffer size / bake size (full bake 2036x1146 cost 2.7 ms)
        RAIN_VISOR_LAYER_H2_SUN_RANGE = 0.4,         -- section 125: sun shadow-ray length (m); the helmet is ~0.35 m across
        -- H2b FLEECE / KNIT (TRAIL_REVIEW3 section 126; prototype B section 120): fabric + balaclava drawn by the fill pass
        -- (needs the H2a sun); texture/GLASS/FX/fabric_fiber_a/b.dds from docs/tools/build_fabric_fiber.py
        RAIN_VISOR_LAYER_H2B = false,                -- section 176: E-1 draws fabric / balaclava (saved scene)
        -- E-1 CSP CLOTH (TRAIL_REVIEW3 section 131): built-in nePBR_MultiMap_Cloth on BODY_FABRIC_TRACE / DRIVER_BALAKLAVA
        -- (A/B against H2b; the engine draws them completely, H1 / H2 skip them)
        RAIN_VISOR_LAYER_CSP_CLOTH = true,
        -- D-N0 (TRAIL_REVIEW3 section 137): engine YEBIS DOF on the cockpit view via ac.grabCamera (test only)
        RAIN_VISOR_LAYER_CSP_DETAIL = 0,             -- 0 ours (fabric_fleece_pbr.dds) / 1 CSP pbr_carpet / 2 CSP pbr_fabric
        RAIN_VISOR_LAYER_CSP_BRIGHTNESS = 0.175,       -- ksDiffuse (template "Brightness")
        RAIN_VISOR_LAYER_CSP_COLOR_SOURCE = 1,       -- pbColorSource: 1 DIFFUSE_NORMALIZED (template default), 0.1 DIFFUSE
        RAIN_VISOR_LAYER_CSP_REFLECTANCE = 0.55,      -- Velvet_v2 (user 2026-12-04: 0.34 -> 0.57)
        RAIN_VISOR_LAYER_CSP_SMOOTHNESS = 0.34,       -- InteriorPBRDetail
        RAIN_VISOR_LAYER_CSP_SHEEN = 1.0,            -- pbClothSheenColor (grey)
        RAIN_VISOR_LAYER_CSP_SUBSURFACE = 0.5,       -- pbClothSubsurfaceColor (warm tint x this)
        RAIN_VISOR_LAYER_CSP_DETAIL_SCALE = 18,      -- detailUVMultiplier (fleece texture: 18 = 0.04 mm / texel on the fabric)
        RAIN_VISOR_LAYER_CSP_DETAIL_INTENSITY = 3.0, -- detailNormalBlend = -this (InteriorPBRDetail)
        RAIN_VISOR_LAYER_CSP_CLEAN_NORMAL = true,    -- E-1b (section 132): flat txNormal instead of the projection-baked map
        RAIN_VISOR_LAYER_CSP_NEUTRAL_MAPS = true,    -- E-1b: neutral txMaps (authored B 0.012 = reflectance x0.012)
        RAIN_VISOR_LAYER_CSP_FLAT_ALBEDO = 0.0,      -- E-1b: >0 = flat dark txDiffuse of this value (0 = authored texture)
        RAIN_VISOR_LAYER_CSP_INPUT = 1,              -- E-1c: 2 = v4 cotton clumps (section 135), 1 = v3 strands (section 134), 0 = authored (+ E-1b)
        RAIN_VISOR_LAYER_CSP_INPUT_ALBEDO = 0.361,   -- E-1c: flat txDiffuse value; 0.125 = reference colour (user, section 135)
        RAIN_VISOR_LAYER_CSP_BALAKLAVA = true,       -- section 135 / 175: E-1 on the balaclava, own BALA_* material keys
        RAIN_VISOR_LAYER_CSP_DIFFUSE_ALPHA = 0.0,    -- E-1c: txDiffuse alpha (AC detail mask: 0 = full txDetail, 1 = none)
        -- section 175: balaclava E-1 material, separate from the fabric (CSP_BALAKLAVA enables it): the authored knit
        -- txDiffuse is kept, only the cloth shading and a fuzz normal detail are added
        RAIN_VISOR_LAYER_BALA_CLEAN_NORMAL = false,  -- keep the authored txNormal
        RAIN_VISOR_LAYER_BALA_NEUTRAL_MAPS = true,
        RAIN_VISOR_LAYER_BALA_DETAIL = 0,            -- fuzz normal detail: 0 ours fleece / 1 CSP carpet / 2 CSP fabric
        RAIN_VISOR_LAYER_BALA_BRIGHTNESS = 0.3,
        RAIN_VISOR_LAYER_BALA_COLOR_SOURCE = 0.1,
        RAIN_VISOR_LAYER_BALA_REFLECTANCE = 0.51,
        RAIN_VISOR_LAYER_BALA_SMOOTHNESS = 0.43,
        RAIN_VISOR_LAYER_BALA_SHEEN = 0.96,
        RAIN_VISOR_LAYER_BALA_SUBSURFACE = 1.0,
        RAIN_VISOR_LAYER_BALA_DETAIL_SCALE = 21,
        RAIN_VISOR_LAYER_BALA_DETAIL_INTENSITY = 1.0,
        RAIN_VISOR_LAYER_BALA_FLAT_ALBEDO = 0.0,
        RAIN_VISOR_LAYER_BALA_EA1 = true,           -- E-A1 on the balaclava (section 185 tuning)
        RAIN_VISOR_LAYER_BALA_EA_ALBEDO = 0.05,      -- flat albedo when the knit path is off
        -- section 185: knit wool E-A1 on the balaclava (authored maps in texture/GLASS/E1_GEOMETRY)
        RAIN_VISOR_LAYER_BALA_EA_KNIT = true,
        RAIN_VISOR_LAYER_BALA_EA_KNIT_GAIN = 0.48,
        RAIN_VISOR_LAYER_BALA_EA_KNIT_NORMAL = 1.57,
        RAIN_VISOR_LAYER_BALA_EA_KNIT_FLIP_Y = false,
        RAIN_VISOR_LAYER_BALA_EA_KNIT_CAVITY = 0.6,
        RAIN_VISOR_LAYER_BALA_EA_KNIT_WRAP = 0.24,
        RAIN_VISOR_LAYER_BALA_EA_KNIT_FUZZ = 0.26,
        RAIN_VISOR_LAYER_BALA_EA_FLEECE = true,          -- fleece tile on top of the knit (tuned look)
        -- section 186: L1 helmet bounce light (opening flux traced through the BVH, drawn in the E-A1 pass)
        RAIN_VISOR_LAYER_L1 = false,
        RAIN_VISOR_LAYER_L1_GAIN = 0.57,   -- user 2026-12-04
        RAIN_VISOR_LAYER_L1_CLOSURE = 0.6,      -- share of the bounced light kept inside the helmet
        RAIN_VISOR_LAYER_L1_AREA = 0.44,        -- interior receiver area (m2; fabric + balaclava + face + band + neck, KN5)
        RAIN_VISOR_LAYER_L1_RHO_MEAN = 0.11,    -- area-weighted interior albedo (multi-bounce 1 / (1 - rho f))
        RAIN_VISOR_LAYER_L1_RHO_FACE = 0.3,
        RAIN_VISOR_LAYER_L1_RHO_BALA = 0.12,
        RAIN_VISOR_LAYER_L1_RHO_FABRIC = 0.08,
        RAIN_VISOR_LAYER_L1_RHO_RUBBER = 0.04,
        RAIN_VISOR_LAYER_L1_DEBUG_GAIN = 10,
        -- E-A0 (TRAIL_REVIEW3 section 165): engine cascade-shadow visibility debug on the housing (0 off / 1 vis / 2 cascade)
        RAIN_VISOR_LAYER_EA_DEBUG = 0,
        RAIN_VISOR_LAYER_EA_BIAS = 1.0,
        RAIN_VISOR_LAYER_EA_TWO_SIDED = true,
        RAIN_VISOR_LAYER_EA_WORLD_POS = 1,           -- E-A0c (section 167): shadow position 0 PosC / 1 + camera / 2 + shifted camera
        -- E-A1 (section 169): sun the engine shadow map takes from the E-1 housing, added back (BVH x far - engine)
        RAIN_VISOR_LAYER_EA1 = true,
        RAIN_VISOR_LAYER_EA1_GAIN = 0.87,
        RAIN_VISOR_LAYER_EA1_FAR = 0.35,
        RAIN_VISOR_LAYER_EA1_DEBUG = 0,
        RAIN_VISOR_LAYER_EA2 = true,
        RAIN_VISOR_LAYER_EA2_NORMAL = 1.0,
        RAIN_VISOR_LAYER_EA2_FLIP_Y = true,
        RAIN_VISOR_LAYER_EA2_OCCLUSION = 1.0,
        RAIN_VISOR_LAYER_EA2_NV_FLOOR = 1.0,
        -- v2 (section 127, verified at game resolution by proto_game.py): new keys so saved v1 slider values do not apply
        RAIN_VISOR_LAYER_H2B2_ALBEDO_FABRIC = 0.035,
        RAIN_VISOR_LAYER_H2B2_ALBEDO_BALAKLAVA = 0.045,
        RAIN_VISOR_LAYER_H2B2_SCALE_FABRIC = 18,      -- fibre tiles per UV unit (0.04 mm / texel)
        RAIN_VISOR_LAYER_H2B2_SCALE_BALAKLAVA = 21,
        RAIN_VISOR_LAYER_H2B2_CONTRAST = 0.7,         -- (txDiffuse lum / mean)^this
        RAIN_VISOR_LAYER_H2B2_BUMP = 0.6,             -- clump bump strength
        RAIN_VISOR_LAYER_H2B2_FUZZ = 1.0,             -- x1.2: warm fuzz glow of the sunlit fleece
        RAIN_VISOR_LAYER_H2B2_GLINT = 1.0,            -- x4: strand glints
        RAIN_VISOR_LAYER_H2B2_FORWARD = 1.0,          -- x0.8: backlit strands
        RAIN_VISOR_LAYER_H2_SUN_OFFSET = 0.0015,     -- ray origin offset along the normal (m), against self-shadow acne
        -- S1 COAT SCRATCH / DUST (TRAIL_REVIEW3 sections 103-106): texture/GLASS/FX/coat_scratch.dds on GLASS_COAT_FX
        RAIN_VISOR_LAYER_SCRATCH = true,
        RAIN_VISOR_LAYER_SCRATCH_PREVIEW = 0,       -- 0 off / 1 S0 texture (sharp) + coat UV grid / 2 lod heatmap
        RAIN_VISOR_LAYER_SCRATCH_W_RAINFX = true,   -- wear W from RainFX2 (coat wear, tear-off reset); off = SCRATCH_W
        RAIN_VISOR_LAYER_SCRATCH_W = 0.29,
        RAIN_VISOR_LAYER_SCRATCH_GAIN = 0.256,       -- S3 (section 110): sun gain (user 2026-12-04: 0.775 -> 0.256)
        RAIN_VISOR_LAYER_SCRATCH_FLOOR = 0.011,      -- S3b (section 111): runtime strength floor (baked floor 0.03 already removed the faintest grain)
        RAIN_VISOR_LAYER_SCRATCH_BETA_MIN = 15.0,   -- S3: groove wall tilt range (deg; per unit + wobble along the groove)
        RAIN_VISOR_LAYER_SCRATCH_BETA_MAX = 55.0,
        RAIN_VISOR_LAYER_SCRATCH_DIFF = 0.39,       -- user 2026-12-04 (was 0.15). S3: rough groove scatter (white when the wall is lit; CSP N.L x txDiffuse)
        RAIN_VISOR_LAYER_SCRATCH_TRANS = 1.0,       -- S3: refracted lobe through a wall toward the eye
        RAIN_VISOR_LAYER_SCRATCH_TRANS_EXP = 60.0,  -- S3: lobe sharpness (Blinn-like exponent; widened when blurred)
        RAIN_VISOR_LAYER_SCRATCH_FRES_K = 3.0,      -- S3: coverage boost at grazing view (CSP alpha = lerp(a, 1, F))
        RAIN_VISOR_LAYER_SCRATCH_ISO = 0.30,        -- dust halo share (screen sources)
        RAIN_VISOR_LAYER_SCRATCH_VEIL = 0.019,       -- diffuse sky veil
        RAIN_VISOR_LAYER_SCRATCH_PUPIL_MM = 0.2,    -- defocus = pupil / eye-to-visor distance (angle); S3: 0.5 (the authored detail shows)
        RAIN_VISOR_LAYER_SCRATCH_VISOR_MM = 74.0,   -- user 2026-12-04 (was 83); real eye-to-visor distance (full face ~40-60 mm)
        RAIN_VISOR_LAYER_SCRATCH_IMG_GAIN = 1.0,    -- screen sources (floodlights / headlights / sun disc) through the walls (0 = off)
        RAIN_VISOR_LAYER_SCRATCH_THR = 4.0,         -- screen sources: only radiance above THR x the scene mean counts
        RAIN_VISOR_LAYER_SCRATCH_HALO_LOD = 5.0,    -- dust halo blur (scene copy mip)


        RAIN_VISOR_LAYER_BAND_OPACITY = 1.00, -- top band blocks the scene (s55: was 0.92)
        RAIN_VISOR_LAYER_BAND_EXTERNAL_LIGHT = false,
        RAIN_VISOR_LAYER_BAND_UNLIT_BRIGHTNESS = 0.0001,
        RAIN_VISOR_LAYER_BAND_ALPHA_MIN = 0.09, -- txDIFF alpha where the band starts (BC alpha < 1)
        RAIN_VISOR_LAYER_BORDER_GREY = 0.00,  -- BODY_INT_BORDER_GLASSLINE
        RAIN_VISOR_LAYER_CULL_FLIP = false,   -- single-sided parts: cull front
        -- V2 housing materials (docs/RAINFX_VISOR_LAYER.md §8)
        RAIN_VISOR_LAYER_NORMAL_FLIP_G = false,
        RAIN_VISOR_LAYER_FRAME_NORMAL = 1.76,
        RAIN_VISOR_LAYER_FRAME_SPEC = 1.03,
        RAIN_VISOR_LAYER_FRAME_GLOSS = 0.72,
        RAIN_VISOR_LAYER_RUBBER_NORMAL = 1.00,
        RAIN_VISOR_LAYER_RUBBER_SPEC = 0.50,
        RAIN_VISOR_LAYER_RUBBER_GLOSS = 0.50,
        RAIN_VISOR_LAYER_FABRIC_NORMAL = 1.00,
        RAIN_VISOR_LAYER_FABRIC_SHEEN = 0.74,
        RAIN_VISOR_LAYER_FABRIC_SHEEN_POWER = 1.0,
        RAIN_VISOR_LAYER_FABRIC_SPEC = 0.0,
        RAIN_VISOR_LAYER_FABRIC_GLOSS = 0.60,
        RAIN_VISOR_LAYER_FABRIC_LIT_LIFT = 1.75, -- s51: x spec x mask x N.L, direct light only
        -- s51: interior mirror. Overlay-drawn visor meshes are shown in the
        -- MIRROR pass (stock materials, coloured) and the grey shadow probe
        -- is hidden there; in the main pass it is the other way round.
        -- Meshes NOT drawn by the overlay always follow their Visible box.
        RAIN_VISOR_LAYER_MIRROR_STOCK = true,
        RAIN_GLASS_DEPTH_REVERSED = false,
        -- Visor KN5 motion stencil (CSP: 1 = reduced TAA, 0.5 = extra TAA,
        -- < 0 = untouched). Anti-ghosting test for fast camera motion.
        RAIN_VISOR_MOTION_STENCIL = -1.0,
        -- DLSS shimmer diagnosis (docs/RAINFX_VISOR_GLASS.md §6). Every KN5
        -- mesh of the visor shimmers, even a plain diffuse one, while the
        -- render.mesh drops do not: the suspect is the per-node motion
        -- (previous world transform) of the camera-locked hierarchy.
        -- T1: clear the stored motion of the whole chain every frame.
        RAIN_VISOR_MOTION_TEST_CLEAR = false,
        -- T2: re-apply the camera transform at render time
        -- ('main.track.opaque'), after every camera script has run.
        RAIN_VISOR_MOTION_TEST_LATE = false,
        -- T3: draw this one KN5 mesh ourselves with render.mesh (flat lit
        -- test shader) and hide it in the normal pass. '' = off.
        -- Example: 'GLASS_COAT_FX'. Compare it with its neighbours under DLSS.
        RAIN_VISOR_REDRAW_TEST_MESH = '',     -- diagnostic only: keep '' in normal use
        
        
        RAIN_GLASS_SURFACE_OFFSET_M = 0.00005,
        
        RAIN_PERFORMANCE_PROFILING = false, -- optional CPU clocks and diagnostic counters
        

    },
})


------------------------------------------------------------
-- Hardcoded profile defaults
--
-- This table is the single source of truth for Reset.
------------------------------------------------------------

local DEFAULT_PROFILE1 = {
    
    PITCH = 1.5600,
    YAW   = 0.0000,
    ROLL  = 0.0000,

    OFFSET_X = 0.0000,
    OFFSET_Y = 0.0433,
    OFFSET_Z = -0.0792,

    SCALE = 1.0000,

    NEARCLIP = 0.0031,

    ENABLE_MOTION   = 0,
    
    MOTION_GAIN_X   = 0.00009,
    MOTION_GAIN_Y   = 0.00006,
    MOTION_GAIN_Z   = 0.00007,
    
    MOTION_SMOOTHING = 30.0,
    MOTION_SHARPNESS = 1.11,
    
    MOTION_LIMIT_X  = 0.025,
    MOTION_LIMIT_Y  = 0.020,
    MOTION_LIMIT_Z  = 0.020,

    HIDE_DRIVER_HELMET = 1,
}


local DEFAULT_PROFILE2 = {
    PITCH = -6.76,
    YAW   = 0.0000,
    ROLL  = 0.0000,

    OFFSET_X = 0.0000,
    OFFSET_Y = 0.0433,
    OFFSET_Z = 0.03040,

    SCALE = 1.0000,

    NEARCLIP = 0.0080,
    
    ENABLE_MOTION   = 0,
    
    MOTION_GAIN_X   = 0.00009,
    MOTION_GAIN_Y   = 0.00006,
    MOTION_GAIN_Z   = 0.00007,
    
    MOTION_SMOOTHING = 30.0,
    MOTION_SHARPNESS = 1.11,
    
    MOTION_LIMIT_X  = 0.025,
    MOTION_LIMIT_Y  = 0.020,
    MOTION_LIMIT_Z  = 0.020,

    HIDE_DRIVER_HELMET = 1,
}


local DEFAULT_PROFILE3 = {
    PITCH = -6.76,
    YAW   = 0.0000,
    ROLL  = 0.0000,

    OFFSET_X = 0.0000,
    OFFSET_Y = 0.0433,
    OFFSET_Z = 0.03040,

    SCALE = 1.0000,

    NEARCLIP = 0.0010,
    
    ENABLE_MOTION   = 0,
    
    MOTION_GAIN_X   = 0.00009,
    MOTION_GAIN_Y   = 0.00006,
    MOTION_GAIN_Z   = 0.00007,
    
    MOTION_SMOOTHING = 30.0,
    MOTION_SHARPNESS = 1.11,
    
    MOTION_LIMIT_X  = 0.025,
    MOTION_LIMIT_Y  = 0.020,
    MOTION_LIMIT_Z  = 0.020,

    HIDE_DRIVER_HELMET = 1,
}


------------------------------------------------------------
-- Scene references
------------------------------------------------------------

local carsRoot = nil

local cameraAnchor = nil    -- Temporal Crash Patches v2.0.0 Restore

local cameraRoot = nil
local offsetNode = nil
local motionNode = nil
local scaleNode = nil
local axisPitchNode = nil
local axisYawNode = nil
local axisRollNode = nil

local visor = nil


------------------------------------------------------------
-- Runtime state
------------------------------------------------------------


local initialized = false

local shaderInitialized = false

local materialInputApplyRequested = false   -- It helps to trigger when you presses 'Enter' on inputtext


    --------------------------------------------------------
    -- v0.5.0 Real Neck CameraFX
    --------------------------------------------------------
    
    local driverNeck = nil      --  Store 1st neck

    local driverNecks = {}      --  Debug: Store all neck found 
    local driverHeads = {}      --  Visiblilty control : we need to get all driver heads to hide them completely

    local headFoundLogged = false
    local nekFoundLogged = false
    
    
    --------------------------------------------------------
    -- v0.6.0 Rain Drop 
    --------------------------------------------------------
    local rainTargetMesh = nil


    ------------------------------------------------------------
    -- Head Observation State
    ------------------------------------------------------------

    local function createRealCamDebugState()
        return {
            referencePosition = nil,
            previousPosition = nil,
        
            referenceLook = nil,
            previousLook = nil,
        
            referenceUp = nil,
            previousUp = nil,
        
            debugTimer = 0,
        }
    end

    local realCamDebugStates = {}


------------------------------------------------------------
-- Material editor state (VISOR_GLASS_EXT_DIRT prototype)
------------------------------------------------------------

local materialEditWindowOpen = false    -- Visibility flag for the floating material editor window


------------------------------------------------------------
-- Motion state
------------------------------------------------------------

local previousVelocity = nil
    
local motionCurrent = vec3(
    0,
    0,
    0
)


--------------------------------------------------------
-- Rain flow state
--------------------------------------------------------

local rainAccelerationCurrent = vec3(0, 0, 0)

local motionTarget= vec3(
    0,
    0,
    0
)

local textDebugMotion = nil


------------------------------------------------------------
-- Camera vectors
------------------------------------------------------------

local worldUp = vec3(0, 1, 0)


------------------------------------------------------------
-- Active profile helpers
------------------------------------------------------------

local activeProfile = 1
local activeEnableMode = 1


local function getProfile(profileIndex)

    if profileIndex == 2 then
        return cfg.PROFILE_2
        
    elseif profileIndex == 3 then
        return cfg.PROFILE_3

    end

    return cfg.PROFILE_1
end


local function getActiveProfile()

    return getProfile(activeProfile)

end


------------------------------------------------------------
-- Runtime transform state
------------------------------------------------------------

local activeOffset = vec3()
local activeScale = 1.0

local activePitch = 0.0
local activeYaw = 0.0
local activeRoll = 0.0

local activeNearclip = 0.0181

local activeEnableMotion = 1
local activeMotionGainX = 0.0
local activeMotionGainY = 0.0
local activeMotionGainZ = 0.0
local activeMotionSmoothing = 0.0
local activeMotionSharpness = 0.0
local activeMotionLimitX = 0.0
local activeMotionLimitY = 0.0
local activeMotionLimitZ = 0.0

local lastScale = -1

local lastPitch = 99999
local lastYaw = 99999
local lastRoll = 99999


------------------------------------------------------------
-- Profile save/load
------------------------------------------------------------

local function loadProfiles()

    local config = ac.INIConfig.load(settingsFile)

    local p1 = config:mapSection('PROFILE_1', DEFAULT_PROFILE1)
    local p2 = config:mapSection('PROFILE_2', DEFAULT_PROFILE2)
    local p3 = config:mapSection('PROFILE_3', DEFAULT_PROFILE3)


    for key, value in pairs(p1) do
        cfg.PROFILE_1[key] = value
    end
    
    
    for key, value in pairs(p2) do
        cfg.PROFILE_2[key] = value
    end
    

    for key, value in pairs(p3) do
        cfg.PROFILE_3[key] = value
    end


    local generalProfile = config:mapSection('GENERAL', cfg.GENERAL)

    local activePrfRaw = generalProfile.ACTIVE or 1

    local enableModRaw = generalProfile.ENABLE


    ac.log(
        appNameDebug
        .. ' generalProfile.ENABLE = '
        .. tostring( generalProfile.ENABLE)
    )


    activeProfile = math.clamp(
        math.floor(activePrfRaw or 1),
        1,
        3
    )
    
    local enableModClamped = math.clamp(
        math.floor(enableModRaw or 1),
        1,
        2
    )
    
    cfg.GENERAL.ACTIVE = activeProfile

    cfg.GENERAL.ENABLE = enableModClamped


    activeEnableMode = enableModClamped
    -- (tonumber(enableMod.ENABLE) or 1) ~= 0


    --------------------------------------------------------
    -- Per-mesh visibility
    --------------------------------------------------------

    for _, editor in ipairs(MATERIAL_EDITORS or {}) do
        local visibleValue = config:get(
            MESH_VISIBILITY_SECTION,
            editor.meshName,
            editor.visible and 1 or 0
        )

        editor.visible = visibleValue ~= 0

        if editor.targetMesh
            and #editor.targetMesh > 0 then
            editor.targetMesh:setVisible(editor.visible, false)
        end
    end


    ac.log(
        appNameDebug
        .. ' cfg.GENERAL.ENABLE = '
        .. tostring(cfg.GENERAL.ENABLE)
    )

end


local function saveProfiles()
    local p1 = cfg.PROFILE_1
    local p2 = cfg.PROFILE_2
    local p3 = cfg.PROFILE_3

    local meshVisibilityLines = {}

    for _, editor in ipairs(MATERIAL_EDITORS or {}) do
        meshVisibilityLines[#meshVisibilityLines + 1] =
            string.format(
                '%s=%d',
                editor.meshName,
                editor.visible and 1 or 0
            )
    end

    local meshVisibilityContent =
        table.concat(meshVisibilityLines, '\n')

    local content = string.format([[
[GENERAL]
ACTIVE=%d
ENABLE=%d

[PROFILE_1]
PITCH=%.6f
YAW=%.6f
ROLL=%.6f
OFFSET_X=%.6f
OFFSET_Y=%.6f
OFFSET_Z=%.6f
SCALE=%.6f
NEARCLIP=%.6f
ENABLE_MOTION=%d
MOTION_GAIN_X=%.8f
MOTION_GAIN_Y=%.8f
MOTION_GAIN_Z=%.8f
MOTION_SMOOTHING=%.6f
MOTION_SHARPNESS=%.6f
MOTION_LIMIT_X=%.6f
MOTION_LIMIT_Y=%.6f
MOTION_LIMIT_Z=%.6f
HIDE_DRIVER_HELMET=%d

[PROFILE_2]
PITCH=%.6f
YAW=%.6f
ROLL=%.6f
OFFSET_X=%.6f
OFFSET_Y=%.6f
OFFSET_Z=%.6f
SCALE=%.6f
NEARCLIP=%.6f
ENABLE_MOTION=%d
MOTION_GAIN_X=%.8f
MOTION_GAIN_Y=%.8f
MOTION_GAIN_Z=%.8f
MOTION_SMOOTHING=%.6f
MOTION_SHARPNESS=%.6f
MOTION_LIMIT_X=%.6f
MOTION_LIMIT_Y=%.6f
MOTION_LIMIT_Z=%.6f
HIDE_DRIVER_HELMET=%d

[PROFILE_3]
PITCH=%.6f
YAW=%.6f
ROLL=%.6f
OFFSET_X=%.6f
OFFSET_Y=%.6f
OFFSET_Z=%.6f
SCALE=%.6f
NEARCLIP=%.6f
ENABLE_MOTION=%d
MOTION_GAIN_X=%.8f
MOTION_GAIN_Y=%.8f
MOTION_GAIN_Z=%.8f
MOTION_SMOOTHING=%.6f
MOTION_SHARPNESS=%.6f
MOTION_LIMIT_X=%.6f
MOTION_LIMIT_Y=%.6f
MOTION_LIMIT_Z=%.6f
HIDE_DRIVER_HELMET=%d

[MESH_VISIBILITY]
%s
]],
        cfg.GENERAL.ACTIVE,
        cfg.GENERAL.ENABLE,

        p1.PITCH,
        p1.YAW,
        p1.ROLL,
        p1.OFFSET_X,
        p1.OFFSET_Y,
        p1.OFFSET_Z,
        p1.SCALE,
        p1.NEARCLIP,
        p1.ENABLE_MOTION,
        p1.MOTION_GAIN_X,
        p1.MOTION_GAIN_Y,
        p1.MOTION_GAIN_Z,
        p1.MOTION_SMOOTHING,
        p1.MOTION_SHARPNESS,
        p1.MOTION_LIMIT_X,
        p1.MOTION_LIMIT_Y,
        p1.MOTION_LIMIT_Z,
        p1.HIDE_DRIVER_HELMET,

        p2.PITCH,
        p2.YAW,
        p2.ROLL,
        p2.OFFSET_X,
        p2.OFFSET_Y,
        p2.OFFSET_Z,
        p2.SCALE,
        p2.NEARCLIP,
        p2.ENABLE_MOTION,
        p2.MOTION_GAIN_X,
        p2.MOTION_GAIN_Y,
        p2.MOTION_GAIN_Z,
        p2.MOTION_SMOOTHING,
        p2.MOTION_SHARPNESS,
        p2.MOTION_LIMIT_X,
        p2.MOTION_LIMIT_Y,
        p2.MOTION_LIMIT_Z,
        p2.HIDE_DRIVER_HELMET,

        p3.PITCH,
        p3.YAW,
        p3.ROLL,
        p3.OFFSET_X,
        p3.OFFSET_Y,
        p3.OFFSET_Z,
        p3.SCALE,
        p3.NEARCLIP,
        p3.ENABLE_MOTION,
        p3.MOTION_GAIN_X,
        p3.MOTION_GAIN_Y,
        p3.MOTION_GAIN_Z,
        p3.MOTION_SMOOTHING,
        p3.MOTION_SHARPNESS,
        p3.MOTION_LIMIT_X,
        p3.MOTION_LIMIT_Y,
        p3.MOTION_LIMIT_Z,
        p3.HIDE_DRIVER_HELMET,

        meshVisibilityContent
    )

    io.save(settingsFile, content)

end


local function applyActiveProfileToRuntime()

    local p = getActiveProfile()


    activeEnableMode = cfg.GENERAL.ENABLE


    activeOffset:set(
        p.OFFSET_X,
        p.OFFSET_Y,
        p.OFFSET_Z
    )

    activeScale = p.SCALE

    activePitch = p.PITCH
    activeYaw = p.YAW
    activeRoll = p.ROLL

    -- section 262a: camera-anchor override computed from the neck-anchored values (runtime only, profile untouched)
    if rainDynamicSceneCopyState.v2cInject and rainDynamicSceneCopyState.camStore then
        rainDynamicSceneCopyState.v2cInject(p)
    end

    activeNearclip = p.NEARCLIP


    -- Profile-specific G-force motion settings
    -- Runtime motion code should read these active values.

    activeEnableMotion = p.ENABLE_MOTION

    activeMotionGainX = p.MOTION_GAIN_X
    activeMotionGainY = p.MOTION_GAIN_Y
    activeMotionGainZ = p.MOTION_GAIN_Z

    activeMotionSmoothing = p.MOTION_SMOOTHING
    activeMotionSharpness = p.MOTION_SHARPNESS

    activeMotionLimitX = p.MOTION_LIMIT_X
    activeMotionLimitY = p.MOTION_LIMIT_Y
    activeMotionLimitZ = p.MOTION_LIMIT_Z


    ac.overrideCameraClipPlanes(activeNearclip, ac.getSim().cameraClipFar)

end


------------------------------------------------------------
-- Profile switching
------------------------------------------------------------

local function setActiveProfile(index)

    index = math.clamp(
        math.floor(index),
        1,
        3
    )

    if activeProfile == index then
        return false
    end

    activeProfile = index

    cfg.GENERAL.ACTIVE =
        activeProfile


    applyActiveProfileToRuntime()

    
    saveProfiles()


    --------------------------------------------------------
    -- Force transform refresh
    --------------------------------------------------------

    lastScale = -1
    lastPitch = 99999
    lastYaw = 99999
    lastRoll = 99999

    return true

end


------------------------------------------------------------
-- Profile value setters
------------------------------------------------------------

local function setProfileValue(
    key,
    value
)

    local p =
        getActiveProfile()


    if p[key] == value then
        return
    end


    if key == 'ENABLE_MODE' then        
        cfg.GENERAL.ENABLE = value

    else        
        p[key] = value        

    end

    
    applyActiveProfileToRuntime()

    
    saveProfiles()

    
    --------------------------------------------------------
    -- Force transform update
    --------------------------------------------------------

    if key == 'SCALE' then
        lastScale = -1
    elseif key == 'PITCH' then
        lastPitch = 99999
    elseif key == 'YAW' then
        lastYaw = 99999
    elseif key == 'ROLL' then
        lastRoll = 99999
    end

end


------------------------------------------------------------
-- Reset one profile value to hardcoded default
------------------------------------------------------------

local function resetProfileValue(key)

    local defaultValue = nil

    if activeProfile == 1 then
    
        defaultValue = DEFAULT_PROFILE1[key]
        
         --ac.log('RealVisor: default_profile1_key=' .. tostring(key) .. ' value=' .. defaultValue)

    elseif activeProfile == 2 then
    
        defaultValue = DEFAULT_PROFILE2[key]
        
        --ac.log('RealVisor: default_profile2_key=' .. tostring(key) .. ' value=' .. defaultValue)
        
    elseif activeProfile == 3 then
        defaultValue = DEFAULT_PROFILE3[key]
        
    end


    if defaultValue == nil then
        return
    end

    setProfileValue(
        key,
        defaultValue
    )

end


------------------------------------------------------------
-- Reset entire active profile
------------------------------------------------------------

local function resetActiveProfile()

    local p =
        getActiveProfile()

    for key, value in pairs(DEFAULT_PROFILE) do
        p[key] = value
    end

    applyActiveProfileToRuntime()

    saveProfiles()

    lastScale = -1
    lastPitch = 99999
    lastYaw = 99999
    lastRoll = 99999

end


------------------------------------------------------------
-- Helper: profile Context Menu
------------------------------------------------------------

local function profileContextMenu(label, key)

    if ui.beginPopupContextItem('##'.. key .. '_context') then        
        
        --ac.log('RealVisor: popup opened key=' .. tostring(key))
        
        if ui.menuItem('Reset to Default') then

            --ac.log('RealVisor: Reset clicked key=' .. tostring(key))
            
            resetProfileValue(key)


        end


        ui.separator()

        local defaultValue = 
                activeProfile == 1 
                and DEFAULT_PROFILE1[key] 
                or activeProfile == 2 
                and DEFAULT_PROFILE2[key]
                or DEFAULT_PROFILE3[key]


        -- ac.log(
        --     appNameDebug
        --     ..' default key='
        --     .. tostring(key)
        --     .. ' value='
        --     .. tostring(defaultValue)
        -- )
        

        ui.text('Default: ' .. tostring(defaultValue))


        ui.endPopup()


    end

end

------------------------------------------------------------
-- Global Names
------------------------------------------------------------
local strMaterialEditorPopup = 'RealVisorMaterialEditor'


------------------------------------------------------------
-- Material Parameter Helpers
------------------------------------------------------------
local activeMaterialEditor = nil


------------------------------------------------------------
-- Custom Parameter Registry
------------------------------------------------------------
local PARAMS_KS_PERPIXEL = {

    -- Scalar
    { 
        name = 'ksAmbient',    
        type = 'float',   
        label = 'Ambient',  
        group = 'Base', 
        format = '%.3f'  
    },

    {
        name = 'ksDiffuse',
        type = 'float',   
        label = 'Diffuse',  
        group = 'Base', 
        format = '%.3f'  
    },

    {
        name = 'ksSpecular',    
        type = 'float',   
        label = 'Specular',  
        group = 'Base', 
        format = '%.3f'  
    },

    {
        name = 'ksSpecularEXP',    
        type = 'float',   
        label = 'Specular EXP',  
        group = 'Base', 
        format = '%.1f'  
    },

    {
        name = 'ksAlphaRef',    
        type = 'float',   
        label = 'Alpha Ref',  
        group = 'Base', 
        format = '%.3f'  
    },

    {    
        name = 'ksEmissive',    
        type = 'vec3',   
        label = 'Emissive',
        labelX = 'Emissive R',  
        labelY = 'Emissive G',  
        labelZ = 'Emissive B',  
        group = 'Emissive', 
        format = '%.3f',
        rangeMin = 0.000,
        rangeMax = 1.000
    }

}


local PARAMS_ST_PERPIXELNM_UVFLOW = {

    -- Scalar
    { 
        name = 'ksAmbient',    
        type = 'float',   
        label = 'Ambient',  
        group = 'Base', 
        format = '%.3f'  
    },

    {
        name = 'ksDiffuse',
        type = 'float',   
        label = 'Diffuse',  
        group = 'Base', 
        format = '%.3f'  
    },

    {
        name = 'ksSpecular',    
        type = 'float',   
        label = 'Specular',  
        group = 'Base', 
        format = '%.3f'  
    },

    {
        name = 'ksSpecularEXP',    
        type = 'float',   
        label = 'Specular EXP',  
        group = 'Base', 
        format = '%.1f'  
    },

    {
        name = 'ksAlphaRef',    
        type = 'float',   
        label = 'Alpha Ref',  
        group = 'Base', 
        format = '%.3f'  
    },

    {    
        name = 'fresnelC',
        type = 'float',   
        label = 'C',  
        group = 'Fresnel', 
        format = '%.3f'  
    },

    {    
        name = 'fresnelEXP',    
        type = 'float',   
        label = 'EXP',  
        group = 'Fresnel', 
        format = '%.2f'  
    },
    {
        name = 'fresnelMaxLevel',    
        type = 'float',   
        label = 'Max Level',  
        group = 'Fresnel', 
        format = '%.3f'  
    },

    {    
        name = 'extColoredReflection',    
        type = 'float',   
        label = 'ColoredReflection',  
        group = 'Colored Reflection', 
        format = '%.3f'  
    },

    {   
        name = 'extColoredReflectionN',    
        type = 'float',   
        label = 'ColoredReflectionN',  
        group = 'Colored Reflection', 
        format = '%.3f'  
    },
    
    {
        name = 'nmObjectSpace',    
        type = 'float',   
        label = 'Object Space',  
        group = 'Normal', 
        format = '%.3f'  
    },

    {
        name = 'NMmult',    
        type = 'float',   
        label = 'NM Mult',  
        group = 'Normal', 
        format = '%.3f'  
    },
    {
        name = 'detailNMmult',    
        type = 'float',   
        label = 'Detail NM mult',  
        group = 'Normal', 
        format = '%.3f'  
    },

    {
        name = 'uvMultX',
        type = 'float',   
        label = 'Mult X',  
        group = 'UV', 
        format = '%.3f'  
    },

    {
        name = 'uvMultY',    
        type = 'float',   
        label = 'Mult Y',  
        group = 'UV', 
        format = '%.3f'  
    },

    {
        name = 'uvOffsetX',    
        type = 'float',   
        label = 'Offset X',  
        group = 'UV', 
        format = '%.3f'  
    },
    
    {
        name = 'uvOffsetY',    
        type = 'float',   
        label = 'Offset Y',  
        group = 'UV', 
        format = '%.3f'  
    },


    -- Vector3
    {    
        name = 'ksEmissive',    
        type = 'vec3',   
        labelX = 'Emissive R',  
        labelY = 'Emissive G',  
        labelZ = 'Emissive B',  
        group = 'Emissive', 
        format = '%.3f',
        rangeMin = 0.000,
        rangeMax = 1.000
    },


    -- Vector2
    {    
        name = 'offsetDSpeed',    
        type = 'vec2',   
        labelX = 'D Speed X',  
        labelY = 'D Speed Y',  
        group = 'UV Animation', 
        format = '%.3f, %.3f',
        rangeMin = -500.000,
        rangeMax = 500.000      
    },

    {    
        name = 'offsetNMSpeed',    
        type = 'vec2',   
        labelX = 'NM Speed X',  
        labelY = 'NM Speed Y',  
        group = 'UV Animation', 
        format = '%.3f, %.3f',
        rangeMin = -500.000,
        rangeMax = 500.000      
    },

    { 
        name = 'offsetNMdetailSpeed',
        type = 'vec2',   
        labelX = 'Detail NM Speed X',  
        labelY = 'Detail NM Speed Y',  
        group = 'UV Animation', 
        format = '%.3f, %.3f',
        rangeMin = -500.000,
        rangeMax = 500.000        
    },

    {   
        name = 'pauseTiming',    
        type = 'vec2',   
        labelX = 'Pause Timing X',  
        labelY = 'Pause Timing Y',  
        group = 'UV Animation', 
        format = '%.3f, %.3f',
        rangeMin = -50000.000,
        rangeMax = 50000.000        
    },


    -- Boolean / 0 or 1
    {
        name = 'isAdditive',    
        type = 'bool',   
        label = 'Additive',  
        group = 'Flags' 
    },
    
    {   
        name = 'emAlphaFromDiffuse',    
        type = 'bool',   
        label = 'Emissive Alpha From Diffuse',  
        group = 'Flags'   
    },

    {   
        name = 'emClipOutside',    
        type = 'bool',   
        label = 'Emissive Clip Outside',  
        group = 'Flags'   
    }
}


local PARAMS_KS_PERPIXELNM_UV_MULT = {
    ------------------------------------------------------------
    -- ksPerPixelReflection
    ------------------------------------------------------------
    
    -- Scalar
    { 
        name = 'ksAmbient',    
        type = 'float',   
        label = 'Ambient',  
        group = 'Base', 
        format = '%.3f'  
    },

    {
        name = 'ksDiffuse',
        type = 'float',   
        label = 'Diffuse',  
        group = 'Base', 
        format = '%.3f'  
    },

    {
        name = 'ksSpecular',    
        type = 'float',   
        label = 'Specular',  
        group = 'Base', 
        format = '%.3f'  
    },

    {
        name = 'ksSpecularEXP',    
        type = 'float',   
        label = 'Specular EXP',  
        group = 'Base', 
        format = '%.1f'  
    },

    {
        name = 'ksAlphaRef',    
        type = 'float',   
        label = 'Alpha Ref',  
        group = 'Base', 
        format = '%.3f'  
    },

    
    {
        name = 'diffuseMult',    
        type = 'float',   
        label = 'Diffuse multiplier',  
        group = 'UV', 
        format = '%.3f'  
    },
    
    {
        name = 'normalMult',    
        type = 'float',   
        label = 'Diffuse multiplier',  
        group = 'UV', 
        format = '%.3f'  
    },

    {    
        name = 'bo',    
        type = 'vec2',   
        label = 'b.o',
        group = 'ETC', 
        format = '%.3f',
        rangeMin = 0.000,
        rangeMax = 1.000    
    },

    {    
        name = 'boh',    
        type = 'float',   
        label = 'b.o ',
        group = 'ETC', 
        format = '%.3f',
    },

    {    
        name = 'fresnelC',
        type = 'float',   
        label = 'C',  
        group = 'Fresnel', 
        format = '%.3f'  
    },

    {    
        name = 'fresnelEXP',    
        type = 'float',   
        label = 'EXP',  
        group = 'Fresnel', 
        format = '%.2f'  
    },

    {
        name = 'fresnelMaxLevel',    
        type = 'float',   
        label = 'Max Level',  
        group = 'Fresnel', 
        format = '%.3f'  
    },

    -- Vector3
    {    
        name = 'ksEmissive',    
        type = 'vec3',   
        labelX = 'Emissive R',  
        labelY = 'Emissive G',  
        labelZ = 'Emissive B',  
        group = 'Emissive', 
        format = '%.3f',
        rangeMin = 0.000,
        rangeMax = 1.000    
    }
}    


local PARAMS_KS_PERPIXEL_MULTIMAP_EMISSIVE = {

    -- Scalar
    { 
        name = 'ksAmbient',    
        type = 'float',   
        label = 'Ambient',  
        group = 'Base', 
        format = '%.3f'  
    },

    {
        name = 'ksDiffuse',
        type = 'float',   
        label = 'Diffuse',  
        group = 'Base', 
        format = '%.3f'  
    },

    {
        name = 'ksSpecular',    
        type = 'float',   
        label = 'Specular',  
        group = 'Base', 
        format = '%.3f'  
    },

    {
        name = 'ksSpecularEXP',    
        type = 'float',   
        label = 'Specular EXP',  
        group = 'Base', 
        format = '%.1f'  
    },

    {
        name = 'ksAlphaRef',    
        type = 'float',   
        label = 'Alpha Ref',  
        group = 'Base', 
        format = '%.3f'  
    },

    {    
        name = 'fresnelC',
        type = 'float',   
        label = 'C',  
        group = 'Fresnel', 
        format = '%.3f'  
    },

    {    
        name = 'fresnelEXP',    
        type = 'float',   
        label = 'EXP',  
        group = 'Fresnel', 
        format = '%.2f'  
    },
    {
        name = 'fresnelMaxLevel',    
        type = 'float',   
        label = 'Max Level',  
        group = 'Fresnel', 
        format = '%.3f'  
    },

    {    
        name = 'extColoredReflection',    
        type = 'float',   
        label = 'ColoredReflection',  
        group = 'Colored Reflection', 
        format = '%.3f'  
    },

    {   
        name = 'extColoredReflectionN',    
        type = 'float',   
        label = 'ColoredReflectionN',  
        group = 'Colored Reflection', 
        format = '%.3f'  
    },

    {   
        name = 'extColoredBaseReflect',    
        type = 'float',   
        label = 'Colored Base Reflect',  
        group = 'Colored Reflection', 
        format = '%.3f'  
    },    
    
    {
        name = 'detailUVMultiplier',    
        type = 'float',   
        label = 'Detail UV mult',  
        group = 'Detail', 
        format = '%.3f'  
    },
    
    {
        name = 'shadowBiasMult',    
        type = 'float',   
        label = 'Bias multiplier',  
        group = 'Shadow Adjustment', 
        format = '%.3f'  
    },
    
    {
        name = 'nmObjectSpace',    
        type = 'float',   
        label = 'Object Space (0= tangent 1= ObjectSpace)',  
        group = 'Normal', 
        format = '%.3f'  
    },

    {
        name = 'sunSpecular',    
        type = 'float',   
        label = 'Specular',  
        group = 'Sun', 
        format = '%.3f'  
    },

    {
        name = 'sunSpecularEXP',    
        type = 'float',   
        label = 'EXP',  
        group = 'Sun', 
        format = '%.3f'  
    },
    
    {
        name = 'emMirrorOffset',    
        type = 'float',   
        label = 'Mirror Offset',  
        group = 'Emissive', 
        format = '%.3f'  
    },

    -- Vector3
    {    
        name = 'emMirrorDir',    
        type = 'vec3',   
        label = 'Mirror Direction',
        labelX = 'Emissive R',  
        labelY = 'Emissive G',  
        labelZ = 'Emissive B',  
        group = 'Emissive', 
        format = '%.3f',
        rangeMin = -300.000,
        rangeMax = 300.000
    },

    {    
        name = 'ksEmissive',    
        type = 'vec3',   
        label = 'Emissive 0',
        labelX = 'Emissive R',  
        labelY = 'Emissive G',  
        labelZ = 'Emissive B',  
        group = 'Emissive', 
        format = '%.3f',
        rangeMin = 0.000,
        rangeMax = 1.000
    },

    {    
        name = 'ksEmissive1',    
        type = 'vec3',   
        label = 'Emissive 1',
        labelX = 'Emissive R',  
        labelY = 'Emissive G',  
        labelZ = 'Emissive B',  
        group = 'Emissive', 
        format = '%.3f',
        rangeMin = 0.000,
        rangeMax = 1.000
    },

    {    
        name = 'ksEmissive2',    
        type = 'vec3',   
        label = 'Emissive 2',
        labelX = 'Emissive R',  
        labelY = 'Emissive G',  
        labelZ = 'Emissive B',  
        group = 'Emissive', 
        format = '%.3f',
        rangeMin = 0.000,
        rangeMax = 1.000
    },

    {    
        name = 'ksEmissive3',    
        type = 'vec3',   
        label = 'Emissive 3',
        labelX = 'Emissive R',  
        labelY = 'Emissive G',  
        labelZ = 'Emissive B',  
        group = 'Emissive', 
        format = '%.3f',
        rangeMin = 0.000,
        rangeMax = 1.000
    },

    {    
        name = 'ksEmissive4',    
        type = 'vec3',   
        label = 'Emissive 4',
        labelX = 'Emissive R',  
        labelY = 'Emissive G',  
        labelZ = 'Emissive B',  
        group = 'Emissive', 
        format = '%.3f',
        rangeMin = 0.000,
        rangeMax = 1.000
    },

    {    
        name = 'ksEmissive5',    
        type = 'vec3',   
        label = 'Emissive 5',
        labelX = 'Emissive R',  
        labelY = 'Emissive G',  
        labelZ = 'Emissive B',  
        group = 'Emissive', 
        format = '%.3f',
        rangeMin = 0.000,
        rangeMax = 1.000
    },

    {    
        name = 'ksEmissive6',    
        type = 'vec3',   
        label = 'Emissive 6',
        labelX = 'Emissive R',  
        labelY = 'Emissive G',  
        labelZ = 'Emissive B',  
        group = 'Emissive', 
        format = '%.3f',
        rangeMin = 0.000,
        rangeMax = 1.000
    },
        
    {
        name = 'emChannelsMode',    
        type = 'float',   
        label = 'Channels Mode (need verify)',  
        group = 'Emissive', 
        format = '%.3f'  
    },

    {
        name = 'emMirrorChannel3As4',    
        type = 'float',   
        label = 'Mirror Channel 3 as 4 (need verify)',  
        group = 'Emissive', 
        format = '%.3f'  
    },

    {
        name = 'emMirrorChannel2As5',    
        type = 'float',   
        label = 'Mirror Channel 2 as 5 (need verify)',  
        group = 'Emissive', 
        format = '%.3f'  
    },

    {
        name = 'emMirrorChannel1As6',    
        type = 'float',   
        label = 'Mirror Channel 1 as 6 (need verify)',  
        group = 'Emissive', 
        format = '%.3f'  
    },

    {
        name = 'extBounceBack',    
        type = 'float',   
        label = 'Bounce Back (need verify)',  
        group = 'Bounce', 
        format = '%.3f'  
    },

    -- Boolean / 0 or 1
    {
        name = 'isAdditive',    
        type = 'bool',   
        label = 'Additive',  
        group = 'Flags' 
    },
 
    {
        name = 'useDetail',    
        type = 'bool',   
        label = 'use Detail texture',  
        group = 'Flags' 
    },

    {   
        name = 'emAlphaFromDiffuse',    
        type = 'bool',   
        label = 'Emissive Alpha From Diffuse',  
        group = 'Flags'   
    },

    {   
        name = 'emSkipDiffuseMap',    
        type = 'bool',   
        label = 'emissive Skip Diffuse Map',  
        group = 'Flags'   
    },


}


local PARAMS_KS_PERPIXEL_NM = {

    -- Scalar
    { 
        name = 'ksAmbient',    
        type = 'float',   
        label = 'Ambient',  
        group = 'Base', 
        format = '%.3f'  
    },

    {
        name = 'ksDiffuse',
        type = 'float',   
        label = 'Diffuse',  
        group = 'Base', 
        format = '%.3f'  
    },

    {
        name = 'ksSpecular',    
        type = 'float',   
        label = 'Specular',  
        group = 'Base', 
        format = '%.3f'  
    },

    {
        name = 'ksSpecularEXP',    
        type = 'float',   
        label = 'Specular EXP',  
        group = 'Base', 
        format = '%.1f'  
    },
    
    {
        name = 'ksAlphaRef',    
        type = 'float',   
        label = 'Alpha Ref',  
        group = 'Base', 
        format = '%.3f'  
    },

    -- Vector3
    {    
        name = 'ksEmissive',    
        type = 'vec3',   
        label = 'Emissive',
        labelX = 'Emissive R',  
        labelY = 'Emissive G',  
        labelZ = 'Emissive B',  
        group = 'Emissive', 
        format = '%.3f',
        rangeMin = 0.000,
        rangeMax = 1.000
    },
    
    {    
        name = 'fresnelC',
        type = 'float',   
        label = 'C',  
        group = 'Fresnel', 
        format = '%.3f'  
    },

    {    
        name = 'fresnelEXP',    
        type = 'float',   
        label = 'EXP',  
        group = 'Fresnel', 
        format = '%.2f'  
    },

    {
        name = 'fresnelMaxLevel',    
        type = 'float',   
        label = 'Max Level',  
        group = 'Fresnel', 
        format = '%.3f'  
    },
        
    {
        name = 'nmObjectSpace',    
        type = 'float',   
        label = 'Object Space',  
        group = 'Normal', 
        format = '%.3f'  
    },

    -- Vector3
    {    
        name = 'boh',    
        type = 'vec3',   
        label = 'boh',
        group = 'boh', 
        format = '%.3f',
        rangeMin = 0.000,
        rangeMax = 1.000
    },

    -- Boolean / 0 or 1
    {
        name = 'isAdditive',    
        type = 'bool',   
        label = 'Additive',  
        group = 'Flags' 
    },

}


local PARAMS_KS_PERPIXEL_MULTIMAP = {

    -- Scalar
    { 
        name = 'ksAmbient',    
        type = 'float',   
        label = 'Ambient',  
        group = 'Base', 
        format = '%.3f'  
    },

    {
        name = 'ksDiffuse',
        type = 'float',   
        label = 'Diffuse',  
        group = 'Base', 
        format = '%.3f'  
    },

    {
        name = 'ksSpecular',    
        type = 'float',   
        label = 'Specular',  
        group = 'Base', 
        format = '%.3f'  
    },

    {
        name = 'ksSpecularEXP',    
        type = 'float',   
        label = 'Specular EXP',  
        group = 'Base', 
        format = '%.1f'  
    },

    {
        name = 'ksAlphaRef',    
        type = 'float',   
        label = 'Alpha Ref',  
        group = 'Base', 
        format = '%.3f'  
    },

    {    
        name = 'fresnelC',
        type = 'float',   
        label = 'C',  
        group = 'Fresnel', 
        format = '%.3f'  
    },

    {    
        name = 'fresnelEXP',    
        type = 'float',   
        label = 'EXP',  
        group = 'Fresnel', 
        format = '%.2f'  
    },

    {
        name = 'fresnelMaxLevel',    
        type = 'float',   
        label = 'Max Level',  
        group = 'Fresnel', 
        format = '%.3f'  
    },
        
    {
        name = 'nmObjectSpace',    
        type = 'float',   
        label = 'Object Space',  
        group = 'Normal', 
        format = '%.3f'  
    },
    
    {
        name = 'detailUVMultiplier',    
        type = 'float',   
        label = 'UV Multiplier',  
        group = 'UV', 
        format = '%.3f'  
    },

    {
        name = 'shadowBiasMult',
        type = 'float',   
        label = 'shadow Bias Multiplier',  
        group = 'UV', 
        format = '%.3f'  
    },

    {
        name = 'sunSpecular',
        type = 'float',   
        label = 'Specular',  
        group = 'Sun', 
        format = '%.3f'  
    },

    {
        name = 'sunSpecularEXP',
        type = 'float',   
        label = 'EXP',  
        group = 'Sun', 
        format = '%.3f'  
    },

    -- Vector3
    {    
        name = 'ksEmissive',    
        type = 'vec3',   
        label = 'Emissive',
        labelX = 'Emissive R',  
        labelY = 'Emissive G',  
        labelZ = 'Emissive B',  
        group = 'Emissive', 
        format = '%.3f',
        rangeMin = 0.000,
        rangeMax = 1.000
    },

    -- Vector4
    -- There's 4Vec types called damageZones not bindings yet

    -- Boolean / 0 or 1
    {
        name = 'isAdditive',    
        type = 'bool',   
        label = 'Additive',  
        group = 'Flags' 
    },
    
    {   
        name = 'useDetail',    
        type = 'bool',   
        label = 'use Detail texture',  
        group = 'Flags'   
    }

}


local PARAMS_KS_PERPIXEL_MULTIMAP_NMDETAIL = {

    -- Scalar
    { 
        name = 'ksAmbient',    
        type = 'float',   
        label = 'Ambient',  
        group = 'Base', 
        format = '%.3f'  
    },

    {
        name = 'ksDiffuse',
        type = 'float',   
        label = 'Diffuse',  
        group = 'Base', 
        format = '%.3f'  
    },

    {
        name = 'ksSpecular',    
        type = 'float',   
        label = 'Specular',  
        group = 'Base', 
        format = '%.3f'  
    },

    {
        name = 'ksSpecularEXP',    
        type = 'float',   
        label = 'Specular EXP',  
        group = 'Base', 
        format = '%.1f'  
    },

    {
        name = 'ksAlphaRef',    
        type = 'float',   
        label = 'Alpha Ref',  
        group = 'Base', 
        format = '%.3f'  
    },

    {    
        name = 'fresnelC',
        type = 'float',   
        label = 'C',  
        group = 'Fresnel', 
        format = '%.3f'  
    },

    {    
        name = 'fresnelEXP',    
        type = 'float',   
        label = 'EXP',  
        group = 'Fresnel', 
        format = '%.2f'  
    },

    {
        name = 'fresnelMaxLevel',    
        type = 'float',   
        label = 'Max Level',  
        group = 'Fresnel', 
        format = '%.3f'  
    },

    {
        name = 'detailUVMultiplier',    
        type = 'float',   
        label = 'UV Multiplier',  
        group = 'UV', 
        format = '%.3f'  
    },

    {
        name = 'shadowBiasMult',
        type = 'float',   
        label = 'shadow Bias Multiplier',  
        group = 'UV', 
        format = '%.3f'  
    },

    {
        name = 'detailNormalBlend',
        type = 'float',   
        label = 'detail Normal Blend (float or 0/1 ? pls check it out)',  
        group = 'Extras', 
        format = '%.3f'  
    },

    -- Vector3
    {    
        name = 'ksEmissive',    
        type = 'vec3',   
        label = 'Emissive',
        labelX = 'Emissive R',  
        labelY = 'Emissive G',  
        labelZ = 'Emissive B',  
        group = 'Emissive', 
        format = '%.3f',
        rangeMin = 0.000,
        rangeMax = 1.000
    },


    -- Boolean / 0 or 1
    {
        name = 'isAdditive',    
        type = 'bool',   
        label = 'Additive',  
        group = 'Flags' 
    },
    
    {   
        name = 'useDetail',    
        type = 'bool',   
        label = 'use Detail texture',  
        group = 'Flags'   
    }
}


local PARAMS_KS_PERPIXEL_MULTIMAP_SIMPLE_REFL = {

    -- Scalar
    { 
        name = 'ksAmbient',    
        type = 'float',   
        label = 'Ambient',  
        group = 'Base', 
        format = '%.3f'  
    },

    {
        name = 'ksDiffuse',
        type = 'float',   
        label = 'Diffuse',  
        group = 'Base', 
        format = '%.3f'  
    },

    {
        name = 'ksSpecular',    
        type = 'float',   
        label = 'Specular',  
        group = 'Base', 
        format = '%.3f'  
    },

    {
        name = 'ksSpecularEXP',    
        type = 'float',   
        label = 'Specular EXP',  
        group = 'Base', 
        format = '%.1f'  
    },

    {
        name = 'ksAlphaRef',    
        type = 'float',   
        label = 'Alpha Ref',  
        group = 'Base', 
        format = '%.3f'  
    },

    {    
        name = 'fresnelC',
        type = 'float',   
        label = 'C',  
        group = 'Fresnel', 
        format = '%.3f'  
    },

    {    
        name = 'fresnelEXP',    
        type = 'float',   
        label = 'EXP',  
        group = 'Fresnel', 
        format = '%.2f'  
    },

    {
        name = 'fresnelMaxLevel',    
        type = 'float',   
        label = 'Max Level',  
        group = 'Fresnel', 
        format = '%.3f'  
    },
        
    {
        name = 'nmObjectSpace',    
        type = 'float',   
        label = 'Object Space',  
        group = 'Normal', 
        format = '%.3f'  
    },
    
    {
        name = 'detailUVMultiplier',    
        type = 'float',   
        label = 'UV Multiplier',  
        group = 'UV', 
        format = '%.3f'  
    },

    {
        name = 'shadowBiasMult',
        type = 'float',   
        label = 'shadow Bias Multiplier',  
        group = 'UV', 
        format = '%.3f'  
    },

    -- Vector3
    {    
        name = 'ksEmissive',    
        type = 'vec3',   
        label = 'Emissive',
        labelX = 'Emissive R',  
        labelY = 'Emissive G',  
        labelZ = 'Emissive B',  
        group = 'Emissive', 
        format = '%.3f',
        rangeMin = 0.000,
        rangeMax = 1.000
    },


    -- Boolean / 0 or 1
    {
        name = 'isAdditive',    
        type = 'bool',   
        label = 'Additive',  
        group = 'Flags' 
    },
    
    {   
        name = 'useDetail',    
        type = 'bool',   
        label = 'use Detail texture',  
        group = 'Flags'   
    }

}


local PARAMS_KS_WINDSCREEN = {
    ------------------------------------------------------------
    -- ksWindScreen
    ------------------------------------------------------------
    
    -- Scalar
    { 
        name = 'ksAmbient',    
        type = 'float',   
        label = 'Ambient',  
        group = 'Base', 
        format = '%.3f'  
    },

    {
        name = 'ksDiffuse',
        type = 'float',   
        label = 'Diffuse',  
        group = 'Base', 
        format = '%.3f'  
    },

    {
        name = 'ksSpecular',    
        type = 'float',   
        label = 'Specular',  
        group = 'Base', 
        format = '%.3f'  
    },

    {
        name = 'ksSpecularEXP',    
        type = 'float',   
        label = 'Specular EXP',  
        group = 'Base', 
        format = '%.1f'  
    },

    {
        name = 'ksAlphaRef',    
        type = 'float',   
        label = 'Alpha Ref',  
        group = 'Base', 
        format = '%.3f'  
    },

    -- Vector3
    {    
        name = 'ksEmissive',    
        type = 'vec3',   
        labelX = 'Emissive R',  
        labelY = 'Emissive G',  
        labelZ = 'Emissive B',  
        group = 'Emissive', 
        format = '%.3f',
        rangeMin = 0.000,
        rangeMax = 1.000    
    },
}    


local PARAMS_KS_PERPIXEL_REFLECTION = {
    ------------------------------------------------------------
    -- ksPerPixelReflection
    ------------------------------------------------------------
    
    -- Scalar
    { 
        name = 'ksAmbient',    
        type = 'float',   
        label = 'Ambient',  
        group = 'Base', 
        format = '%.3f'  
    },

    {
        name = 'ksDiffuse',
        type = 'float',   
        label = 'Diffuse',  
        group = 'Base', 
        format = '%.3f'  
    },

    {
        name = 'ksSpecular',    
        type = 'float',   
        label = 'Specular',  
        group = 'Base', 
        format = '%.3f'  
    },

    {
        name = 'ksSpecularEXP',    
        type = 'float',   
        label = 'Specular EXP',  
        group = 'Base', 
        format = '%.1f'  
    },

    {
        name = 'ksAlphaRef',    
        type = 'float',   
        label = 'Alpha Ref',  
        group = 'Base', 
        format = '%.3f'  
    },

    {    
        name = 'fresnelC',
        type = 'float',   
        label = 'C',  
        group = 'Fresnel', 
        format = '%.3f'  
    },

    {    
        name = 'fresnelEXP',    
        type = 'float',   
        label = 'EXP',  
        group = 'Fresnel', 
        format = '%.2f'  
    },

    {
        name = 'fresnelMaxLevel',    
        type = 'float',   
        label = 'Max Level',  
        group = 'Fresnel', 
        format = '%.3f'  
    },

    -- Vector3
    {    
        name = 'ksEmissive',    
        type = 'vec3',   
        labelX = 'Emissive R',  
        labelY = 'Emissive G',  
        labelZ = 'Emissive B',  
        group = 'Emissive', 
        format = '%.3f',
        rangeMin = 0.000,
        rangeMax = 1.000    
    },

    -- Boolean / 0 or 1
    {
        name = 'isAdditive',    
        type = 'bool',   
        label = 'Additive',  
        group = 'Flags' 
    },
}    


local PARAMS_KS_PERPIXEL_ALPHA = {
    ------------------------------------------------------------
    -- ksWindScreen
    ------------------------------------------------------------
    
    -- Scalar
    { 
        name = 'ksAmbient',    
        type = 'float',   
        label = 'Ambient',  
        group = 'Base', 
        format = '%.3f'  
    },

    {
        name = 'ksDiffuse',
        type = 'float',   
        label = 'Diffuse',  
        group = 'Base', 
        format = '%.3f'  
    },

    {
        name = 'ksSpecular',    
        type = 'float',   
        label = 'Specular',  
        group = 'Base', 
        format = '%.3f'  
    },

    {
        name = 'ksSpecularEXP',    
        type = 'float',   
        label = 'Specular EXP',  
        group = 'Base', 
        format = '%.1f'  
    },

    {
        name = 'ksAlphaRef',    
        type = 'float',   
        label = 'Alpha Ref',  
        group = 'Base', 
        format = '%.3f'  
    },

    {
        name = 'alpha',    
        type = 'float',   
        label = 'Final Alpha',  
        group = 'Base', 
        format = '%.3f'  
    },

    -- Vector3
    {    
        name = 'ksEmissive',    
        type = 'vec3',   
        labelX = 'Emissive R',  
        labelY = 'Emissive G',  
        labelZ = 'Emissive B',  
        group = 'Emissive', 
        format = '%.3f',
        rangeMin = 0.000,
        rangeMax = 1.000    
    },
}    


    ------------------------------------------------------------
    -- Material Definition
    ------------------------------------------------------------
    MATERIAL_EDITORS = {


        ------------------------------------------------------------
        -- materials profile: visor_lando_2025Champion_maxquality.kn5 
        ------------------------------------------------------------

        {
            id = 'FXCOAT',

            meshName = 
                'GLASS_COAT_FX',

            materialName = 
                'DUMMY',

            targetMesh = nil,
            materialQueryRef = nil,

            parameters = 
                PARAMS_KS_PERPIXEL_ALPHA,

            values = {},

            inputBuffers = {},
            
            loaded = false,
            lastError = nil,

            visible = true,
        },
        {
            id = 'FXEXT',

            meshName = 
                'GLASS_EXT_FX',

            materialName = 
                'DUMMY',

            targetMesh = nil,
            materialQueryRef = nil,

            parameters = 
                PARAMS_KS_PERPIXEL_ALPHA,

            values = {},

            inputBuffers = {},
            
            loaded = false,
            lastError = nil,

            visible = true,
        },
        {
            id = 'FXINT',

            meshName = 
                'GLASS_INT_FX',

            materialName = 
                'DUMMY',

            targetMesh = nil,
            materialQueryRef = nil,

            parameters = 
                PARAMS_KS_PERPIXEL_ALPHA,

            values = {},

            inputBuffers = {},
            
            loaded = false,
            lastError = nil,

            visible = true,
        },
        {
            id = 'RAINFX',

            meshName = 
                'GLASS_RAINFX',

            materialName = 
                'DUMMY',

            targetMesh = nil,
            materialQueryRef = nil,

            parameters = 
                PARAMS_KS_PERPIXEL_ALPHA,

            values = {},

            inputBuffers = {},
            
            loaded = false,
            lastError = nil,

            visible = true,
        },
				
        {
            id = 'E1BAND',

            meshName = 
                'BAND_INNER',

            materialName = 
                'mtBODY_GLASSLINE',

            targetMesh = nil,
            materialQueryRef = nil,

            parameters = 
                PARAMS_KS_PERPIXEL_NM,

            values = {},

            inputBuffers = {},
            
            loaded = false,
            lastError = nil,

            visible = true,
        },
        
        {
            id = 'E1FABRIC',

            meshName = 
                'BODY_FABRIC_TRACE',

            materialName = 
                'mtBODY_FABRIC',

            targetMesh = nil,
            materialQueryRef = nil,

            parameters = 
                PARAMS_KS_PERPIXEL_MULTIMAP,

            values = {},

            inputBuffers = {},
            
            loaded = false,
            lastError = nil,

            visible = true,
        },

                
        {
            id = 'KN5FABRIC',

            meshName = 
                'BODY_FABRIC_CULL',

            materialName = 
                'mtBODY_FABRIC',

            targetMesh = nil,
            materialQueryRef = nil,

            parameters = 
                PARAMS_KS_PERPIXEL_MULTIMAP,

            values = {},

            inputBuffers = {},
            
            loaded = false,
            lastError = nil,

            visible = true,
        },

        {
            id = 'KN5BODY',

            meshName = 
                'FRAME_MAIN',

            materialName = 
                'mtBODY_FRAME',

            targetMesh = nil,
            materialQueryRef = nil,

            parameters = 
                PARAMS_KS_PERPIXEL_MULTIMAP,

            values = {},

            inputBuffers = {},
            
            loaded = false,
            lastError = nil,

            visible = true,
        },


        {
            id = 'KN5FACE',

            meshName = 
                'DRIVER_FACE',

            materialName = 
                'mtHQFACE',

            targetMesh = nil,
            materialQueryRef = nil,

            parameters = 
                PARAMS_KS_PERPIXEL_MULTIMAP,

            values = {},

            inputBuffers = {},
            
            loaded = false,
            lastError = nil,

            visible = true,
        },        

        {
            id = 'KN5BALA',

            meshName = 
                'DRIVER_BALAKLAVA',

            materialName = 
                'mtBalaklava',

            targetMesh = nil,
            materialQueryRef = nil,

            parameters = 
                PARAMS_KS_PERPIXEL_MULTIMAP,

            values = {},

            inputBuffers = {},
            
            loaded = false,
            lastError = nil,

            visible = true,
        },

        {
            id = 'KN5GLSCOAT',

            meshName = 
                'GLASS_COAT_MRR',

            materialName = 
                'mtGLASS_COATING',

            targetMesh = nil,
            materialQueryRef = nil,

            parameters = 
                PARAMS_KS_PERPIXEL_MULTIMAP_EMISSIVE,

            values = {},

            inputBuffers = {},
            
            loaded = false,
            lastError = nil,

            visible = true,
        },
				

        {
            id = 'KN5GLSEXT',

            meshName = 
                'GLASS_EXT_MRR',

            materialName = 
                'mtGLASS_EXT',

            targetMesh = nil,
            materialQueryRef = nil,

            parameters = 
                PARAMS_KS_PERPIXEL_MULTIMAP_EMISSIVE,

            values = {},

            inputBuffers = {},
            
            loaded = false,
            lastError = nil,

            visible = true,
        },
				
				
        {
            id = 'KN5GLSINT',

            meshName = 
                'GLASS_INT_MRR',

            materialName = 
                'mtGLASS_INT',

            targetMesh = nil,
            materialQueryRef = nil,

            parameters = 
                PARAMS_KS_PERPIXEL_MULTIMAP_EMISSIVE,

            values = {},

            inputBuffers = {},
            
            loaded = false,
            lastError = nil,

            visible = true,
        },
				
				
        {
            id = 'KN5GLSFILM',

            meshName = 
                'GLASS_STICKER_MRR',

            materialName = 
                'mtGLASS_STICKER',

            targetMesh = nil,
            materialQueryRef = nil,

            parameters = 
                PARAMS_KS_PERPIXEL_MULTIMAP_EMISSIVE,

            values = {},

            inputBuffers = {},
            
            loaded = false,
            lastError = nil,

            visible = true,
        },
				
				
        {
            id = 'KN5CAM',

            meshName = 
                'CAM',

            materialName = 
                'mtBODY_CAM',

            targetMesh = nil,
            materialQueryRef = nil,

            parameters = 
                PARAMS_KS_PERPIXEL,

            values = {},

            inputBuffers = {},
            
            loaded = false,
            lastError = nil,

            visible = true,
        },

        {
            id = 'KN5CAMLENS',

            meshName = 
                'CAM_COVER',

            materialName = 
                'mtBODY_CAM_LENS',

            targetMesh = nil,
            materialQueryRef = nil,

            parameters = 
                PARAMS_KS_PERPIXEL_ALPHA,

            values = {},

            inputBuffers = {},
            
            loaded = false,
            lastError = nil,

            visible = true,
        },        
        {
            id = 'BODYCAMHOUSE',

            meshName = 
                'CAM_FABRIC',

            materialName = 
                'mtBODY_CAM_HOUSE',

            targetMesh = nil,
            materialQueryRef = nil,

            parameters = 
                PARAMS_KS_PERPIXEL_MULTIMAP,

            values = {},

            inputBuffers = {},
            
            loaded = false,
            lastError = nil,

            visible = true,
        },


        {
            id = 'KN5BANDUP',

            meshName = 
                'BAND_UPPER',

            materialName = 
                'mtBODY_SCREW_FRAME_BLACK_MIRROR',

            targetMesh = nil,
            materialQueryRef = nil,

            parameters = 
                PARAMS_KS_PERPIXEL_MULTIMAP,

            values = {},

            inputBuffers = {},
            
            loaded = false,
            lastError = nil,

            visible = true,
        },

        {
            id = 'KN5NECKRIM',

            meshName = 
                'BODY_NECK',

            materialName = 
                'mtBODY_SCREW_FRAME_BLACK_MIRROR',

            targetMesh = nil,
            materialQueryRef = nil,

            parameters = 
                PARAMS_KS_PERPIXEL_MULTIMAP,

            values = {},

            inputBuffers = {},
            
            loaded = false,
            lastError = nil,

            visible = true,
        },

        {
            id = 'KN5SCREWBLBD',

            meshName = 
                'SCREW_BLACK_BODY',

            materialName = 
                'mtBODY_SCREW_FRAME_BLACK_MIRROR',

            targetMesh = nil,
            materialQueryRef = nil,

            parameters = 
                PARAMS_KS_PERPIXEL_MULTIMAP,

            values = {},

            inputBuffers = {},
            
            loaded = false,
            lastError = nil,

            visible = true,
        },

        {
            id = 'KN5SCREWBL',

            meshName = 
                'SCREW_BLACK',

            materialName = 
                'mtBODY_SCREW_BLACK_MIRROR',

            targetMesh = nil,
            materialQueryRef = nil,

            parameters = 
                PARAMS_KS_PERPIXEL_MULTIMAP,

            values = {},

            inputBuffers = {},
            
            loaded = false,
            lastError = nil,

            visible = true,
        },

        {
            id = 'KN5SCREWBDNECK',

            meshName = 
                'SCREW_BACK_BODY',

            materialName = 
                'mtBODY_BRACKET_MIRROR',

            targetMesh = nil,
            materialQueryRef = nil,

            parameters = 
                PARAMS_KS_PERPIXEL_NM,

            values = {},

            inputBuffers = {},
            
            loaded = false,
            lastError = nil,

            visible = true,
        },

        {
            id = 'KN5SCREWMET',

            meshName = 
                'SCREW_METAL',

            materialName = 
                'mtBODY_SCREW_METAL_MIRROR',

            targetMesh = nil,
            materialQueryRef = nil,

            parameters = 
                PARAMS_KS_PERPIXEL_MULTIMAP,

            values = {},

            inputBuffers = {},
            
            loaded = false,
            lastError = nil,

            visible = true,
        },

        {
            id = 'KN5WINGTM',

            meshName = 
                'WING_TOPMOST',

            materialName = 
                'mtBODY_WING_MIRROR',

            targetMesh = nil,
            materialQueryRef = nil,

            parameters = 
                PARAMS_KS_PERPIXELNM_UV_MULT,

            values = {},

            inputBuffers = {},
            
            loaded = false,
            lastError = nil,

            visible = true,
        },

        {
            id = 'KN5WINGTS',

            meshName = 
                'WING_TOPSIDE',

            materialName = 
                'mtBODY_WING_MIRROR',

            targetMesh = nil,
            materialQueryRef = nil,

            parameters = 
                PARAMS_KS_PERPIXELNM_UV_MULT,

            values = {},

            inputBuffers = {},
            
            loaded = false,
            lastError = nil,

            visible = true,
        },

        {
            id = 'KN5WING4',

            meshName = 
                'WING_04',

            materialName = 
                'mtBODY_WING_MIRROR',

            targetMesh = nil,
            materialQueryRef = nil,

            parameters = 
                PARAMS_KS_PERPIXELNM_UV_MULT,

            values = {},

            inputBuffers = {},
            
            loaded = false,
            lastError = nil,

            visible = true,
        }
    }    


--------------------------------------------------------
-- Helper function: Clamp
--------------------------------------------------------

local function clampValue(value, minimum, maximum)  

    if value < minimum then
        return minimum
    end

    if value > maximum then 
        return maximum
    end

    return value
end

--------------------------------------------------------
-- Helper function: String to number safely 
--------------------------------------------------------
local function safe_tonumber(str, default)
    -- 1. Default value fallback (ensures we return a number even if 'default' isn't passed)
    local fallback = default or 0
    
    -- 2. Nil check
    if str == nil then 
        return fallback 
    end
    
    -- 3. Clean up the string (remove leading/trailing spaces if it's a string)
    if type(str) == "string" then
        str = str:match("^%s*(.-)%s*$")
    end
    
    -- 4. Attempt conversion
    local num = tonumber(str)
    
    -- 5. Return the successfully parsed number or the fallback
    return num or fallback
end

------------------------------------------------------------
-- Material Parameter Prototype: helpers
--
-- Read and Apply are kept strictly separate:
--   - loadMaterialParams() reads current values from the material
--     into extDirtValues (UI state). Only called on init / manual reload.
--   - applyMaterialParams() pushes edited UI state back onto the
--     material. Only called when the user presses "Refresh".
-- The per-frame UI code only ever touches extDirtValues, never the
-- material directly, so scrubbing a slider can never fight with a
-- material read happening on the same frame.
------------------------------------------------------------


--------------------------------------------------------
-- Default value per declared parameter type
--------------------------------------------------------

local function defaultMaterialValue(paramType)

    if paramType == 'float' then
        return 0.0

    elseif paramType == 'vec2' then
        return vec2(0, 0)

    elseif paramType == 'vec3' then
        return vec3(0, 0, 0)

    elseif paramType == 'bool' then
        return false
    end

    return 0.0
end


--------------------------------------------------------
-- Safely read one property off a SceneReference
--
-- NOTE: exact CSP getter name/behavior for reading back a live
-- material property value was not fully verifiable at the time of
-- writing (see chat notes). This is wrapped in pcall and falls back
-- to a type-appropriate default so the tool never hard-crashes the
-- script if the getter is missing/renamed on a given CSP build --
-- worth double-checking against your local CSP Lua docs.
--------------------------------------------------------

local function readMaterialProperty(meshRef, paramDef)

    if not meshRef then
        return defaultMaterialValue(paramDef.type), false
    end

    local ok, result = pcall(
        function()
            return meshRef:getMaterialPropertyValue(paramDef.name)
        end
    )

    if not ok or result == nil then
        return defaultMaterialValue(paramDef.type), false
    end

    return result, true
end


--------------------------------------------------------
-- Read all EXTDIRT_PARAMETERS from the material into
-- extDirtValues (UI state only, does not touch the material).
--------------------------------------------------------

local function loadMaterialParams(editor)

    editor.values = {}

    if not editor.targetMesh 
        or #editor.targetMesh == 0 then

        ac.warn(
            appNameDebug 
            .. ' MATERIAL: ' 
            .. editor.meshName
            .. ' mesh not available'
        )

        editor.loaded = false

        return false 
    end

    for _, paramDef in ipairs(editor.parameters) do

        local rawValue, readOk =
            readMaterialProperty(
                editor.targetMesh, 
                paramDef)

        local entry = {
            type = paramDef.type,
            readOk = readOk
        }

        if paramDef.type == 'float' then

            entry.value =
                tonumber(rawValue)
                or 0.0
            -- TRAIL_REVIEW3 section 128: H2 holds some native terms at 0 at runtime; read the authored value, so
            -- "Reload from material" + "Apply & save" never writes the runtime 0 into settings_mats.ini
            local optics = rainDynamicSceneCopyState.cachedOptics
            local authored = optics and optics.authoredValue
                and optics:authoredValue(editor.meshName, paramDef.name)
            if authored ~= nil then entry.value = authored end

        elseif paramDef.type == 'bool' then

            if type(rawValue) == 'boolean' then

                entry.value = rawValue

            elseif type(rawValue) == 'number' then

                entry.value = 
                    rawValue > 0.5

            else

                entry.value = false
            end

        elseif paramDef.type == 'vec2' then

            local okX, xValue = 
                pcall(function() 
                    return rawValue.x 
                end)

            local okY, yValue = 
                pcall(function() 
                    return rawValue.y                         
                end)

            if okX and okY 
                and xValue ~= nil 
                and yValue ~= nil then

                entry.value = vec2(xValue, yValue)

            else

                entry.value = vec2(0, 0)
            end

        elseif paramDef.type == 'vec3' then

            local okX, xValue = 
                pcall(function() 
                    return rawValue.x 
                end)

            local okY, yValue = 
                pcall(function() 
                    return rawValue.y                     
                end)
                
            local okZ, zValue = 
                pcall(function() 
                    return rawValue.z                        
                end)

            if okX and okY and okZ 
                and xValue ~= nil 
                and yValue ~= nil 
                and zValue ~= nil then

                entry.value = 
                    vec3(xValue, yValue, zValue)

            else

                entry.value = 
                    vec3(0, 0, 0)
            end
        end

        editor.values[paramDef.name] = entry

    end

    editor.loaded = true
    editor.lastError = nil

    ac.log(
        appNameDebug 
        .. ' MATERIAL: ' 
        .. editor.materialName 
        .. ' parameters loaded'
    )

    return true
end


--------------------------------------------------------
-- Push edited extDirtValues back onto the material.
-- Only called explicitly (Refresh button) -- never per-frame.
--------------------------------------------------------

local function applyMaterialParams(editor)

    if not editor.targetMesh
        or #editor.targetMesh == 0 then

        editor.lastError = 
             editor.meshName 
             .. ' mesh not available'

        return false
    end

    local allOk = true

    for _, paramDef in ipairs(editor.parameters) do

        local entry = 
            editor.values[paramDef.name]

        if entry then

            local sendValue = entry.value

            if paramDef.type == 'bool' then

                if cfg.RUNTIME.MATERIAL_BOOL_AS_NUMBER then
                    sendValue = entry.value and 1.0 or 0.0
                else
                    sendValue = entry.value and true or false
                end
            end

            local ok, err = pcall(
                function()
                    editor.targetMesh:setMaterialProperty(
                        paramDef.name,
                        sendValue
                    )
                end
            )

            if not ok then

                allOk = false

                editor.lastError = 
                    paramDef.name 
                    .. ': ' 
                    .. tostring(err)

                ac.warn(
                    appNameDebug .. ' MATERIAL: failed to set "' .. paramDef.name .. '" -> ' .. tostring(err)
                )
            end
        end
    end

    if allOk then

        editor.lastError = nil

        ac.log(
            appNameDebug 
            .. ' MATERIAL: ' 
            .. editor.materialName 
            .. ' parameters applied'
        )
    end

    return allOk
end

rainDynamicSceneCopyState.materialSettings = dofile(appFolder .. '/material_settings.lua')({
    path=appFolder .. '/settings_mats.ini', editors=MATERIAL_EDITORS, runtime=cfg.RUNTIME,
    read=loadMaterialParams, apply=applyMaterialParams,
    skipApply=function(e)   -- section 176: legacy KN5 values are not pushed onto an E-1 (CSP cloth) material
        local co = rainDynamicSceneCopyState.cachedOptics
        return co and co.legacyReplaced and co:legacyReplaced(e.meshName) ~= nil or false
    end,
    customItem=function(name)
        return rainDynamicSceneCopyState.visorLayerItemFor and rainDynamicSceneCopyState.visorLayerItemFor(name)
    end,
})

------------------------------------------------------------
-- Apply scale
------------------------------------------------------------

local function applyScale()

    if not scaleNode then
        return
    end


    if math.abs(
        activeScale - lastScale
    ) < 0.000001 then
        return
    end


    local transform =
        scaleNode:getTransformationRaw()


    if transform then

        transform:set(

            mat4x4.scaling(
                vec3.new(activeScale)
            )
        )
    end


    lastScale = activeScale
end


------------------------------------------------------------
-- Apply model axis correction
------------------------------------------------------------

local function applyAxisCorrection()

    ------------------------------------------------------------
    -- Pitch
    ------------------------------------------------------------

    if axisPitchNode
        and math.abs(
            activePitch - lastPitch
        ) >= 0.0001 then

        axisPitchNode:setRotation(

            vec3(1, 0, 0),

            math.rad(
                activePitch
            )
        )

        lastPitch =
            activePitch
    end


    ------------------------------------------------------------
    -- Yaw
    ------------------------------------------------------------

    if axisYawNode
        and math.abs(
            activeYaw - lastYaw
        ) >= 0.0001 then

        axisYawNode:setRotation(

            vec3(0, 1, 0),

            math.rad(
                activeYaw
            )
        )

        lastYaw=
            activeYaw
    end


    ------------------------------------------------------------
    -- Roll
    ------------------------------------------------------------

    if axisRollNode
        and math.abs(
            activeRoll - lastRoll
        ) >= 0.0001 then

        axisRollNode:setRotation(

            vec3(0, 0, 1),

            math.rad(
                activeRoll
            )
        )

        lastRoll=
            activeRoll
    end
end


-- Section 261: per-profile FOV from the NeckFX cockpit camera. The cockpit-camera API cannot set the FOV, so the
-- script publishes its active profile + FOV (ac.connect) and this app overrides the engine's first-person FOV
-- (ac.setFirstPersonCameraFOV, one global vertical angle, cfg/camera_onboard.ini) while the cockpit camera runs that
-- profile. The engine's own value is captured first and kept in ac.storage, so it comes back on leaving the cockpit,
-- on profile FOV 0, on app unload -- and on the next start if the game closed mid-override (in case the engine saved it).
rainDynamicSceneCopyState.fovOverride = {
    link = nil, store = nil, lastBeat = -1, beatTime = -1, status = 'profile FOV: off (cockpit script not seen)' }
rainDynamicSceneCopyState.fovOverrideRestore = function(why)
    local f = rainDynamicSceneCopyState.fovOverride
    local orig = f.store and f.store.fovOrig or 0
    if orig > 0 then
        pcall(ac.setFirstPersonCameraFOV, orig)
        f.store.fovOrig = 0
        f.status = string.format('profile FOV: engine FOV %.1f deg restored (%s)', orig, why or 'off')
    end
    f.applied = nil
end
rainDynamicSceneCopyState.fovOverrideUpdate = function()
    local f = rainDynamicSceneCopyState.fovOverride
    if not f.store then
        f.store = ac.storage({ fovOrig = 0 }, 'fovov_')
        f.link = ac.connect({   -- same layout as the cockpit script (section 262 added the camera pose)
            ac.StructItem.key('RealVisorCockpitLink_v2'),
            rvFovProfile = ac.StructItem.int32(),
            rvFovDeg = ac.StructItem.float(),
            rvFovBeat = ac.StructItem.int32(),
            rvCamValid = ac.StructItem.int32(),
            rvCamPos = ac.StructItem.vec3(),
            rvCamLook = ac.StructItem.vec3(),
            rvCamUp = ac.StructItem.vec3(),
        }, false, ac.SharedNamespace.Shared)
    end
    local sim = ac.getSim()
    local now = os.clock()
    local l = f.link
    if f.lastBeat == -1 then f.lastBeat = l.rvFovBeat   -- first look: a baseline only (an idle link reads 0)
    elseif l.rvFovBeat ~= f.lastBeat then f.lastBeat, f.beatTime = l.rvFovBeat, now end
    local alive = f.beatTime >= 0 and now - f.beatTime < 0.5
    f.alive = alive   -- 262a: the camera pose is read from the link only when Capture is pressed
    local cockpit = sim and tonumber(sim.cameraMode) == 0 and not sim.isVRConnected
    local want = l.rvFovDeg or 0
    if not (alive and cockpit and want >= 1) then
        if f.store.fovOrig > 0 then
            rainDynamicSceneCopyState.fovOverrideRestore(not alive and 'cockpit script not running'
                or not cockpit and 'not the cockpit camera' or 'profile FOV is 0')
        elseif not alive then f.status = 'profile FOV: off (cockpit script not running)'
        elseif not cockpit then f.status = 'profile FOV: off (not the cockpit camera)'
        else f.status = string.format('profile FOV: profile %d uses the game FOV (%.1f deg)', l.rvFovProfile,
            sim.firstPersonCameraFOV or 0) end
        return
    end
    want = math.min(math.max(want, 5), 150)
    local cur = sim.firstPersonCameraFOV or 0
    if f.store.fovOrig <= 0 then f.store.fovOrig = cur end   -- the engine's own value, captured once
    if math.abs(cur - want) > 0.01 then pcall(ac.setFirstPersonCameraFOV, want) end
    f.applied = want
    f.status = string.format('profile FOV: profile %d -> %.1f deg (engine FOV %.1f deg comes back on leaving)',
        l.rvFovProfile, want, f.store.fovOrig)
end
ac.onRelease(function() rainDynamicSceneCopyState.fovOverrideRestore('app closed') end)

-- Section 262: neck-anchored visor -> camera-anchored visor. In neck mode the visor root is the neck bone x the neck
-- offset / rotation (camNeckPose) x the profile's offset node and pitch / yaw / roll nodes; in camera mode it is the
-- camera x the profile's nodes. With the camera pose in the bone frame C (published by the NeckFX head rig), the profile
-- that puts the visor in the same place on the camera is C^-1 x N x P. Frames are {p, s, u, l} (origin + unit axes as
-- columns, parent coordinates). Node rotations follow the right-hand rule (setRotation == Rodrigues), side = up x look.
rainDynamicSceneCopyState.v2c = {}
rainDynamicSceneCopyState.v2cRot = function(v, axis, deg)
    local a = math.rad(deg or 0)
    if a == 0 then return v:clone() end
    local c, si = math.cos(a), math.sin(a)
    return v * c + axis:clone():cross(v) * si + axis * (axis:dot(v) * (1 - c))
end
rainDynamicSceneCopyState.v2cFrame = function(p, l, u)   -- origin + look / up -> orthonormal frame
    l = l:clone():normalize()
    u = (u - l * u:dot(l)):normalize()
    return { p = p:clone(), s = u:clone():cross(l):normalize(), u = u, l = l }
end
rainDynamicSceneCopyState.v2cMul = function(A, B)   -- B given in A's local coordinates -> A's parent coordinates
    local function vec(v) return A.s * v.x + A.u * v.y + A.l * v.z end
    return { p = A.p + vec(B.p), s = vec(B.s), u = vec(B.u), l = vec(B.l) }
end
rainDynamicSceneCopyState.v2cLocal = function(A, B)   -- B given in A's parent coordinates -> A's local coordinates
    local function vec(v) return vec3(v:dot(A.s), v:dot(A.u), v:dot(A.l)) end
    return { p = vec(B.p - A.p), s = vec(B.s), u = vec(B.u), l = vec(B.l) }
end
rainDynamicSceneCopyState.v2cProfileFrame = function(p)   -- offset node, then pitch (x) / yaw (y) / roll (z) nodes
    local st = rainDynamicSceneCopyState
    local X, Y, Z = vec3(1, 0, 0), vec3(0, 1, 0), vec3(0, 0, 1)
    local function R(v) return st.v2cRot(st.v2cRot(st.v2cRot(v, Z, p.ROLL), Y, p.YAW), X, p.PITCH) end
    return { p = vec3(p.OFFSET_X or 0, p.OFFSET_Y or 0, p.OFFSET_Z or 0), s = R(X), u = R(Y), l = R(Z) }
end
-- 262a: the result is no longer written over the profile. The profile keeps the neck-anchored transform; per profile
-- the captured camera pose (bone frame) and an on switch are stored, and while the switch is on AND the visor is on
-- the camera anchor, applyActiveProfileToRuntime() swaps the runtime offset / pitch / yaw / roll for C^-1 x N x P.
-- Event driven: it runs only when the profile is applied (profile switch, a Transform value change, anchor change,
-- capture, a neck slider change) -- nothing per frame.
rainDynamicSceneCopyState.v2cStore = (function()
    local def = {}
    for i = 1, 3 do
        def['on_' .. i], def['ok_' .. i] = 0, 0
        for _, k in ipairs({ 'px', 'py', 'pz', 'lx', 'ly', 'lz', 'ux', 'uy', 'uz' }) do def[k .. '_' .. i] = 0 end
    end
    return ac.storage(def, 'v2c_')
end)()
rainDynamicSceneCopyState.v2cCapture = function()   -- the head-rig camera pose -> the active profile's slot
    local st = rainDynamicSceneCopyState
    local f, r, d, i = st.fovOverride, st.v2c, st.v2cStore, activeProfile
    local l = f.link
    if not (l and f.alive and l.rvCamValid == 1) then
        r.err = 'no head-rig camera pose: open the cockpit camera with NeckFX HEADRIG on'; return false
    end
    local P, L, U = l.rvCamPos, l.rvCamLook, l.rvCamUp
    d['px_' .. i], d['py_' .. i], d['pz_' .. i] = P.x, P.y, P.z
    d['lx_' .. i], d['ly_' .. i], d['lz_' .. i] = L.x, L.y, L.z
    d['ux_' .. i], d['uy_' .. i], d['uz_' .. i] = U.x, U.y, U.z
    d['ok_' .. i] = 1
    r.err = nil
    return true
end
-- p = the profile (neck-anchored values). Returns the camera-anchored values, or nil (switch off, nothing captured).
rainDynamicSceneCopyState.v2cOverride = function(p)
    local st = rainDynamicSceneCopyState
    local d, i, r = st.v2cStore, activeProfile, st.v2c
    r.out = nil
    if d['ok_' .. i] ~= 1 then return nil end
    local np, nf, nu = st.camNeckPose()
    local N = st.v2cFrame(np, nf, nu)
    local C = st.v2cFrame(vec3(d['px_' .. i], d['py_' .. i], d['pz_' .. i]),
        vec3(d['lx_' .. i], d['ly_' .. i], d['lz_' .. i]), vec3(d['ux_' .. i], d['uy_' .. i], d['uz_' .. i]))
    local O = st.v2cLocal(C, st.v2cMul(N, st.v2cProfileFrame(p)))
    -- O's rotation = Rx(pitch) Ry(yaw) Rz(roll); columns s, u, l
    r.out = { OFFSET_X = O.p.x, OFFSET_Y = O.p.y, OFFSET_Z = O.p.z,
        PITCH = math.deg(math.atan2(-O.l.y, O.l.z)), YAW = math.deg(math.asin(math.max(-1, math.min(1, O.l.x)))),
        ROLL = math.deg(math.atan2(-O.u.x, O.s.x)) }
    r.cam = string.format('camera in the neck frame: (%.4f, %.4f, %.4f) m', C.p.x, C.p.y, C.p.z)
    return r.out
end
-- called at the end of applyActiveProfileToRuntime(): overrides the runtime values only, the profile is untouched
rainDynamicSceneCopyState.v2cInject = function(p)
    local st = rainDynamicSceneCopyState
    local d, i = st.v2cStore, activeProfile
    st.v2c.active = false
    if d['on_' .. i] ~= 1 then st.v2c.out = nil; return end
    local o = st.v2cOverride(p)
    if not o or st.camAnchorNeck then return end   -- neck anchor: the original values are already the right ones
    activeOffset:set(o.OFFSET_X, o.OFFSET_Y, o.OFFSET_Z)
    activePitch, activeYaw, activeRoll = o.PITCH, o.YAW, o.ROLL
    st.v2c.active = true
end

-- Section 260: driver head hide without touching the skeleton's pose.
-- The former hide wrote mat4x4.scaling(1e-5) over DRIVER:RIG_Head's LOCAL matrix every frame, and "show" wrote the
-- identity: the head joint's own offset / rotation from the neck was replaced (Head sat on the Nek origin even when
-- shown, which is why the 257 recordings read Head == Nek), the engine's head animation was overwritten, and it ran on
-- every driver in the scene (no car filter). Now, for the focused car only:
--   1. mesh mode (preferred): the driver's head / helmet meshes are hidden with setVisible -- no transform is changed;
--   2. bone fallback (no matching mesh, e.g. one skinned body mesh): RIG_Head's axes are scaled in place (position and
--      rotation kept, taken fresh from the engine each frame), and the exact original matrix is put back on show.
-- (no new chunk locals: the main chunk is at Lua's 200-local limit)
rainDynamicSceneCopyState.helmetHide = { names = {}, orig = {},
    match = { 'HELMET', 'HEAD', 'VISOR', 'FACE', 'BALACLAVA', 'BALAKLAVA' } }
rainDynamicSceneCopyState.helmetHideRestore = function()
    local h = rainDynamicSceneCopyState.helmetHide
    if h.meshHidden and h.meshes then pcall(function() h.meshes:setVisible(true) end) end
    h.meshHidden = false
    if h.bones then
        for i = 1, #h.bones do
            local t = h.bones:at(i):getTransformationRaw()
            -- only undo our own write (axes ~0); an engine-written pose is left alone
            if t and h.orig[i] and t.side:length() < 0.01 then t:set(h.orig[i]) end
        end
    end
    h.orig = {}
    h.boneHidden = false
    rainDynamicSceneCopyState.helmetShrinkRestore()
end
-- 268r: put the shrunk RIG_Head child nodes (helmet, face) back to their own transforms, shadows back on
rainDynamicSceneCopyState.helmetShrinkRestore = function()
    local h = rainDynamicSceneCopyState.helmetHide
    if h.shrunk and h.shrinkNodes then
        for i = 1, #h.shrinkNodes do
            local t = h.shrinkNodes:at(i):getTransformationRaw()
            if t and h.shrinkOrig and h.shrinkOrig[i] then t:set(h.shrinkOrig[i]) end
        end
        if h.meshes and h.shrinkShadowsOff then pcall(function() h.meshes:setShadows(true) end) end
    end
    h.shrinkOrig, h.shrunk, h.shrinkShadowsOff = {}, false, nil
end
rainDynamicSceneCopyState.helmetHideRefs = function()
    local h = rainDynamicSceneCopyState.helmetHide
    local sim = ac.getSim()
    local idx = sim and sim.focusedCar or 0
    if h.car == idx and h.ready then return true end
    if h.car == idx and os.clock() < (h.retry or 0) then return false end
    rainDynamicSceneCopyState.helmetHideRestore()
    h.car, h.retry, h.ready, h.meshes, h.bones, h.names = idx, os.clock() + 2, false, nil, nil, {}
    local ok, err = pcall(function()
        local root = ac.findNodes('carRoot:' .. idx)
        -- the visor's own meshes can hang under this car (neck anchor): never hide those
        local own = {}
        if visor then
            local vm = visor:findMeshes('*')
            for i = 1, #vm do own[vm:name(i)] = true end
        end
        -- 260a: mesh names carry no DRIVER: prefix (only the nodes do). Scope = the driver model's top node, found by
        -- walking up from RIG_Nek while the parent is still a DRIVER: node (car meshes like HEADLIGHT stay out).
        local top = root:findNodes('DRIVER:RIG_Nek')
        top = top and #top > 0 and top:at(1) or nil
        for _ = 1, 30 do
            local par = top and top:getParent()
            if not par or #par == 0 or ((par:name() or ''):upper():sub(1, 7) ~= 'DRIVER:') then break end
            top = par
        end
        local fbx = top and top:getParent()
        if fbx and #fbx > 0 and (fbx:name() or ''):upper():sub(1, 4) == 'FBX:' then top = fbx end   -- driver KN5 root
        h.top = top and top:name() or '?'
        -- 260c: a driver model is skinned, and findMeshes() does NOT return skinned meshes (findSkinnedMeshes does):
        -- the 260a search came back empty for that reason, so both kinds are searched now
        h.all = {}
        h.nStatic, h.nSkinned = 0, 0
        local list = ac.emptySceneReference()
        for kind = 1, 2 do
            local all = top and (kind == 1 and top:findSkinnedMeshes('*') or top:findMeshes('*')) or ac.emptySceneReference()
            if kind == 1 then h.nSkinned = #all else h.nStatic = #all end
            for i = 1, #all do
                local name = all:name(i) or ''
                if not own[name] then
                    if #h.all < 40 then h.all[#h.all + 1] = (kind == 1 and '[skin] ' or '') .. name end
                    local up = name:upper()
                    for _, k in ipairs(h.match) do
                        if up:find(k, 1, true) then list:append(all:at(i)); h.names[#h.names + 1] = name; break end
                    end
                end
            end
        end
        local bones = root:findNodes('DRIVER:RIG_Head')
        h.bones = bones and #bones > 0 and bones or nil
        h.nBones = h.bones and #h.bones or 0
        -- 268p: walk the RIG_Head subtree first (children of children, class per entry); meshes found there are the
        -- head's own (helmet parts parented to the bone) and come before the name search. Skinned meshes are not
        -- children of a bone (they only reference it), so a skinned head still needs the name search.
        h.subtree, h.nHeadMeshes = {}, 0
        local headList = ac.emptySceneReference()
        -- 268r/268u: first-level child nodes of RIG_Head that hold head meshes (DRIVER:HELMET, DRIVER:GEO_Driver_FACE)
        -- are the shrink targets; taken from this walk (268r searched them again with findMeshes and found none)
        local sl = ac.emptySceneReference()
        h.shrinkNames = {}
        local function walk(ref, depth)   -- returns the number of head meshes below ref
            if depth > 8 or #h.subtree >= 60 then return 0 end
            local ch = ref:getChildren()
            local total = 0
            for ci = 1, #ch do
                local nm, cl = ch:name(ci) or '?', ch:class(ci)
                local kind = cl == ac.ObjectClass.Mesh and 'mesh' or cl == ac.ObjectClass.SkinnedMesh and 'skin' or 'node'
                h.subtree[#h.subtree + 1] = string.rep('>', depth) .. nm .. ' [' .. kind .. (own[nm] and ', visor' or '') .. ']'
                if kind ~= 'node' then
                    if not own[nm] then headList:append(ch:at(ci)); h.nHeadMeshes = h.nHeadMeshes + 1; total = total + 1 end
                else
                    local n = walk(ch:at(ci), depth + 1)
                    if depth == 1 and n > 0 then sl:append(ch:at(ci)); h.shrinkNames[#h.shrinkNames + 1] = nm end
                    total = total + n
                end
            end
            return total
        end
        if h.bones then walk(h.bones:at(1), 1) end
        h.shrinkNodes = #sl > 0 and sl or nil
        h.shrinkOrig = {}
        if #headList > 0 then
            h.meshSource = 'RIG_Head subtree'
            h.names = {}
            for i = 1, #headList do h.names[#h.names + 1] = headList:name(i) or '?' end
            h.meshes = headList
        else
            h.meshSource = #list > 0 and 'name match' or 'none'
            h.meshes = #list > 0 and list or nil
        end
        h.ready = h.meshes ~= nil or h.bones ~= nil
    end)
    if not ok then h.status = 'driver head hide: search failed: ' .. tostring(err)
    elseif not h.ready then h.status = 'driver head hide: no RIG_Head bone and no head mesh under ' .. tostring(h.top) end
    return h.ready
end
local function updateHelmetVisibility()
    local p = getActiveProfile()
    local h = rainDynamicSceneCopyState.helmetHide
    local want = p.HIDE_DRIVER_HELMET == 1
    if not want then
        if h.meshHidden or h.boneHidden or h.shrunk then rainDynamicSceneCopyState.helmetHideRestore() end
        h.status = 'driver head shown'
        return
    end
    if not rainDynamicSceneCopyState.helmetHideRefs() then return end
    -- 272: the SCALE method only, in every view (cockpit and outside). The 268m bone scale (RIG_Head x1e-5) stretched the
    -- skinned neck to a world point, and switching the meshes off (setVisible) dropped CSP's helmet rain draw; both were
    -- fallbacks when no shrink node was found and are gone. A head left over from them is put back here.
    -- 268r: the RIG_Head child nodes holding the head meshes (helmet, face) are shrunk (RAIN_VISOR_HEAD_SHRINK, 268w: x0.40;
    -- CSP stops drawing it below ~0.38) at the head pivot, inside our helmet: still drawn with a sound transform, so CSP's
    -- helmet rain params stay in b5 (0.73 m, live flow); the bone is untouched (no stretched neck); shadows off.
    if h.meshHidden and h.meshes then pcall(function() h.meshes:setVisible(true) end); h.meshHidden = false end
    if h.boneHidden then
        for i = 1, #(h.bones or {}) do
            local t = h.bones:at(i):getTransformationRaw()
            if t and h.orig[i] and t.side:length() < 0.01 then t:set(h.orig[i]) end
        end
        h.orig, h.boneHidden = {}, false
    end
    if not h.shrinkNodes then
        if h.shrunk then rainDynamicSceneCopyState.helmetShrinkRestore() end
        h.status = 'driver head NOT hidden: no RIG_Head child node holds a head mesh (scale method only, section 272; '
            .. 'head meshes from: ' .. tostring(h.meshSource or '-') .. ')'
        return
    end
    local f = math.max(cfg.RUNTIME.RAIN_VISOR_HEAD_SHRINK or 0.40, 0.001)
    for i = 1, #h.shrinkNodes do
        local t = h.shrinkNodes:at(i):getTransformationRaw()
        if t then
            if not h.shrinkOrig[i] then h.shrinkOrig[i] = t:clone() end
            local o = h.shrinkOrig[i]
            local m = o:clone()
            m.side:set(o.side * f); m.up:set(o.up * f); m.look:set(o.look * f)
            t:set(m)
        end
    end
    if h.meshes and not h.shrinkShadowsOff then
        pcall(function() h.meshes:setShadows(false) end)
        h.shrinkShadowsOff = true
    end
    h.shrunk = true
    h.status = string.format('driver head hidden by shrinking %d RIG_Head child node(s) x%.3f: %s (scale method, sections 268r / 272)',
        #h.shrinkNodes, f, table.concat(h.shrinkNames or {}, ', '))
end

------------------------------------------------------------
-- Find Driver Head
--
-- Observation only.
-- This does NOT modify the driver head or camera.
------------------------------------------------------------

local function findDriverHeadAndNeck()

    local foundNek = 
        ac.findNodes('DRIVER:RIG_Nek')


    if not foundNek
        or #foundNek == 0 then

        driverNeck = nil

        if not nekFoundLogged then

            ac.warn(
                appNameDebug
                .. ' NEK: DRIVER:RIG_Nek not found'
            )

            nekFoundLogged = true
        end

        return false
    end


    --------------------------------------------------------
    -- Try to find the physical driver head node
    --------------------------------------------------------
    
    local foundHead =
        ac.findNodes('DRIVER:RIG_Head')


    if not foundHead
        or #foundHead == 0 then

        driverHeads = nil

        if not headFoundLogged then

            ac.warn(
                appNameDebug
                .. ' HEAD: DRIVER:RIG_Head not found'
            )

            headFoundLogged = true
        end

        return false
    end

    
    --------------------------------------------------------
    -- Keep the reference
    --------------------------------------------------------

    driverNecks = foundNek
    driverHeads = foundHead


    if not headFoundLogged 
        and not nekFoundLogged then

        ac.log(
            appNameDebug
            .. ' HEAD: DRIVER:RIG_Head found'
            .. ' | count='
            .. tostring(#foundHead)
        )

        headFoundLogged = true


        for neckIndex, node in ipairs(driverNecks) do
            realCamDebugStates[neckIndex] = createRealCamDebugState()
                        

            if neckIndex == 1 then
                
                driverNeck = node

            end


            --------------------------------------------------------
            -- Debug Nek Hierarchy
            --------------------------------------------------------


            ac.log(
                appNameDebug
                .. ' NECK[' .. neckIndex .. '] Hierarchy:'
            )

            
            for depth = 1, 10 do

                ----------------------------------------------------
                -- SceneReference can be empty even when it is not nil
                ----------------------------------------------------

                if node == nil or #node == 0 then
                    ac.log(
                        appNameDebug
                        .. ' NECK[' .. neckIndex .. '] '
                        .. 'Hierarchy end at depth='
                        .. tostring(depth)
                    )

                    break
                end


                ----------------------------------------------------
                -- Node name
                ----------------------------------------------------

                local strTab =
                    string.rep('  ', depth - 1)

                ac.log(
                    appNameDebug
                    .. strTab
                    .. '└── '
                    .. '[' .. node:name() .. ']'
                )


                ----------------------------------------------------
                -- Move to parent
                ----------------------------------------------------

                node = node:getParent()
                
            end

        end
        

        -- show/hide models when loaded (one time load)

        updateHelmetVisibility()

    end

    return true
end


------------------------------------------------------------
-- Observe Driver Head (actually it Observes Neck instead)
--
-- Observation only.
-- No camera modification.
------------------------------------------------------------

local function observeDriverHead(dt)

    if not cfg.RUNTIME.DEBUG_HEAD then
        return
    end


    --------------------------------------------------------
    -- Find neck if needed
    --------------------------------------------------------

    if not driverNeck
        or #driverNeck == 0 
        or not driverHeads
        or #driverHeads == 0 then

        if not findDriverHeadAndNeck() then
            return 
        end
    end


    for _, node in ipairs(driverHeads) do 

        -- node:setVisible(not cfg.RUNTIME.HIDE_DRIVER_HELMET)


    end


    for i, selectNeck in ipairs(driverNecks) do
        

        --------------------------------------------------------
        -- Read transform components
        --------------------------------------------------------

        local position =
            selectNeck:getPosition()

        local look =
            selectNeck:getLook()

        local up =
            selectNeck:getUp()


        if position
            and look
            and up then


            --------------------------------------------------------
            -- First frame
            --------------------------------------------------------

            if realCamDebugStates[i].referencePosition == nil then

                realCamDebugStates[i].referencePosition =
                    vec3(
                        position.x,
                        position.y,
                        position.z
                    )

                realCamDebugStates[i].previousPosition =
                    vec3(
                        position.x,
                        position.y,
                        position.z
                    )

                realCamDebugStates[i].headReferenceLook =
                    vec3(
                        look.x,
                        look.y,
                        look.z
                    )

                realCamDebugStates[i].previousLook =
                    vec3(
                        look.x,
                        look.y,
                        look.z
                    )

                realCamDebugStates[i].headReferenceUp =
                    vec3(
                        up.x,
                        up.y,
                        up.z
                    )

                realCamDebugStates[i].previousUp =
                    vec3(
                        up.x,
                        up.y,
                        up.z
                    )

                ac.log(
                    appNameDebug
                    .. ' HEAD[' .. i .. ']: reference captured'
                )

            else


                --------------------------------------------------------
                -- Reference delta
                --------------------------------------------------------

                local deltaPosition =
                    position - realCamDebugStates[i].referencePosition

                local deltaLook =
                    look - realCamDebugStates[i].headReferenceLook

                local deltaUp =
                    up - realCamDebugStates[i].headReferenceUp


                --------------------------------------------------------
                -- Frame delta
                --------------------------------------------------------

                local frameDeltaPosition =
                    position - realCamDebugStates[i].previousPosition

                local frameDeltaLook =
                    look - realCamDebugStates[i].previousLook

                local frameDeltaUp =
                    up - realCamDebugStates[i].previousUp


                --------------------------------------------------------
                -- Save current state
                --------------------------------------------------------

                realCamDebugStates[i].previousPosition:set(position)
                realCamDebugStates[i].previousLook:set(look)
                realCamDebugStates[i].previousUp:set(up)


                --------------------------------------------------------
                -- Debug Logger by Timer
                --------------------------------------------------------

                realCamDebugStates[i].debugTimer =
                    realCamDebugStates[i].debugTimer + (dt or 0)

                if realCamDebugStates[i].debugTimer <= cfg.RUNTIME.DEBUG_TIMER then
    
                    --------------------------------------------------------
                    -- LOG: Position
                    --------------------------------------------------------
    
                    ac.log(
                        appNameDebug
                        .. ' HEAD[' .. i .. '] POS '
                        .. 'P('
                        .. string.format('%.4f', position.x)
                        .. ', '
                        .. string.format('%.4f', position.y)
                        .. ', '
                        .. string.format('%.4f', position.z)
                        .. ')'
                        .. ' REFΔ('
                        .. string.format('%.4f', deltaPosition.x)
                        .. ', '
                        .. string.format('%.4f', deltaPosition.y)
                        .. ', '
                        .. string.format('%.4f', deltaPosition.z)
                        .. ')'
                        .. ' FRAMEΔ('
                        .. string.format('%.5f', frameDeltaPosition.x)
                        .. ', '
                        .. string.format('%.5f', frameDeltaPosition.y)
                        .. ', '
                        .. string.format('%.5f', frameDeltaPosition.z)
                        .. ')'
                    )
    
    
                    --------------------------------------------------------
                    -- LOG: Look
                    --------------------------------------------------------
    
                    ac.log(
                        appNameDebug
                        .. ' HEAD[' .. i .. '] LOOK '
                        .. 'L('
                        .. string.format('%.4f', look.x)
                        .. ', '
                        .. string.format('%.4f', look.y)
                        .. ', '
                        .. string.format('%.4f', look.z)
                        .. ')'
                        .. ' Δ('
                        .. string.format('%.5f', deltaLook.x)
                        .. ', '
                        .. string.format('%.5f', deltaLook.y)
                        .. ', '
                        .. string.format('%.5f', deltaLook.z)
                        .. ')'
                    )
    
    
                    --------------------------------------------------------
                    -- LOG: Up
                    --------------------------------------------------------
    
                    ac.log(
                        appNameDebug
                        .. ' HEAD[' .. i .. '] UP '
                        .. 'U('
                        .. string.format('%.4f', up.x)
                        .. ', '
                        .. string.format('%.4f', up.y)
                        .. ', '
                        .. string.format('%.4f', up.z)
                        .. ')'
                        .. ' Δ('
                        .. string.format('%.5f', deltaUp.x)
                        .. ', '
                        .. string.format('%.5f', deltaUp.y)
                        .. ', '
                        .. string.format('%.5f', deltaUp.z)
                        .. ')'
                    )


                else

                    realCamDebugStates[i].debugTimer = 0

                end
            end
        end
    end
end

rainDynamicSceneCopyState.surface = dofile(appFolder..'/rainfx2/surface.lua')(appFolder,cfg.RUNTIME)   -- LEGACY-3

-- SDK render.measure records CPU AND GPU in Render Stats; submission clocks
-- alone cannot identify an expensive GPU pass. Diagnostic overhead is opt-in.
rainDynamicSceneCopyState.measure = function(key,fn,...)
    local t0=RV_PROF and RV_PROF.on and os.preciseClock()   -- PERF-13: CPU split into the RainFX tab profile table
    local a,b,c
    if cfg.RUNTIME.RAIN_PERFORMANCE_PROFILING and render.measure then
        render.measure('RealVisor/'..key,function(...) a,b,c=fn(...) end,...)
    else
        a,b,c=fn(...)
    end
    if t0 then RV_PROF.add('RV '..key..' (CPU)',(os.preciseClock()-t0)*1000) end
    return a,b,c
end

-- Smear mask trigger (docs/RAINFX_SMEAR_MASK.md §v3): rain x relative
-- airspeed, facing term from the camera look vs incoming air; smoothed and
-- advanced once per frame. Also resolves the mask texture once.
-- UI tooltips (hover) for the trail-flow / smear section.
rainDynamicSceneCopyState.uiHelp = {
    RAIN_VISOR_MOTION_TEST_CLEAR = 'Calls clearMotion() on the visor node chain every frame (stored previous transform = current).',
    RAIN_VISOR_MOTION_TEST_LATE = 'Re-applies the camera-locked transform in the render callback, after the camera scripts. Tests a one-frame lag.',
}

rainDynamicSceneCopyState.appFolder = appFolder
-- Visor layer V1 (docs/RAINFX_VISOR_LAYER.md).
rainDynamicSceneCopyState.visorLayer = { hidden = false }
rainDynamicSceneCopyState.e1SurfaceTest = {attempts = 0}
rainDynamicSceneCopyState.e1SurfaceTarget = function()
    local index = math.min(2, math.max(0, math.floor(cfg.RUNTIME.RAIN_VISOR_LAYER_E1_TEST_MESH + 0.5)))
    return ({'GLASS_COAT_FX', 'GLASS_INT_FX', 'GLASS_EXT_FX'})[index + 1], index
end
rainDynamicSceneCopyState.e1SurfaceDraw = function(phase)
    local r = cfg.RUNTIME
    if not r.RAIN_VISOR_LAYER_E1_SURFACE_TEST then return end
    local stage = math.min(2, math.max(0, math.floor(r.RAIN_VISOR_LAYER_E1_TEST_STAGE + 0.5)))
    if (stage == 0 and phase ~= 'slot') or (stage ~= 0 and phase ~= 'final') then return end
    local test = rainDynamicSceneCopyState.e1SurfaceTest
    if r.RAIN_VISOR_LAYER == false then
        test.status = 'Blocked: visor layer is off'
        return
    end
    local name, index = rainDynamicSceneCopyState.e1SurfaceTarget()
    local editor = rainDynamicSceneCopyState.visorLayerEditor(name)
    if not editor or not editor.targetMesh or #editor.targetMesh == 0 then
        test.status = 'Blocked: target mesh missing: ' .. name
        return
    end
    if editor.visible == false then
        test.status = 'Blocked: target Visible is off: ' .. name
        return
    end
    test.params = test.params or {
        transform = 'original', async = true, values = {},
        -- Inline and independent of the common shader loader and all textures.
        shader = [[float4 main(PS_IN pin) {
            float a = saturate(gE1TestAlpha);
            return float4(gE1TestColor * a, a);
        }]],
    }
    local p = test.params
    p.mesh = editor.targetMesh
    p.values.gE1TestAlpha = r.RAIN_VISOR_LAYER_E1_TEST_ALPHA
    p.values.gE1TestColor = index == 0 and rgb(0, 1, 0)
        or index == 1 and rgb(0, 1, 1) or rgb(1, 0, 1)
    render.setBlendMode(render.BlendMode.BlendPremultiplied)
    render.setCullMode(render.CullMode.None)
    render.setDepthMode(stage == 2 and render.DepthMode.Off or render.DepthMode.ReadOnly)
    test.attempts = test.attempts + 1
    test.frame=ac.getSim().frame
    test.lastDrawTime = os.clock()
    local ok, result = pcall(function()
        editor.targetMesh:setVisible(true, false)
        return render.mesh(p)
    end)
    local hidden, hideErr = pcall(function() editor.targetMesh:setVisible(false, false) end)
    local vd = rainDynamicSceneCopyState.visorDefocus   -- section 179: drawn after the V-D background
    if vd then vd.afterBg = (vd.afterBg or 0) + 1 end
    -- Restore the surrounding glass-pass state even if the draw fails.
    render.setBlendMode(render.BlendMode.BlendPremultiplied)
    render.setCullMode(render.CullMode.None)
    render.setDepthMode(render.DepthMode.ReadOnly)
    test.status = not ok and ('Draw error: ' .. tostring(result))
        or not hidden and ('Hide error: ' .. tostring(hideErr))
        or ('Draw API result: ' .. tostring(result) .. ' (visual confirmation required)')
    if ok and result~=false and hidden then test.viewKey=rainDynamicSceneCopyState.renderViewKey() end
end
rainDynamicSceneCopyState.e1SurfaceUI = function()
    local r = cfg.RUNTIME
    local test = rainDynamicSceneCopyState.e1SurfaceTest
    ui.text('E1 stage 1: custom surface visibility')
    if ui.checkbox('E1 surface output test', r.RAIN_VISOR_LAYER_E1_SURFACE_TEST) then
        r.RAIN_VISOR_LAYER_E1_SURFACE_TEST = not r.RAIN_VISOR_LAYER_E1_SURFACE_TEST
        rainDynamicSceneCopyState.e1SurfaceTest = {attempts = 0}
        test = rainDynamicSceneCopyState.e1SurfaceTest
    end
    for _, setting in ipairs({
        {'E1 target: 0 coating / 1 INT / 2 EXT', 'RAIN_VISOR_LAYER_E1_TEST_MESH', 0, 2, '%.0f'},
        {'E1 placement: 0 slot / 1 final / 2 final, depth off', 'RAIN_VISOR_LAYER_E1_TEST_STAGE', 0, 2, '%.0f'},
        {'E1 surface test opacity', 'RAIN_VISOR_LAYER_E1_TEST_ALPHA', 0.05, 1.0, '%.2f'},
    }) do
        local value, changed = ui.slider(setting[1], r[setting[2]], setting[3], setting[4], setting[5])
        if changed then
            r[setting[2]] = setting[4] == 2 and math.floor(value + 0.5) or value
            test.attempts, test.status, test.lastDrawTime = 0, nil, nil
        end
    end
    local name = rainDynamicSceneCopyState.e1SurfaceTarget()
    ui.text('Target: ' .. name)
    ui.text('Draw attempts: ' .. tostring(test.attempts))
    if r.RAIN_VISOR_LAYER_E1_SURFACE_TEST then
        local editor = rainDynamicSceneCopyState.visorLayerEditor(name)
        if not r.RAIN_VISOR_LAYER then ui.textWrapped('Blocked: visor layer is off')
        elseif not r.RAIN_VISOR_SCENE_STACK then
            ui.textWrapped('Blocked: no visor rendering path enabled')
        elseif not editor or not editor.targetMesh or #editor.targetMesh == 0 then
            ui.textWrapped('Blocked: target mesh missing')
        elseif editor.visible == false then ui.textWrapped('Blocked: target Visible is off')
        elseif not test.lastDrawTime or os.clock() - test.lastDrawTime > 1 then
            ui.textWrapped('Waiting: no recent visor draw callback for the selected placement')
        end
        if test.status then ui.textWrapped(test.status) end
    end
    ui.textWrapped('Green=coating, cyan=INT, magenta=EXT. Final placement temporarily '
        .. 'tints the band too. This tests geometry/blending only; it is not a reflection.')
end
rainDynamicSceneCopyState.visorLayerDefs = function()
    local T = appFolder .. '/texture/'
    -- BAND-SDF-1: signed-distance band (clean anti-aliased edge); RAIN_VISOR_LAYER_BAND_SDF=false -> the binary original
    local BAND = cfg.RUNTIME.RAIN_VISOR_LAYER_BAND_SDF == false and 'GLASS/FX/ext_txBand.png' or 'GLASS/FX/ext_txBand_sdf.png'
    local defs = {
        -- s44: all two-sided (user: single-sided parts were overdrawn by
        -- the two-sided ones; the cost difference is negligible).
        housing = {
            { mesh = 'FRAME_MAIN', two = true, mat = 'FRAME',
                tex = T .. 'GLASS/E1_GEOMETRY/frame_txDiffuse.dds',
                nrm = T .. 'GLASS/E1_GEOMETRY/frame_txNormal.dds' },
            { mesh = 'BAND_INNER', two = true, grey = true, mat = 'RUBBER', interior = true,
                nrm = T .. 'GLASS/E1_GEOMETRY/rubber_txNormal.dds' },
            { mesh = 'BODY_FABRIC_TRACE', two = true, mat = 'FABRIC', interior = true,
                tex = T .. 'GLASS/E1_GEOMETRY/fabric_txDiffuse.dds',
                nrm = T .. 'GLASS/E1_GEOMETRY/fabric_txNormal.dds',
                maps = T .. 'GLASS/E1_GEOMETRY/fabric_txMaps.png' },
            {mesh='CAM',two=true,mat='CAM',tex=T..'GLASS/E1_GEOMETRY/cam_txDiffuse.dds'},
            {mesh='CAM_COVER',two=true,mat='CAM',tex=T..'GLASS/E1_GEOMETRY/camCover_txDiffuse.dds'},
            {mesh='CAM_FABRIC',two=true,mat='CAM',tex=T..'GLASS/E1_GEOMETRY/camFabric_txDiffuse.dds',
                nrm=T..'GLASS/E1_GEOMETRY/camFabric_txNormal.dds',maps=T..'GLASS/E1_GEOMETRY/camFabric_txMaps.dds'},
        },
        -- back to front (outermost first, as seen from the eye)
        glass = {
            { mesh = 'GLASS_COAT_FX', two = true, kind = 2,
              scratch = T .. 'GLASS/FX/coat_scratch.dds' },   -- S1 (section 106): docs/tools/build_visor_scratch_dds.py
            { rain = true },
            -- GLASS-ORDER-1: EXT band before INT -- the eye looks through INT (innermost) at EXT, so the INT optics /
            -- E2/E3 refract the band (their capture is taken after it). rev s55-s57 drew EXT last ('the band owns the
            -- final overlap') because the band was not in the capture; RAIN_VISOR_LAYER_EXT_LAST restores that order.
            { mesh = 'GLASS_EXT_FX', two = true, kind = 1,
              tex = T .. BAND,
              nrm = T .. 'GLASS/FX/ext_txNormal.png' },
            { mesh = 'GLASS_INT_FX', two = true, kind = 3,
              band = T .. BAND,
              bandUV = T .. 'GLASS/GLASS_INT_EXT_UV_FIELD.dds',
              nrm = T .. 'GLASS/FX/int_txNormal.dds',
              outline = T .. 'GLASS/FX/int_outline.png',
              lens = T .. 'GLASS/FX/int_lens.dds',
              rim = T .. 'GLASS/FX/int_rim.dds' },   -- R1 (section 91): docs/tools/build_visor_rim_field.py
        },
    }
    if cfg.RUNTIME.RAIN_VISOR_LAYER_EXT_LAST then   -- comparison: rev s55-s57 order (EXT over INT, band not refracted)
        local g = defs.glass
        g[#g - 1], g[#g] = g[#g], g[#g - 1]
    end
    return defs
end
-- s56: per-mesh parameter UI of the custom-shader (*_OVERLAY) meshes,
-- shown in the KN5 tab material popup.
rainDynamicSceneCopyState.visorLayerItemFor = function(meshName)
    local vl = rainDynamicSceneCopyState.visorLayer
    local defs = vl.defs or rainDynamicSceneCopyState.visorLayerDefs()
    for _, it in ipairs(defs.housing) do
        if it.mesh == meshName then return nil end
    end
    for _, it in ipairs(defs.glass) do
        if it.mesh == meshName then return it end
    end
    if meshName == 'GLASS_RAINFX' then return { rainNote = true } end
    return nil
end
-- S1 (section 106): scratch wear W = the RainFX2 coat wear (B1d: grows with rain time at coatWearRate, tear-off resets) --
-- read from the loaded core only (never loads it here); manual W when RainFX2 is off or the link is unticked
rainDynamicSceneCopyState.scratchWear = function()
    local r = cfg.RUNTIME
    if r.RAIN_VISOR_LAYER_SCRATCH_W_RAINFX ~= false then
        local core = rainDynamicSceneCopyState.rainfx2
        if core then return math.min(math.max(core.coatWear or (core.p and core.p.coatWear) or 0, 0), 1) end
    end
    return r.RAIN_VISOR_LAYER_SCRATCH_W or 0.5
end
rainDynamicSceneCopyState.visorLayerParamUI = function(editor, item)
    local r = cfg.RUNTIME
    local function sl(label, key, a, b, fmt)
        local v, ch = ui.slider(label, r[key], a, b, fmt)
        if ch then r[key] = v;rainDynamicSceneCopyState.materialSettings:markDirty() end
    end
    local function ck(label, key)
        if ui.checkbox(label, r[key]) then
            r[key] = not r[key];rainDynamicSceneCopyState.materialSettings:markDirty()
        end
    end
    if item.retired then
        ui.textWrapped('Retired housing overlay: hidden and excluded from rendering and reflection capture.')
        return
    end
    if item.mesh and not item.rain then   -- O1 (section 89)
        ck('Claim depth over the car glass (O1: windscreen water cannot cover this layer where it owns its pixel)', 'RAIN_VISOR_LAYER_DEPTH_CLAIM_'..item.mesh)
        sl('  claim where layer alpha >= (all glass layers)', 'RAIN_VISOR_LAYER_DEPTH_CLAIM_A', 0.05, 1.0, '%.2f')
        ck('  O1 depth claim on (all glass layers)', 'RAIN_VISOR_LAYER_DEPTH_CLAIM')
        local vl=rainDynamicSceneCopyState.visorLayer
        ui.text(string.format('  claimed layers this frame: %d%s',vl.claimDrawn or 0,vl.claimErr and (' | '..vl.claimErr) or ''))
    end
    ui.text('Custom shader (rainVisorLayer.hlsl), scene stack. '
        .. 'Values are runtime config (RAIN_VISOR_LAYER_*).')
    if item.rainNote then
        ui.text('Rain surface: its parameters are in the RainFX tab.')
        return
    end
    if item.mat == 'FRAME' then
        sl('Frame normal', 'RAIN_VISOR_LAYER_FRAME_NORMAL', 0.0, 3.0, '%.2f')
        sl('Frame spec', 'RAIN_VISOR_LAYER_FRAME_SPEC', 0.0, 2.0, '%.2f')
        sl('Frame gloss', 'RAIN_VISOR_LAYER_FRAME_GLOSS', 0.0, 1.0, '%.2f')
    elseif item.mat == 'RUBBER' then
        sl('Glass line grey', 'RAIN_VISOR_LAYER_BORDER_GREY', 0.0, 0.5, '%.3f')
        sl('Glass line normal', 'RAIN_VISOR_LAYER_RUBBER_NORMAL', 0.0, 3.0, '%.2f')
        sl('Glass line spec', 'RAIN_VISOR_LAYER_RUBBER_SPEC', 0.0, 2.0, '%.2f')
        sl('Glass line gloss', 'RAIN_VISOR_LAYER_RUBBER_GLOSS', 0.0, 1.0, '%.2f')
    elseif item.mat == 'FABRIC' then
        sl('Fabric normal (fuzz)', 'RAIN_VISOR_LAYER_FABRIC_NORMAL', 0.0, 3.0, '%.2f')
        sl('Fabric sheen', 'RAIN_VISOR_LAYER_FABRIC_SHEEN', 0.0, 2.0, '%.2f')
        sl('Fabric sheen power', 'RAIN_VISOR_LAYER_FABRIC_SHEEN_POWER', 1.0, 8.0, '%.2f')
        sl('Fabric spec', 'RAIN_VISOR_LAYER_FABRIC_SPEC', 0.0, 2.0, '%.2f')
        sl('Fabric gloss (x txMaps G)', 'RAIN_VISOR_LAYER_FABRIC_GLOSS', 0.0, 1.0, '%.2f')
        sl('Fabric lit-zone lift (direct light)', 'RAIN_VISOR_LAYER_FABRIC_LIT_LIFT', 0.0, 3.0, '%.2f')
    elseif item.kind == 1 then
        sl('Glass film alpha (outside the band)', 'RAIN_VISOR_LAYER_GLASS_ALPHA', 0.0, 0.5, '%.3f')
        sl('Top band normal relief', 'RAIN_VISOR_LAYER_EXT_RELIEF', 0.0, 3.0, '%.3f')
        sl('Top band opacity', 'RAIN_VISOR_LAYER_BAND_OPACITY', 0.0, 1.0, '%.2f')
        ck('Top band responds to external light', 'RAIN_VISOR_LAYER_BAND_EXTERNAL_LIGHT')
        sl('Top band brightness with external light off', 'RAIN_VISOR_LAYER_BAND_UNLIT_BRIGHTNESS', 0.0, 1.0, '%.3f')
        sl('Top band starts at texture alpha', 'RAIN_VISOR_LAYER_BAND_ALPHA_MIN', 0.0, 0.99, '%.2f')
        rainDynamicSceneCopyState.tintExtDevUI(sl, ck)   -- section 263 (266f: eye gate only; the passes moved)
    elseif item.kind == 2 then
        sl('Glass film alpha (shared by coating / inner glass)', 'RAIN_VISOR_LAYER_GLASS_ALPHA', 0.0, 0.5, '%.3f')
        ui.separator()
        -- S1 scratch / dust (section 106)
        ck('Scratch / dust (S1)', 'RAIN_VISOR_LAYER_SCRATCH')
        if r.RAIN_VISOR_LAYER_SCRATCH ~= false then
            if type(r.RAIN_VISOR_LAYER_SCRATCH_PREVIEW) ~= 'number' then
                r.RAIN_VISOR_LAYER_SCRATCH_PREVIEW = r.RAIN_VISOR_LAYER_SCRATCH_PREVIEW == true and 1 or 0
            end
            sl('  preview: 0 off / 1 S0 texture (sharp) + UV grid / 2 lod (R used, G defocus, B screen; /12)', 'RAIN_VISOR_LAYER_SCRATCH_PREVIEW', 0, 2, '%.0f')
            ck('  wear W from RainFX2 coat wear (tear-off resets)', 'RAIN_VISOR_LAYER_SCRATCH_W_RAINFX')
            if r.RAIN_VISOR_LAYER_SCRATCH_W_RAINFX == false then
                sl('  wear W (manual)', 'RAIN_VISOR_LAYER_SCRATCH_W', 0.0, 1.0, '%.2f')
            end
            ui.text(string.format('  W now: %.2f', rainDynamicSceneCopyState.scratchWear()))
            sl('  grain floor (cut faint noise; strength below is removed)', 'RAIN_VISOR_LAYER_SCRATCH_FLOOR', 0.0, 0.5, '%.3f')
            sl('  sun gain', 'RAIN_VISOR_LAYER_SCRATCH_GAIN', 0.0, 1.0, '%.3f')
            sl('  groove wall tilt min (deg)', 'RAIN_VISOR_LAYER_SCRATCH_BETA_MIN', 0.0, 80.0, '%.0f')
            sl('  groove wall tilt max (deg)', 'RAIN_VISOR_LAYER_SCRATCH_BETA_MAX', 0.0, 80.0, '%.0f')
            sl('  groove scatter (white when lit)', 'RAIN_VISOR_LAYER_SCRATCH_DIFF', 0.0, 2.0, '%.2f')
            sl('  refracted lobe through the walls', 'RAIN_VISOR_LAYER_SCRATCH_TRANS', 0.0, 4.0, '%.2f')
            sl('  lobe sharpness', 'RAIN_VISOR_LAYER_SCRATCH_TRANS_EXP', 2.0, 400.0, '%.0f')
            sl('  grazing-view coverage boost (Fresnel)', 'RAIN_VISOR_LAYER_SCRATCH_FRES_K', 0.0, 10.0, '%.1f')
            sl('  dust halo share (screen sources)', 'RAIN_VISOR_LAYER_SCRATCH_ISO', 0.0, 1.0, '%.2f')
            sl('  diffuse sky veil', 'RAIN_VISOR_LAYER_SCRATCH_VEIL', 0.0, 0.2, '%.3f')
            sl('  defocus: pupil (mm; 0 = sharp)', 'RAIN_VISOR_LAYER_SCRATCH_PUPIL_MM', 0.0, 6.0, '%.1f')
            sl('  defocus: real eye-to-visor distance (mm)', 'RAIN_VISOR_LAYER_SCRATCH_VISOR_MM', 20.0, 120.0, '%.0f')
            ui.text(string.format('  blur angle %.2f deg', math.deg((r.RAIN_VISOR_LAYER_SCRATCH_PUPIL_MM or 0.2) / math.max(r.RAIN_VISOR_LAYER_SCRATCH_VISOR_MM or 74.0, 1))))
            sl('  screen sources gain (floodlights / headlights; 0 = off)', 'RAIN_VISOR_LAYER_SCRATCH_IMG_GAIN', 0.0, 10.0, '%.2f')
            sl('  screen source threshold (x scene mean)', 'RAIN_VISOR_LAYER_SCRATCH_THR', 0.0, 50.0, '%.1f')
            sl('  dust halo blur (mip)', 'RAIN_VISOR_LAYER_SCRATCH_HALO_LOD', 0.0, 8.0, '%.1f')
        end
        ui.separator()
        rainDynamicSceneCopyState.e1SurfaceUI()
        rainDynamicSceneCopyState.cachedOptics:ui()
        if not cfg.RUNTIME.RAIN_VISOR_OPTICS_ENABLED then
            rainDynamicSceneCopyState.e1SourceUI()
            rainDynamicSceneCopyState.e1PrimaryUI()
        end
    elseif item.kind == 3 then
        rainDynamicSceneCopyState.cachedOptics:ui()
        ck('INT rim optics (R2h: inner-liner step + cliff / gentle lens)', 'RAIN_VISOR_LAYER_OPTICS')
        ck('  rim source = V-D background (one copy less; no water / band in the rim)', 'RAIN_VISOR_LAYER_RIM_SRC_VD')
        ck('Hidden meshes cast no shadow (section 252)', 'RAIN_VISOR_CASTER_CLEANUP')
        ck('  screws / wings cast no shadow (section 254)', 'RAIN_VISOR_CASTER_TRIM')
        ck('  284: FRAME_MAIN double-face shadow (shell shadows the face / interior)', 'RAIN_VISOR_FRAME_DOUBLE_SHADOW')
        ui.textWrapped(rainDynamicSceneCopyState.nativeHousing.dblShadowStatus or 'FRAME_MAIN double-face shadow: pending')
        ui.textWrapped(rainDynamicSceneCopyState.casterAudit.status or 'Shadow casters: pending')
        ui.textWrapped('  probe: ' .. tostring(rainDynamicSceneCopyState.cachedOptics.shadowStatus or '-')
            .. (rainDynamicSceneCopyState.cachedOptics.probeReady and ' | ready' or ' | not ready'))
        ui.separator()
        ck('V-D0 whole-visor defocus (image-space bokeh, our thin-lens CoC; TRAIL_REVIEW3 section 142)', 'RAIN_VISOR_LAYER_VD')
        if r.RAIN_VISOR_LAYER_VD ~= true then
            -- section 252: V-D is required (fabric reads as cloth only through it; E7 / ghosts / rim read its background)
            ui.textColored('  Required: without V-D the fabric turns plastic and the E7 reflection / ghost input is black.', rgbm(1, .6, .2, 1))
        end
        if r.RAIN_VISOR_LAYER_VD == true then
            sl('  entrance pupil A (mm)', 'RAIN_VISOR_LAYER_VD_APERTURE_MM', 0.0, 4.0, '%.2f')
            sl('  focus distance zf (m)', 'RAIN_VISOR_LAYER_VD_FOCUS_M', 0.03, 2.0, '%.3f')
            sl('  strength (x CoC)', 'RAIN_VISOR_LAYER_VD_GAIN', 0.0, 3.0, '%.2f')
            sl('  max CoC radius (px; DOF strength, 0 = off)', 'RAIN_VISOR_LAYER_VD_MAX_PX', 0.0, 40.0, '%.0f')   -- 277: user range 0-40
            sl('  taps', 'RAIN_VISOR_LAYER_VD_TAPS', 4.0, 48.0, '%.0f')
            sl('  near-content depth slack (x visor distance)', 'RAIN_VISOR_LAYER_VD_NEAR_SLACK', 1.0, 4.0, '%.2f')
            sl('  housing range without visor (m; beyond = far, kept sharp)', 'RAIN_VISOR_LAYER_VD_OPEN_NEAR_M', 0.1, 2.0, '%.2f')
            do   -- section 178: per camera
                local cur = rainDynamicSceneCopyState.vdCameraEntry()
                ui.text('  cameras (current: ' .. (cur and cur[2] or '?') .. ')')
                for i, c in ipairs(rainDynamicSceneCopyState.vdCameras) do
                    if i % 2 == 0 then ui.sameLine(330, 0) end
                    ck('    ' .. c[2], 'RAIN_VISOR_LAYER_VD_CAM_' .. c[1])
                end
            end
            ck('  exclude the INT rim lens body (section 141)', 'RAIN_VISOR_LAYER_VD_EXCLUDE_RIM')
            sl('  coverage estimate threshold (only without RainFX2 cover; 0 = additive)', 'RAIN_VISOR_LAYER_VD_COVER', 0.0, 1.0, '%.2f')
            sl('  debug: 0 off / 1 CoC (R visor, G opaque depth, B opaque near) / 2 kept sharp: rim + haze (blue = visor) / 3 near coverage / 4 visor layer (difference x4) / 5 visor layer coverage / 6 G-buffer as used (R distance / 0.3 m, G kept, B coverage; grey = housing in front, black = no visor) / 7 hybrid class map (blue cheap, red full, green half candidate, yellow boundary) / 8 A/B difference / 9 A/B candidate', 'RAIN_VISOR_LAYER_VD_DEBUG', 0.0, 9.0, '%.0f')
            ui.textWrapped('  '..(rainDynamicSceneCopyState.visorDefocus.status or 'V-D0 pending'))
            rainDynamicSceneCopyState.vdEvalUI(ck,sl)
        end
        ui.separator()
        -- A/B (E7 review): the pre-GLASS-ORDER-1 order -- INT right after rain, EXT last; both captures before EXT
        if ui.checkbox('EXT band drawn last (pre GLASS-ORDER-1 order, A/B)', r.RAIN_VISOR_LAYER_EXT_LAST == true) then
            r.RAIN_VISOR_LAYER_EXT_LAST = not r.RAIN_VISOR_LAYER_EXT_LAST
            local vl = rainDynamicSceneCopyState.visorLayer;vl.defs = nil;vl.drawnSet = nil
        end
        ck('R1 rim field preview (red = crease / step, blue = inner edge, green = outward points up; isolines 0.1)', 'RAIN_VISOR_LAYER_RIM_PREVIEW')
        sl('  cliff deviation right behind the liner (deg)', 'RAIN_VISOR_LAYER_RIM_DEV_DEG', 0.0, 40.0, '%.1f')
        sl('  cliff width (share of the band)', 'RAIN_VISOR_LAYER_RIM_CLIFF_W', 0.01, 0.5, '%.3f')
        sl('  cliff blur (mip)', 'RAIN_VISOR_LAYER_RIM_CLIFF_BLUR', 0.0, 6.0, '%.2f')
        sl('  cliff smear (x the deviation a pixel spans)', 'RAIN_VISOR_LAYER_RIM_SMEAR_K', 0.0, 4.0, '%.2f')
        sl('  gentle lens deviation at the outer edge (deg)', 'RAIN_VISOR_LAYER_RIM_END_DEG', 0.0, 45.0, '%.1f')
        sl('  gentle lens growth power', 'RAIN_VISOR_LAYER_RIM_POWER', 0.5, 6.0, '%.2f')
        sl('  step width (rim texels from the inner edge)', 'RAIN_VISOR_LAYER_RIM_STEP_TEX', 0.1, 8.0, '%.2f')
        sl('  step strength', 'RAIN_VISOR_LAYER_RIM_STEP_K', 0.0, 1.0, '%.2f')
        sl('  risers in the step (connected lines)', 'RAIN_VISOR_LAYER_RIM_STEP_N', 1, 6, '%.0f')
        sl('  riser share of a step cell', 'RAIN_VISOR_LAYER_RIM_RISER', 0.05, 0.9, '%.2f')
        ck('  risers at the outer edge too (same shape; section 255)', 'RAIN_VISOR_LAYER_RIM_OUTER')
        sl('  incidence exponent (1 = physical; lower = sides bend like the top)', 'RAIN_VISOR_LAYER_RIM_INC_K', 0.0, 1.0, '%.2f')
        sl('  radial share of the bend direction (0 edge normal .. 1 from the visor centre)', 'RAIN_VISOR_LAYER_RIM_RADIAL_K', 0.0, 1.0, '%.2f')
        sl('  step facet deviation (deg)', 'RAIN_VISOR_LAYER_RIM_STEP_DEG', 0.0, 40.0, '%.1f')
        sl('  step reflection', 'RAIN_VISOR_LAYER_RIM_REFLECT', 0.0, 3.0, '%.2f')
        sl('  step sun glint', 'RAIN_VISOR_LAYER_RIM_SPEC', 0.0, 20.0, '%.1f')
        sl('  gentle lens blur (mip)', 'RAIN_VISOR_LAYER_RIM_BLUR', 0.0, 4.0, '%.2f')
        sl('  direction sign (+1 shows the scene beyond the rim)', 'RAIN_VISOR_LAYER_RIM_SIGN', -1.0, 1.0, '%.0f')
        ck('  re-project the EXT band texture into the rim (A/B; off = the band as captured)', 'RAIN_VISOR_LAYER_RIM_BAND_OVERLAY')
        sl('Rim optics brightness (effect gain)', 'RAIN_VISOR_LAYER_OPTICS_BRIGHTNESS', 0.0, 2.0, '%.2f')
        sl('Convex region tint darkness', 'RAIN_VISOR_LAYER_OPTICS_CONVEX_TINT', 0.0, 1.0, '%.2f')
        ui.textWrapped('Convex tint: 0 clear / 1 black. Uses the authored convex region including its crown; keeps the central window clear.')
    end
    if item.interior then
        ui.separator()
        ui.text('Interior light (shared by fabric and glass line)')
        ck('Helmet shadow (sun only through the opening)', 'RAIN_VISOR_LAYER_HELMET_SHADOW')
        sl('Shadow: sun-forward cos dark', 'RAIN_VISOR_LAYER_SHADOW_COS_LO', -1.0, 1.0, '%.2f')
        sl('Shadow: sun-forward cos lit', 'RAIN_VISOR_LAYER_SHADOW_COS_HI', -1.0, 1.0, '%.2f')
        sl('Interior ambient', 'RAIN_VISOR_LAYER_INTERIOR_AMBIENT', 0.0, 1.5, '%.2f')
        sl('Interior: sun bounce', 'RAIN_VISOR_LAYER_SUN_BOUNCE', 0.0, 1.0, '%.2f')
        sl('Interior: bounce kept in shadow', 'RAIN_VISOR_LAYER_BOUNCE_BASE', 0.0, 1.0, '%.2f')
        sl('Interior: light through opening', 'RAIN_VISOR_LAYER_OPENING', 0.0, 1.5, '%.2f')
        sl('Interior: sky chroma (0 neutral)', 'RAIN_VISOR_LAYER_INTERIOR_SKY_CHROMA', 0.0, 1.0, '%.2f')
    end
    ui.separator()
    ui.text('Shared lighting (all custom-shader meshes)')
    ck('Housing: native engine multimap', 'RAIN_VISOR_LAYER_NATIVE_HOUSING')
    if r.RAIN_VISOR_LAYER_NATIVE_HOUSING and item.mat then
        ui.textWrapped('Native housing uses engine lighting/shadows and original material textures. Custom light controls below apply to glass/legacy housing only.')
        ui.textWrapped(rainDynamicSceneCopyState.nativeHousingStatus or 'Waiting for native material setup')
    end
    ck('Housing: reference multimap lighting', 'RAIN_VISOR_LAYER_REFERENCE_HOUSING')
    sl('Stack sun (x HDR light colour)', 'RAIN_VISOR_LAYER_SUN_HDR', 0.0, 3.0, '%.2f')
    sl('Ambient (x source-mean luminance)', 'RAIN_VISOR_LAYER_AMBIENT', 0.0, 2.0, '%.2f')
    sl('Ambient sky chroma', 'RAIN_VISOR_LAYER_AMBIENT_SAT', 0.0, 1.0, '%.2f')
    sl('Ambient floor (down faces)', 'RAIN_VISOR_LAYER_AMBIENT_FLOOR', 0.0, 1.0, '%.2f')
    sl('Ambient mip', 'RAIN_VISOR_LAYER_AMBIENT_MIP', 0.0, 10.0, '%.1f')
    ck('Normal maps: flip green', 'RAIN_VISOR_LAYER_NORMAL_FLIP_G')
    ck('Light direction flip (toward light = -lightDirection)', 'RAIN_VISOR_LAYER_LIGHT_FLIP')
    ui.text('(These settings are runtime values, like the RainFX tab; save them to the Lua defaults when final.)')
end
rainDynamicSceneCopyState.visorLayerEditor = function(meshName)
    for _, e in ipairs(MATERIAL_EDITORS or {}) do
        if e.meshName == meshName then return e end
    end
    return nil
end
-- Hide (or restore) every visor KN5 mesh in the normal scene pass.
-- s51: names of the meshes the overlay draws itself.
rainDynamicSceneCopyState.visorLayerDrawnSet = function()
    local vl = rainDynamicSceneCopyState.visorLayer
    if vl.drawnSet then return vl.drawnSet end
    local set = {}
    local defs = vl.defs or rainDynamicSceneCopyState.visorLayerDefs()
    for _, it in ipairs(defs.glass) do if it.mesh then set[it.mesh] = true end end
    -- Rain is drawn by its own callback, not by the native DUMMY material.
    set.GLASS_RAINFX = true
    vl.drawnSet = set
    return set
end
-- Hide (or restore) the overlay-drawn visor meshes in the scene pass.
-- s51: meshes the overlay does not draw always follow their Visible box.
rainDynamicSceneCopyState.visorLayerSceneHide = function(hide)
    local vl = rainDynamicSceneCopyState.visorLayer
    local drawn = rainDynamicSceneCopyState.visorLayerDrawnSet()
    for _, e in ipairs(MATERIAL_EDITORS or {}) do
        if e.targetMesh and #e.targetMesh > 0 then
            local hideThis = hide and drawn[e.meshName]
            -- Custom optical sheets have no native colour/shadow role. Hiding
            -- only at HUD time is too late for the engine shadow render list.
            if drawn[e.meshName] then e.targetMesh:setShadows(false) end
            e.targetMesh:setVisible((not hideThis) and e.visible or false, false)
        end
    end
    vl.hidden = hide
end
-- FX sheets have no native mirror colour/shadow role.
rainDynamicSceneCopyState.visorLayerPassSwitch = function()
    rainDynamicSceneCopyState.visorLayerSceneHide(true)
end
render.on('mirror.track.opaque',rainDynamicSceneCopyState.visorLayerPassSwitch)
-- 280: H2a zeroes the engine sun of the fill meshes and draws its own sun in the MAIN pass only; car mirrors showed the
-- face / housing unlit (the 'shadow' left in the mirror). Authored values for the mirror pass, zeroed again for the main.
render.on('mirror.track.opaque', function()
    if cfg.RUNTIME.RAIN_VISOR_LAYER_H2_MIRROR_ENGINE_SUN == false then return end
    local o = rainDynamicSceneCopyState.cachedOptics
    if o and o.nativeSunPass then pcall(o.nativeSunPass, o, true) end
end)
-- 282: zeroed again as soon as the mirror's opaque geometry is done (mirror.root.transparent), plus main.track.opaque /
-- main.root.opaque / onSceneReady as fallbacks. With only main.root.opaque the main view kept the authored (engine) sun
-- on most frames: BAND_INNER (the fill mesh with engine sun; the E-1 cloth is not held) flickered between the correct
-- dark / contrasty look and a hazy double-sun look, only where the engine sun lights it.
do
    local function rezero()
        local o = rainDynamicSceneCopyState.cachedOptics
        if o and o.nativeSunPass then pcall(o.nativeSunPass, o, false) end
    end
    render.on('mirror.root.transparent', rezero)
    render.on('main.track.opaque', rezero)
    render.on('main.root.opaque', rezero)
    render.onSceneReady(rezero)
end
rainDynamicSceneCopyState.visorLayerDrawItem = function(item, ov)
    local r = cfg.RUNTIME
    if item.mat and not ov.internalSource then return end -- native KN5 main-camera draw
    local vl = rainDynamicSceneCopyState.visorLayer
    local e = ov.internalSource and rainDynamicSceneCopyState.e1SourceEditor(item.mesh)
        or rainDynamicSceneCopyState.visorLayerEditor(item.mesh)
    if not e or not e.targetMesh or #e.targetMesh == 0 or e.visible == false then
        return
    end
    local shader = vl.shader
    if not shader then return false end
    if not ov.internalSource and ov.viewKey and item.drawViewKey==ov.viewKey then return true end
    local sim = ac.getSim()
    local lc = sim and sim.lightColor or rgb(1, 1, 1)
    local lmax = math.max(lc.r, lc.g, lc.b, 1e-3)
    local sun = rgb(lc.r / lmax, lc.g / lmax, lc.b / lmax)
        * (r.RAIN_VISOR_LAYER_SUN * math.min(1.0, lmax))
    if ov.hdr then
        -- s53 scene stack: real HDR light colour, toned by post-processing
        sun = rgb(lc.r, lc.g, lc.b) * r.RAIN_VISOR_LAYER_SUN_HDR
    end
    if ov.internalSource then sun = sun * r.RAIN_VISOR_LAYER_E1_SOURCE_SUN_WEIGHT end
    item.params = item.params or {
        mesh = e.targetMesh, transform = 'original', shader = shader,
        textures = { txLayerDiffuse = false, txLayerSource = false,
            txLayerNormal = false, txLayerMaps = false, txLayerOutline = false, txLayerLens = false, txLayerRim = false, txLayerScratch = false, txLayerBand = false, txLayerBandUV = false },
        values = {},
    }
    local p = item.params
    p.async=true
    p.shader = ov.internalSource and r.RAIN_VISOR_LAYER_E1_SOURCE_MODE == 2 and [[
        float4 main(PS_IN pin) {
            float checker = fmod(floor(pin.Tex.x*16)+floor(pin.Tex.y*16),2);
            float3 color = gLayerMat < 0.5 ? float3(1,0.15,0.05)
                : gLayerMat < 1.5 ? float3(0.05,1,0.15)
                : gLayerMat < 2.5 ? float3(0.1,0.2,1)
                : gLayerMat < 3.5 ? float3(1,0.5,0.15) : float3(0.7,0.1,1);
            return float4(color * lerp(0.3,1,checker),1);
        }
    ]] or shader
    p.mesh = e.targetMesh
    p.textures.txLayerDiffuse = item.tex or ov.src
    p.textures.txLayerSource = ov.src
    p.textures.txLayerNormal = item.nrm or ov.src
    p.textures.txLayerOutline = item.outline or ov.src
    p.textures.txLayerLens = item.lens or ov.src
    p.textures.txLayerRim = item.rim or ov.src   -- R1 rim field (section 91)
    p.textures.txLayerScratch = item.scratch or ov.src   -- S1 scratch / dust (section 106)
    p.textures.txLayerBand = item.band or ov.src
    p.textures.txLayerBandUV = item.bandUV or ov.src
    p.textures.txLayerMaps = item.maps or ov.src
    if rainDynamicSceneCopyState.nativeGlass then
        rainDynamicSceneCopyState.nativeGlass:bind(p,'Layer',not ov.internalSource and ov.hdr==true)
    else
        p.textures.txLayerNativeDepth=false
        p.values.gLayerNativeOn=0
        p.values.gLayerNativePixelScale=vec2(1,1)
    end
    local v = p.values
    local M = item.mat or 'FRAME'
    local function mr(key, def)
        local val = r['RAIN_VISOR_LAYER_' .. M .. '_' .. key]
        return val == nil and def or val
    end
    v.gLayerMat = item.mesh=='DRIVER_FACE' and 3.0
        or item.mesh=='DRIVER_BALAKLAVA' and 4.0
        or M == 'FABRIC' and 2.0 or (M == 'RUBBER' and 1.0 or 0.0)
    v.gLayerReferenceHousing = r.RAIN_VISOR_LAYER_REFERENCE_HOUSING and 1.0 or 0.0
    v.gLayerUseNormal = item.nrm and 1.0 or 0.0
    v.gLayerUseMaps = item.maps and 1.0 or 0.0
    v.gLayerNormalFlipG = r.RAIN_VISOR_LAYER_NORMAL_FLIP_G and 1.0 or 0.0
    v.gLayerNormalStrength = item.kind == 1 and (r.RAIN_VISOR_LAYER_EXT_RELIEF or 1.0) or mr('NORMAL', 1.0)
    v.gLayerSpec = mr('SPEC', 0.0)
    v.gLayerGloss = mr('GLOSS', 0.5)
    v.gLayerSheen = mr('SHEEN', 0.0)
    v.gLayerSheenPower = mr('SHEEN_POWER', 3.0)
    v.gLayerHDR = ov.hdr and 1.0 or 0.0
    v.gLayerFabricLitLift = r.RAIN_VISOR_LAYER_FABRIC_LIT_LIFT or 0.6
    v.gLayerKind = item.kind or 0
    v.gLayerUseDiffuse = item.tex and 1.0 or 0.0
    local g = r.RAIN_VISOR_LAYER_BORDER_GREY
    v.gLayerColor = item.grey and rgb(g, g, g) or rgb(0.5, 0.5, 0.5)
    local ld = sim and sim.lightDirection or vec3(0, -1, 0)
    v.gLayerLightDir = r.RAIN_VISOR_LAYER_LIGHT_FLIP and vec3(-ld.x, -ld.y, -ld.z) or ld
    -- hemisphere chroma: luminance-normalised, desaturated toward grey
    local function chroma(c)
        c = c or rgb(1, 1, 1)
        local l = math.max(0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b, 1e-4)
        local k = math.max(0.0, r.RAIN_VISOR_LAYER_AMBIENT_SAT)
        return rgb(1 + (c.r / l - 1) * k, 1 + (c.g / l - 1) * k, 1 + (c.b / l - 1) * k)
    end
    v.gLayerAmbSky = chroma(sim and sim.skyColor)
    v.gLayerAmbHorizon = chroma(sim and (sim.horizonColor or sim.fogColor))
    if item.interior then
        local k = math.max(0.0, r.RAIN_VISOR_LAYER_INTERIOR_SKY_CHROMA)
        local function toward(c)
            return rgb(1 + (c.r - 1) * k, 1 + (c.g - 1) * k, 1 + (c.b - 1) * k)
        end
        v.gLayerAmbSky = toward(v.gLayerAmbSky)
        v.gLayerAmbHorizon = toward(v.gLayerAmbHorizon)
    end
    v.gLayerAmbFloor = r.RAIN_VISOR_LAYER_AMBIENT_FLOOR
    local sunVis, ambK = 1.0, 1.0
    if item.interior and r.RAIN_VISOR_LAYER_HELMET_SHADOW and sim then
        local L = v.gLayerLightDir
        local f = sim.cameraLook
        local c = L.x * f.x + L.y * f.y + L.z * f.z
        local lo = r.RAIN_VISOR_LAYER_SHADOW_COS_LO
        local hi = math.max(r.RAIN_VISOR_LAYER_SHADOW_COS_HI, lo + 1e-3)
        local t = math.min(math.max((c - lo) / (hi - lo), 0.0), 1.0)
        sunVis = t * t * (3.0 - 2.0 * t)
        ambK = r.RAIN_VISOR_LAYER_INTERIOR_AMBIENT
    end
    v.gLayerSun = sun * sunVis
    v.gLayerAmbientGain = r.RAIN_VISOR_LAYER_AMBIENT * ambK
    if item.interior then
        local base = math.min(math.max(r.RAIN_VISOR_LAYER_BOUNCE_BASE, 0.0), 1.0)
        v.gLayerBounce = sun * (r.RAIN_VISOR_LAYER_SUN_BOUNCE
            * (base + (1.0 - base) * sunVis))
        v.gLayerBounceFrame = r.RAIN_VISOR_LAYER_OPENING
    else
        v.gLayerBounce = rgb(0, 0, 0)
        v.gLayerBounceFrame = 0.0
    end
    v.gLayerAmbientMip = r.RAIN_VISOR_LAYER_AMBIENT_MIP
    v.gLayerGlassAlpha = r.RAIN_VISOR_LAYER_GLASS_ALPHA
    v.gLayerOptics = (item.kind == 3 and r.RAIN_VISOR_LAYER_OPTICS) and 1.0 or 0.0
    v.gLayerRimPreview = r.RAIN_VISOR_LAYER_RIM_PREVIEW and 1.0 or 0.0   -- R1 (section 91)
    v.gLayerRimDevDeg = r.RAIN_VISOR_LAYER_RIM_DEV_DEG or 1.5
    v.gLayerRimEndDeg = r.RAIN_VISOR_LAYER_RIM_END_DEG or 7.7
    v.gLayerRimPower = r.RAIN_VISOR_LAYER_RIM_POWER or 2.83
    v.gLayerRimCliffW = r.RAIN_VISOR_LAYER_RIM_CLIFF_W or 0.143   -- R2h (section 100)
    v.gLayerRimCliffBlur = r.RAIN_VISOR_LAYER_RIM_CLIFF_BLUR or 1.93
    v.gLayerRimSmearK = r.RAIN_VISOR_LAYER_RIM_SMEAR_K or 1.03
    v.gLayerRimStepTex = r.RAIN_VISOR_LAYER_RIM_STEP_TEX or 0.86
    v.gLayerRimStepK = r.RAIN_VISOR_LAYER_RIM_STEP_K or 0.72
    v.gLayerRimIncK = r.RAIN_VISOR_LAYER_RIM_INC_K or 1.0
    v.gLayerRimRadialK = r.RAIN_VISOR_LAYER_RIM_RADIAL_K or 0.0   -- R2g (section 99)
    v.gLayerRimCentreUV = vec2(r.RAIN_VISOR_LAYER_RIM_CENTRE_U or 0.4982, r.RAIN_VISOR_LAYER_RIM_CENTRE_V or 0.5788)
    v.gLayerRimStepN = math.max(1, math.floor((r.RAIN_VISOR_LAYER_RIM_STEP_N or 1) + 0.5))
    v.gLayerRimRiser = r.RAIN_VISOR_LAYER_RIM_RISER or 0.61
    v.gLayerRimOuter = r.RAIN_VISOR_LAYER_RIM_OUTER ~= false and 1 or 0   -- section 255: outer-edge risers
    v.gLayerRimStepDeg = r.RAIN_VISOR_LAYER_RIM_STEP_DEG or 10.7
    v.gLayerRimReflect = r.RAIN_VISOR_LAYER_RIM_REFLECT or 1.0
    v.gLayerRimSpec = r.RAIN_VISOR_LAYER_RIM_SPEC or 4.8
    v.gLayerRimBlur = r.RAIN_VISOR_LAYER_RIM_BLUR or 1.27
    v.gLayerRimSign = r.RAIN_VISOR_LAYER_RIM_SIGN or 1.0
    v.gLayerRimBandOverlay = r.RAIN_VISOR_LAYER_RIM_BAND_OVERLAY and 1.0 or 0.0   -- R2c (section 94)
    do   -- tan(angle) -> uv of the shot (vertical FOV, aspect of the target)
        local th = math.tan(math.rad(math.max((sim and sim.cameraFOV) or 56, 1)) * 0.5)
        local asp = math.max(ov.w or 1, 1) / math.max(ov.h or 1, 1)
        v.gLayerRimTanToUV = vec2(0.5 / (th * asp), 0.5 / th)
    end
    v.gLayerOpticsBrightness = r.RAIN_VISOR_LAYER_OPTICS_BRIGHTNESS or 1.0
    v.gLayerOpticsConvexTint = r.RAIN_VISOR_LAYER_OPTICS_CONVEX_TINT or 0.41
    v.gLayerScratchOn = (item.kind == 2 and item.scratch and r.RAIN_VISOR_LAYER_SCRATCH ~= false) and 1.0 or 0.0   -- S1 (section 106)
    do local pv = r.RAIN_VISOR_LAYER_SCRATCH_PREVIEW; v.gLayerScratchPreview = pv == true and 1.0 or tonumber(pv) or 0.0 end
    v.gLayerScratchW = rainDynamicSceneCopyState.scratchWear()
    v.gLayerScratchSize = vec2(4096, 1024)
    v.gLayerScratchGain = r.RAIN_VISOR_LAYER_SCRATCH_GAIN or 0.256
    v.gLayerScratchFloor = math.min(math.max(r.RAIN_VISOR_LAYER_SCRATCH_FLOOR or 0.011, 0.0), 0.9)
    v.gLayerScratchBetaMin = r.RAIN_VISOR_LAYER_SCRATCH_BETA_MIN or 15.0   -- S3 (section 110)
    v.gLayerScratchBetaMax = r.RAIN_VISOR_LAYER_SCRATCH_BETA_MAX or 55.0
    v.gLayerScratchDiff = r.RAIN_VISOR_LAYER_SCRATCH_DIFF or 0.39
    v.gLayerScratchTrans = r.RAIN_VISOR_LAYER_SCRATCH_TRANS or 1.0
    v.gLayerScratchTransExp = r.RAIN_VISOR_LAYER_SCRATCH_TRANS_EXP or 60.0
    v.gLayerScratchFresK = r.RAIN_VISOR_LAYER_SCRATCH_FRES_K or 3.0
    v.gLayerScratchIso = r.RAIN_VISOR_LAYER_SCRATCH_ISO or 0.30
    v.gLayerScratchVeil = r.RAIN_VISOR_LAYER_SCRATCH_VEIL or 0.019
    v.gLayerScratchBlurRad = (r.RAIN_VISOR_LAYER_SCRATCH_PUPIL_MM or 0.2) / math.max(r.RAIN_VISOR_LAYER_SCRATCH_VISOR_MM or 74.0, 1.0)
    v.gLayerScratchImgGain = r.RAIN_VISOR_LAYER_SCRATCH_IMG_GAIN or 1.0
    v.gLayerScratchThr = r.RAIN_VISOR_LAYER_SCRATCH_THR or 4.0
    v.gLayerScratchHaloLod = r.RAIN_VISOR_LAYER_SCRATCH_HALO_LOD or 5.0
    v.gLayerCameraSide = sim.cameraSide
    v.gLayerCameraUp = sim.cameraUp
    v.gLayerCameraLook = sim.cameraLook
    v.gLayerCameraTanFov = math.tan(math.rad(sim.cameraFOV or 60.0) * 0.5)


    v.gLayerBandOpacity = item.kind == 3 and 0.0 or r.RAIN_VISOR_LAYER_BAND_OPACITY
    v.gLayerBandExternalLight = r.RAIN_VISOR_LAYER_BAND_EXTERNAL_LIGHT and 1.0 or 0.0
    v.gLayerBandUnlitBrightness = r.RAIN_VISOR_LAYER_BAND_UNLIT_BRIGHTNESS
    v.gLayerBandAlphaMin = r.RAIN_VISOR_LAYER_BAND_ALPHA_MIN or 0.90
    v.gLayerBandSDF = r.RAIN_VISOR_LAYER_BAND_SDF == false and 0 or 1   -- BAND-SDF-1
    v.gLayerInvShotSize = vec2(1.0 / math.max(ov.w or 1, 1), 1.0 / math.max(ov.h or 1, 1))   -- LEGACY-4: shadow probe gone
    render.setCullMode(item.two and render.CullMode.None
        or (r.RAIN_VISOR_LAYER_CULL_FLIP and render.CullMode.Front
            or render.CullMode.Back))
    e.targetMesh:setVisible(true, false)
    local ok, err = pcall(render.mesh, p)
    e.targetMesh:setVisible(false, false)
    if not ok then vl.err = item.mesh .. ': ' .. tostring(err) end
    if ov.internalSource then
        if not ok then error(item.mesh .. ': source draw ' .. tostring(err)) end
        if err==false then ov.pending=true;return false end
    end
    if not ov.internalSource and item.kind == 3 then rainDynamicSceneCopyState.e1PrimaryDraw() end
    if not ov.internalSource and r.RAIN_VISOR_LAYER_E1_SURFACE_TEST and item.mesh == rainDynamicSceneCopyState.e1SurfaceTarget() then
        rainDynamicSceneCopyState.e1SurfaceDraw('slot')
    end
    if not ok or err==false then return false end
    if not ov.internalSource then item.drawViewKey=ov.viewKey end
    return true
end
-- Stage 2: capture available helmet housing only. No world pass, visor,
-- RainFX, UI, or E1 reflection can feed back into this source.
rainDynamicSceneCopyState.e1Source = {updates = 0, calls = 0}
rainDynamicSceneCopyState.e1Multi = {single=rainDynamicSceneCopyState.e1Source,slots={},frame=0}
rainDynamicSceneCopyState.e1SourceDispose = function(st)
    if not st then
        local multi=rainDynamicSceneCopyState.e1Multi
        rainDynamicSceneCopyState.e1SourceDispose(multi.single)
        for _,slot in ipairs(multi.slots) do rainDynamicSceneCopyState.e1SourceDispose(slot) end
        multi.slots={};multi.anchor=nil
        rainDynamicSceneCopyState.e1Source=multi.single
        return
    end
    for _, key in ipairs({'shot', 'positionShot', 'lightFrame', 'preview'}) do
        if st[key] then st[key]:dispose(); st[key] = nil end
    end
    st.ready = false
end
-- Geometry data pass: explicitly write metric view depth instead of
-- interpreting an engine hardware depth texture. Each mesh keeps its own UV;
-- this pass needs only position and is independent of glass texture layouts.
-- Optional reflection-only meshes retain the shaders/textures authored in KN5.
-- Missing meshes are expected while the new model is being prepared.
rainDynamicSceneCopyState.e1ReflectionActors = function()
    local st=rainDynamicSceneCopyState.nativeHousing
    if not st then return {} end
    if st.actorRoot~=visor then
        st.actorRoot=visor;st.actors={}
        if visor then
            for _,name in ipairs({'DRIVER_FACE','DRIVER_BALAKLAVA'}) do
                local ref=visor:findMeshes(name)
                if ref and #ref>0 then
                    st.actors[#st.actors+1]={mesh=name,mat='FACE',two=true,targetMesh=ref,visible=ref:isVisible(1)}
                end
            end
        end
        st.generation=(st.generation or 0)+1
    end
    return st.actors or {}
end
rainDynamicSceneCopyState.e1SourceEditor = function(name)
    local ed=rainDynamicSceneCopyState.visorLayerEditor(name)
    if ed then return ed end
    for _,actor in ipairs(rainDynamicSceneCopyState.e1ReflectionActors()) do
        if actor.mesh==name then return actor end
    end
end
-- Registered capture roots participate in engine transform/render-list updates.
-- Native mesh world transforms/render lists need participation in the engine
-- frame update. Prepare the allowlist after the helmet pose is final, then hide
-- it immediately after the offscreen capture, before main-camera rendering.
-- section 252: shadow caster cleanup, image-neutral only.
--  * the probe KN5 copy never casts (its housing meshes were already off; its other meshes were only hidden);
--  * a main-visor mesh the user hides (Visible box off) casts nothing; it gets its KN5 flag back when shown.
-- Visibility toggled inside the frame (captures, overlay sheets) is NOT used: those meshes are drawn in the shadow
-- pass. Overlay-drawn sheets are already off (visorLayerSceneHide), the four native glass meshes follow
-- native_glass_state. The status lists the remaining casters with their triangle counts (measured once per model).
rainDynamicSceneCopyState.casterAudit = {orig={},tris={}}
rainDynamicSceneCopyState.shadowCasterAudit = function()
    local st=rainDynamicSceneCopyState.casterAudit
    local frame=ac.getSim().frame
    if st.owner==visor and st.frame and frame-st.frame<30 then return end
    st.frame=frame
    if st.owner~=visor then st.owner=visor;st.orig={};st.tris={} end
    if cfg.RUNTIME.RAIN_VISOR_CASTER_CLEANUP==false or not visor then
        for _,e in ipairs(visor and MATERIAL_EDITORS or {}) do   -- give back what the cleanup turned off
            if st.offByUs and st.offByUs[e.meshName] and e.targetMesh and #e.targetMesh>0 then e.targetMesh:setShadows(true) end
        end
        st.offByUs={};st.status='Shadow casters: cleanup off';return
    end
    local off,list,total=0,{},0
    -- section 254: shell-outside trim (screws, wings) casts no shadow. Seen only on FRAME_MAIN in the mirror / F6 view;
    -- 7 meshes, ~140k of the 363k caster triangles per cascade.
    local trim=cfg.RUNTIME.RAIN_VISOR_CASTER_TRIM~=false and {SCREW_BLACK_BODY=true,SCREW_BLACK=true,SCREW_BACK_BODY=true,
        SCREW_METAL=true,WING_TOPMOST=true,WING_TOPSIDE=true,WING_04=true} or {}
    for _,e in ipairs(MATERIAL_EDITORS or {}) do
        local ref=e.targetMesh
        if ref and #ref>0 then
            local name=e.meshName
            if st.orig[name]==nil then st.orig[name]=ref:isCastingShadows(1) end
            if e.visible==false or trim[name] then
                if ref:isCastingShadows(1) then ref:setShadows(false) end
                if st.orig[name] then off=off+1 end
            elseif st.orig[name] and st.offByUs and st.offByUs[name] and not ref:isCastingShadows(1) then
                ref:setShadows(true)   -- shown again: back to the KN5 flag
            end
            st.offByUs=st.offByUs or {}
            st.offByUs[name]=(e.visible==false or trim[name]) and st.orig[name] or nil
            if e.visible~=false and not trim[name] and ref:isCastingShadows(1) then
                if st.tris[name]==nil then
                    local ok,ib=pcall(function() return ref:getIndices() end)
                    st.tris[name]=ok and ib and math.floor(((ib.size and ib:size()) or #ib)/3) or -1
                end
                total=total+math.max(st.tris[name],0)
                list[#list+1]=string.format('%s %dk',name,math.floor(math.max(st.tris[name],0)/1000+.5))
            end
        end
    end
    st.status=string.format('Shadow casters: %d mesh(es), %dk tris | %d off | %s',#list,math.floor(total/1000+.5),off,table.concat(list,', '))
end
rainDynamicSceneCopyState.nativeCaptureModel = {}
rainDynamicSceneCopyState.nativeOccluderEnsure = function()
    local models=rainDynamicSceneCopyState.nativeCaptureModel
    models.occluder=models.occluder or {}
    local st=models.occluder
    local r=cfg.RUNTIME
    if not (r.RAIN_VISOR_LAYER_NATIVE_HOUSING and r.RAIN_VISOR_LAYER_NATIVE_SHELL_SHADOW
        and visor and axisRollNode) then
        if st.root then st.root:setVisible(false,false) end
        return
    end
    if st.owner~=visor then
        if st.root then st.root:dispose() end
        st.root=axisRollNode:loadKN5({filename=r.MODEL_PATH,forceRenderableOn=true})
        if not st.root then error('Cannot load helmet shell shadow model') end
        st.all=st.root:findMeshes('*')   -- PERF-1: cached (was a scene query per call, several per frame)
        st.all:setVisible(false,false)
        st.mesh=st.root:findMeshes('FRAME_MAIN')
        st.owner=visor
    end
    st.count=st.mesh and #st.mesh or 0
    if st.count==0 then st.root:setVisible(false,false);return end
    st.root:getTransformationRaw():set(visor:getTransformationRaw())
    local ed=rainDynamicSceneCopyState.e1SourceEditor('FRAME_MAIN')
    st.mesh:setVisible(not ed or ed.visible~=false,false)
    st.mesh:setShadows(not ed or ed.visible~=false)
    st.mesh:setCullMode(render.CullMode.None)
    st.root:setVisible(true,false)
end
rainDynamicSceneCopyState.nativeCapturePrepare = function()
    local r=cfg.RUNTIME
    for kind,st in pairs(rainDynamicSceneCopyState.nativeCaptureModel) do
        if st.root then
            local enabled=r.RAIN_VISOR_LAYER_NATIVE_HOUSING and st.owner==visor
                and (kind=='source' and not r.RAIN_VISOR_OPTICS_ENABLED and r.RAIN_VISOR_LAYER_E1_SOURCE_MODE~=2
                        and (r.RAIN_VISOR_LAYER_E1_SOURCE_PREVIEW or r.RAIN_VISOR_LAYER_E1_PRIMARY)
                    or kind=='housing' and r.RAIN_VISOR_LAYER_NATIVE_SCENE_PASS
                        and r.RAIN_VISOR_SCENE_STACK and r.RAIN_VISOR_LAYER
                    or kind=='occluder' and r.RAIN_VISOR_LAYER_NATIVE_SHELL_SHADOW and (st.count or 0)>0
                    or kind=='opticsProbe' and rainDynamicSceneCopyState.cachedOptics:bakeWanted())   -- 276: fill sun shadow too
            -- 279c / 282: the probe copy's ROOT being visible through the sun-shadow pass brings the INT shadow (its meshes
            -- hidden and shadows off did not help; hiding it after onSceneReady is too late). Root hidden outside the
            -- capture (nativeCaptureUpdate shows it inside); still 'prepared' so the probe keeps running.
            local rootOnlyInCapture=kind=='opticsProbe'
            st.root:setVisible((enabled and not rootOnlyInCapture) or false,false)
            if kind~='occluder' then (st.all or st.root:findMeshes('*')):setVisible(false,false) end
            if enabled then
                st.root:getTransformationRaw():set(visor:getTransformationRaw())
                if st.captureRefs then
                    st.captureRefs:setVisible(true,false)
                    -- 279: visible from here until main.root.opaque, i.e. DURING the engine sun-shadow pass
                    if kind~='occluder' then st.captureRefs:setShadows(false) end
                end
            end
            st.prepared=enabled or false
        end
    end
end
rainDynamicSceneCopyState.nativeCaptureHide = function()
    -- GeometryShot with Main shaders can enter scene render callbacks too.
    -- Those callbacks must not hide the geometry of the capture in progress.
    if (rainDynamicSceneCopyState.nativeCaptureActive or 0)>0 then return end
    for _,st in pairs(rainDynamicSceneCopyState.nativeCaptureModel) do
        if st.root then
            (st.all or st.root:findMeshes('*')):setVisible(false,false)   -- PERF-1: cached list
            st.root:setVisible(false,false)
        end
    end
end
render.on('main.root.opaque',rainDynamicSceneCopyState.nativeCaptureHide)
render.on('mirror.track.opaque',rainDynamicSceneCopyState.nativeCaptureHide)
rainDynamicSceneCopyState.nativeCaptureRefs = function(includeActors,captureKind)
    local kind=captureKind or (includeActors and 'source' or 'housing')
    local models=rainDynamicSceneCopyState.nativeCaptureModel
    models[kind]=models[kind] or {}
    local st=models[kind]
    if not visor or not axisRollNode then return nil end
    if st.owner~=visor then
        if st.root then st.root:dispose() end
        st.root=axisRollNode:loadKN5({filename=cfg.RUNTIME.MODEL_PATH,forceRenderableOn=true})
        if not st.root then error('Cannot load registered housing capture model') end
        st.all=st.root:findMeshes('*')   -- PERF-1: cached
        st.all:setVisible(false,false)
        st.all:setShadows(false) -- copies must not affect scene shadows
        st.owner=visor;st.refs={};st.prepared=false
        rainDynamicSceneCopyState.nativeHousing.generation=
            (rainDynamicSceneCopyState.nativeHousing.generation or 0)+1
    end
    local transform=st.root:getTransformationRaw()
    local localPose=visor:getTransformationRaw()
    if not transform or not localPose then error('Registered housing capture pose unavailable') end
    transform:set(localPose)
    st.root:setVisible(true,false)
    local defs=rainDynamicSceneCopyState.visorLayerDefs().housing
    for _,actor in ipairs(rainDynamicSceneCopyState.e1ReflectionActors()) do
        defs[#defs+1]=actor
    end
    local union
    local casterCount,meshCount=0,0
    local members={}
    for _,item in ipairs(defs) do
        local ed=rainDynamicSceneCopyState.e1SourceEditor(item.mesh)
        local copy=st.refs[item.mesh]
        if not copy then
            copy=st.root:findMeshes(item.mesh)
            st.refs[item.mesh]=copy
        end
        local enabled=ed and ed.visible~=false and ed.targetMesh and #ed.targetMesh>0
            and #copy>0 and (item.mat~='FACE' or includeActors)
        -- Membership in the capture allowlist does not enable a scene draw.
        copy:setVisible(false,false)
        if enabled then
            members[#members+1]=item.mesh
            -- Preserve the KN5 shader, textures, blend/depth/cull states.
            -- Share explicit material-editor changes without rebuilding a material.
            copy:assignMaterialFrom(ed.targetMesh)
            copy:setShadows(false)   -- 279: the material copy may bring the caster flag; copies never cast
            if item.mesh=='FRAME_MAIN' then copy:setCullMode(render.CullMode.None) end
            for i=1,#copy do
                meshCount=meshCount+1
                if copy:isCastingShadows(i) then casterCount=casterCount+1 end
            end
            if item.mat~='FACE' or includeActors then
                union=union and union:append(copy) or copy:clone()
            end
        end
    end
    st.captureKey=table.concat(members,"|")
    st.casterCount,st.meshCount=casterCount,meshCount
    st.captureRefs=union
    -- Keep the root registered for transform updates, but capture ONLY the allowlist.
    return union
end
-- Scope copy visibility to the capture, including failures. Original face and
-- balaclava remain visible to the normal camera for material inspection.
rainDynamicSceneCopyState.nativeCaptureUpdate = function(shot,refs,origin,look,up,fov)
    local restore={}
    for i=1,#refs do
        local ref=refs:at(i)
        restore[#restore+1]={ref=ref,visible=refs:isVisible(i)}
    end
    rainDynamicSceneCopyState.nativeCaptureActive=(rainDynamicSceneCopyState.nativeCaptureActive or 0)+1
    local ok,res=pcall(function()
        for kind,st in pairs(rainDynamicSceneCopyState.nativeCaptureModel) do
            if kind~='occluder' and st.root and st.owner==visor then
                st.root:setVisible(true,false)
            end
        end
        for _,entry in ipairs(restore) do entry.ref:setVisible(true,false) end
        return rainDynamicSceneCopyState.captureUpdate(shot,origin,look,up,fov)
    end)
    rainDynamicSceneCopyState.nativeCaptureActive=rainDynamicSceneCopyState.nativeCaptureActive-1
    for _,entry in ipairs(restore) do entry.ref:setVisible(entry.visible,false) end
    -- End capture visibility now, before any main-camera pass can see it.
    -- Do this on pending/failed updates as well as successful captures.
    rainDynamicSceneCopyState.nativeCaptureHide()
    if not ok then error(res) end
    return res
end
rainDynamicSceneCopyState.e1SourceDepthDraw = function(st)
    st = st or rainDynamicSceneCopyState.e1Source
    st.depthCalls = (st.depthCalls or 0) + 1
    st.depthParams = st.depthParams or {}
    local restore = {}
    for _, item in ipairs(st.items) do
        local e = rainDynamicSceneCopyState.e1SourceEditor(item.mesh)
        if e and e.targetMesh then
            for i = 1, #e.targetMesh do
                restore[#restore+1] = {ref=e.targetMesh:at(i), visible=e.targetMesh:isVisible(i)}
            end
        end
    end
    local ok, err = pcall(function()
        render.setCullMode(render.CullMode.None)
        render.setDepthMode(render.DepthMode.Normal)
        render.setBlendMode(render.BlendMode.Opaque)
        for index, item in ipairs(st.items) do
            local e = rainDynamicSceneCopyState.e1SourceEditor(item.mesh)
            if item.mesh~='CAM_COVER' and e and e.visible ~= false and e.targetMesh and #e.targetMesh>0 then
                local p = st.depthParams[index] or {transform='original', async=true, values={}, shader=[[
                    float4 main(PS_IN pin) {
                        float3 viewRelative = mul(float4(pin.PosC,0),gE1CaptureView).xyz;
                        return float4(abs(viewRelative.z),gE1SurfaceId,0,1);
                    }
                ]]}
                st.depthParams[index]=p
                p.mesh=e.targetMesh
                p.values.gE1CaptureView=st.view
                p.values.gE1SurfaceId=item.mesh=='DRIVER_FACE' and 4
                    or item.mesh=='DRIVER_BALAKLAVA' and 5
                    or item.mesh=='CAM' and 6 or item.mesh=='CAM_COVER' and 7 or item.mesh=='CAM_FABRIC' and 8
                    or item.mat=='FRAME' and 1 or item.mat=='RUBBER' and 2 or 3
                e.targetMesh:setVisible(true,false)
                if render.mesh(p)==false then return false end
                e.targetMesh:setVisible(false,false)
            end
        end
    end)
    for _, entry in ipairs(restore) do entry.ref:setVisible(entry.visible,false) end
    render.setCullMode(render.CullMode.None)
    render.setDepthMode(render.DepthMode.ReadOnly)
    render.setBlendMode(render.BlendMode.BlendPremultiplied)
    if not ok then error(err) end
    st.depthPending=err==false
    return not st.depthPending
end
rainDynamicSceneCopyState.e1SourceUpdate = function(st, originOverride, qualityOverride, cameraOverride)
    st = st or rainDynamicSceneCopyState.e1Source
    local r = cfg.RUNTIME
    if not r.RAIN_VISOR_LAYER_E1_SOURCE_PREVIEW and not r.RAIN_VISOR_LAYER_E1_PRIMARY then
        if st.shot then rainDynamicSceneCopyState.e1SourceDispose(st) end
        return
    end
    st.ready = false
    local vl = rainDynamicSceneCopyState.visorLayer
    local sim = ac.getSim()
    if not vl.shader or not axisRollNode or not sim then
        st.status = 'Waiting for housing shader / helmet pose'; return
    end
    local quality=math.min(3,math.max(0,math.floor((qualityOverride or r.RAIN_VISOR_LAYER_E1_SOURCE_QUALITY)+0.5)))
    local sourceWidth=384*2^quality
    local sourceHeight=256*2^quality
    local sourceMips=9+quality
    local nativeCapture=r.RAIN_VISOR_LAYER_NATIVE_HOUSING and r.RAIN_VISOR_LAYER_E1_SOURCE_MODE~=2
    local nativeRef
    if nativeCapture then
        if not rainDynamicSceneCopyState.nativeHousingEnsure() then
            st.status=rainDynamicSceneCopyState.nativeHousingStatus;return
        end
        nativeRef=rainDynamicSceneCopyState.nativeCaptureRefs(true)
        if not nativeRef then st.status='Waiting for registered source geometry';return end
        if not rainDynamicSceneCopyState.nativeCaptureModel.source.prepared then
            st.status='Waiting for engine preparation of native source';return
        end
    end
    if st.shot and (st.width~=sourceWidth or st.nativeCapture~=nativeCapture
        or (nativeCapture and (st.captureKey~=rainDynamicSceneCopyState.nativeCaptureModel.source.captureKey
            or st.nativeGeneration~=rainDynamicSceneCopyState.nativeHousing.generation
            or st.dedicatedShadows~=r.RAIN_VISOR_LAYER_NATIVE_DEDICATED_SHADOWS))) then
        rainDynamicSceneCopyState.e1SourceDispose(st)
    end
    if not st.shot then
        st.width,st.height=sourceWidth,sourceHeight
        st.nativeCapture=nativeCapture
        st.nativeGeneration=rainDynamicSceneCopyState.nativeHousing.generation
        st.captureKey=rainDynamicSceneCopyState.nativeCaptureModel.source.captureKey
        st.dedicatedShadows=r.RAIN_VISOR_LAYER_NATIVE_DEDICATED_SHADOWS
        -- Separate item instances: capture parameters never overwrite main draw.
        st.items = rainDynamicSceneCopyState.visorLayerDefs().housing
        for _,actor in ipairs(rainDynamicSceneCopyState.e1ReflectionActors()) do
            st.items[#st.items+1]=actor
        end
        st.nativeRef=nativeRef
        st.lightFrame = ui.ExtraCanvas(vec2(512, 256), 10,
            render.AntialiasingMode.None, render.TextureFormat.R16G16B16A16.Float)
        st.preview = ui.ExtraCanvas(vec2(384, 256), 1,
            render.AntialiasingMode.None, render.TextureFormat.R16G16B16A16.Float)
        st.ov = {src = st.lightFrame, hdr = true, internalSource = true, w = sourceWidth, h = sourceHeight}
        st.shot = ac.GeometryShot(nativeCapture and nativeRef or {opaque = function()
            st.calls = st.calls + 1
            local restore = {}
            for _, item in ipairs(st.items) do
                local e = rainDynamicSceneCopyState.e1SourceEditor(item.mesh)
                if e and e.targetMesh then
                    for i = 1, #e.targetMesh do
                        restore[#restore + 1] = {ref = e.targetMesh:at(i), visible = e.targetMesh:isVisible(i)}
                    end
                end
            end
            local ok, err = pcall(function()
                render.setBlendMode(render.BlendMode.Opaque)
                render.setDepthMode(render.DepthMode.Normal)
                for _, item in ipairs(st.items) do
                    rainDynamicSceneCopyState.visorLayerDrawItem(item, st.ov)
                end
            end)
            for _, entry in ipairs(restore) do entry.ref:setVisible(entry.visible, false) end
            render.setCullMode(render.CullMode.None)
            render.setBlendMode(render.BlendMode.BlendPremultiplied)
            render.setDepthMode(render.DepthMode.ReadOnly)
            if not ok then error(err) end
        end}, vec2(sourceWidth, sourceHeight), sourceMips, true, render.AntialiasingMode.None,
            render.TextureFormat.R16G16B16A16.Float)
        st.shot:setName('E1 stage 2: helmet internal source')
        st.shot:setSky(false)
        st.shot:setParticles(false)
        st.shot:setClearColor(rgbm(0, 0, 0, 0))
        st.shot:setClippingPlanes(0.001, 1.0)
        if nativeCapture then
            st.shot:setOriginalLighting(true)
            st.shot:setShadersType(render.ShadersType.Main)
            if st.dedicatedShadows then st.shot:setAlternativeShadowsSet('dedicated') end
            st.shot:setOpaqueAlphaFix(true)
            st.shot:setTransparentPass(true) -- preserve alpha materials on optional face/balaclava
        end
        st.positionShot = ac.GeometryShot({opaque=function() rainDynamicSceneCopyState.e1SourceDepthDraw(st) end},
            vec2(sourceWidth,sourceHeight),1,true,render.AntialiasingMode.None,
            render.TextureFormat.R16G16B16A16.Float)
        st.positionShot:setName('E1 source metric depth and coverage')
        st.positionShot:setSky(false)
        st.positionShot:setParticles(false)
        st.positionShot:setClearColor(rgbm(0,0,0,0))
        st.positionShot:setClippingPlanes(0.001,1.0)
    end
    -- Main HDR is used ONLY by the shared housing ambient-light estimate;
    -- no pixels from it are copied into the source image itself.
    st.lightFrame:copyFrom('dynamic::hdr')
    if st.lightFrame:mipsUpdate() == false then error('Source lighting MIPs pending') end
    local pose = axisRollNode:getWorldTransformationRaw()
    local forward = pose:transformVector(vec3(0, 0, 1)):normalize()
    local up = pose:transformVector(vec3(0, 1, 0)):normalize()
    local origin = originOverride or (sim.cameraPosition + forward * r.RAIN_VISOR_LAYER_E1_SOURCE_OFFSET
        + up * r.RAIN_VISOR_LAYER_E1_SOURCE_HEIGHT)
    -- Rotate both camera axes together; colour and metric depth must use
    -- exactly the same pitched view. Positive pitch looks towards helmet -Y.
    local pitch=math.rad(r.RAIN_VISOR_LAYER_E1_SOURCE_PITCH)
    local look=-forward*math.cos(pitch)-up*math.sin(pitch)
    up=up*math.cos(pitch)-forward*math.sin(pitch)
    if cameraOverride then
        origin=cameraOverride.origin;look=cameraOverride.look;up=cameraOverride.up
    end
    st.look, st.up = look, up
    st.side = up:cross(st.look):normalize()
    st.tanFov = math.tan(math.rad(r.RAIN_VISOR_LAYER_E1_SOURCE_FOV) * 0.5)
    local callsBefore = st.calls
    st.ov.pending=false
    local updated
    if nativeCapture then
        updated=rainDynamicSceneCopyState.nativeCaptureUpdate(st.shot,st.nativeRef,
            origin,look,up,r.RAIN_VISOR_LAYER_E1_SOURCE_FOV)
    else
        updated=rainDynamicSceneCopyState.captureUpdate(st.shot,origin,look,up,r.RAIN_VISOR_LAYER_E1_SOURCE_FOV)
    end
    if updated == false or st.ov.pending then
        st.status='Source capture preparing';return false
    end
    if nativeCapture then st.calls=st.calls+1
    elseif st.calls == callsBefore then error('Source housing callback did not run') end
    st.view = st.shot:viewMatrix():clone()
    st.projection = st.shot:projectionMatrix():clone()
    st.origin = origin:clone()
    local depthCallsBefore = st.depthCalls or 0
    st.depthPending=false
    local depthUpdated=rainDynamicSceneCopyState.captureUpdate(st.positionShot,origin,look,up,r.RAIN_VISOR_LAYER_E1_SOURCE_FOV)
    if depthUpdated==false or st.depthPending then
        st.status='Metric depth capture preparing';return false
    end
    if (st.depthCalls or 0)==depthCallsBefore then error('Metric depth callback did not run') end
    if st.shot:mipsUpdate() == false then error('Source MIPs pending') end
    local L = r.RAIN_VISOR_LAYER_LIGHT_FLIP and -sim.lightDirection or sim.lightDirection
    local lo = r.RAIN_VISOR_LAYER_SHADOW_COS_LO
    local hi = math.max(r.RAIN_VISOR_LAYER_SHADOW_COS_HI, lo + 0.001)
    local t = math.max(0, math.min(1, (L:dot(sim.cameraLook) - lo) / (hi - lo)))
    st.opening = r.RAIN_VISOR_LAYER_HELMET_SHADOW and t * t * (3 - 2 * t) or 1
    if st.preview:updateSceneWithShader({async = true, textures = {txE1Source = st.shot,txE1MetricDepth = st.positionShot},
        values = {gE1Opening = st.opening, gE1Mode = r.RAIN_VISOR_LAYER_E1_SOURCE_MODE},
        shader = [[float4 main(PS_IN pin) {
            float4 c = txE1Source.SampleLevel(samLinearClamp, pin.Tex, 0);
            // A shared RGB divisor preserves hue in this preview. Per-channel
            // compression made strong coloured highlights converge to white.
            float3 rgb=max(c.rgb,0);
            float3 mapped = rgb / (1 + max(max(rgb.r,rgb.g),rgb.b));
            // Native lit coverage, not a global sun-direction aperture weight.
            if (gE1Mode > 0.5 && gE1Mode < 1.5) {
                float lum=dot(max(c.rgb,0)/max(c.a,0.01),float3(0.2126,0.7152,0.0722));
                mapped=(lum/(1+lum)).xxx*saturate(c.a);
            }
            if (gE1Mode>2.5) {
                float4 metric=txE1MetricDepth.SampleLevel(samLinearClamp,pin.Tex,0);
                mapped=saturate(metric.r/0.5).xxx*metric.a;
            }
            return float4(mapped, 1);
        }]]}) == false then error('Source preview shader pending') end
    local lc = sim.lightColor
    st.sunLum = 0.2126 * lc.r + 0.7152 * lc.g + 0.0722 * lc.b
    st.updates = st.updates + 1
    st.ready = true
    st.status = 'Capture API succeeded; evaluate the preview in game'
end
-- Each slot owns its view/depth/colour. Publish only the selected completed
-- slot to the existing primary and resolve paths, never mix different frames.
-- Reflect the current eye and both camera axes about a representative visor
-- plane. BVH intersection remains exact; only native colour capture changes.
rainDynamicSceneCopyState.e1ReflectionCamera = function()
    local pose=axisRollNode and axisRollNode:getWorldTransformationRaw()
    if not pose then return nil end
    local r=cfg.RUNTIME;local sim=ac.getSim()
    local pitch=math.rad(r.RAIN_VISOR_LAYER_E1_REFLECTION_PLANE_PITCH)
    local yaw=math.rad(r.RAIN_VISOR_LAYER_E1_REFLECTION_PLANE_YAW)
    local normal=pose:transformVector(vec3(math.sin(yaw)*math.cos(pitch),
        -math.sin(pitch),math.cos(yaw)*math.cos(pitch))):normalize()
    local point=pose:transformPoint(vec3(0,0,r.RAIN_VISOR_LAYER_E1_REFLECTION_PLANE_Z))
    local function reflect(v) return v-normal*(2*v:dot(normal)) end
    return {origin=point+reflect(sim.cameraPosition-point),
        look=reflect(sim.cameraLook):normalize(),up=reflect(sim.cameraUp):normalize()}
end
rainDynamicSceneCopyState.e1MultiUpdate = function()
    local multi=rainDynamicSceneCopyState.e1Multi
    local r=cfg.RUNTIME
    if r.RAIN_VISOR_OPTICS_ENABLED then
        if multi.single.shot or #multi.slots>0 then rainDynamicSceneCopyState.e1SourceDispose() end
        rainDynamicSceneCopyState.e1Source.ready=false
        return
    end
    if r.RAIN_VISOR_LAYER_E1_REFLECTION_CAMERA then
        for _,slot in ipairs(multi.slots) do rainDynamicSceneCopyState.e1SourceDispose(slot) end
        multi.slots={}
        rainDynamicSceneCopyState.e1Source=multi.single
        multi.single.ready=false
        local camera=rainDynamicSceneCopyState.e1ReflectionCamera()
        if not camera then multi.single.status='Reflection camera waiting for helmet pose';return end
        rainDynamicSceneCopyState.e1SourceUpdate(multi.single,camera.origin,
            r.RAIN_VISOR_LAYER_E1_SOURCE_QUALITY,camera)
        return
    end
    if not r.RAIN_VISOR_LAYER_E1_MULTIVIEW
        or not (r.RAIN_VISOR_LAYER_E1_SOURCE_PREVIEW or r.RAIN_VISOR_LAYER_E1_PRIMARY) then
        for _,slot in ipairs(multi.slots) do rainDynamicSceneCopyState.e1SourceDispose(slot) end
        multi.slots={};multi.anchor=nil
        rainDynamicSceneCopyState.e1Source=multi.single
        rainDynamicSceneCopyState.e1SourceUpdate(multi.single)
        return
    end
    local pose=axisRollNode and axisRollNode:getWorldTransformationRaw()
    if not pose then
        rainDynamicSceneCopyState.e1Source.ready=false
        rainDynamicSceneCopyState.e1Source.status='Multiview waiting for helmet pose';return
    end
    if multi.owner~=visor then multi.anchor=nil;multi.owner=visor end
    if r.RAIN_VISOR_LAYER_NATIVE_HOUSING and r.RAIN_VISOR_LAYER_E1_SOURCE_MODE~=2 then
        rainDynamicSceneCopyState.nativeHousingEnsure()
        rainDynamicSceneCopyState.nativeCaptureRefs(true)
        if not rainDynamicSceneCopyState.nativeCaptureModel.source.prepared then
            rainDynamicSceneCopyState.e1Source.ready=false
            rainDynamicSceneCopyState.e1Source.status='Waiting for engine preparation before source anchor';return
        end
    end
    if not multi.anchor then
        if r.RAIN_VISOR_LAYER_E1_ANCHOR_SAVED then
            multi.anchor=vec3(r.RAIN_VISOR_LAYER_E1_ANCHOR_X,r.RAIN_VISOR_LAYER_E1_ANCHOR_Y,r.RAIN_VISOR_LAYER_E1_ANCHOR_Z)
        else
            multi.anchor=pose:inverse():transformPoint(ac.getSim().cameraPosition)
            r.RAIN_VISOR_LAYER_E1_ANCHOR_X=multi.anchor.x
            r.RAIN_VISOR_LAYER_E1_ANCHOR_Y=multi.anchor.y
            r.RAIN_VISOR_LAYER_E1_ANCHOR_Z=multi.anchor.z
            r.RAIN_VISOR_LAYER_E1_ANCHOR_SAVED=true
            if rainDynamicSceneCopyState.materialSettings then rainDynamicSceneCopyState.materialSettings:markDirty() end
        end
    end
    if multi.single.shot then rainDynamicSceneCopyState.e1SourceDispose(multi.single) end
    multi.pending=multi.pending or {updates=0,calls=0,ready=false,status='Multiview capture in progress'}
    rainDynamicSceneCopyState.e1Source=multi.pending
    multi.frame=multi.frame+1
    for i=1,3 do
        local slot=multi.slots[i] or {updates=0,calls=0}
        multi.slots[i]=slot;slot.ready=false
        local lateral=(i==2 and -1 or i==3 and 1 or 0)*r.RAIN_VISOR_LAYER_E1_SOURCE_SPACING
        local origin=pose:transformPoint(multi.anchor+vec3(lateral,r.RAIN_VISOR_LAYER_E1_SOURCE_HEIGHT,r.RAIN_VISOR_LAYER_E1_SOURCE_OFFSET))
        local quality=i==1 and r.RAIN_VISOR_LAYER_E1_SOURCE_QUALITY or r.RAIN_VISOR_LAYER_E1_SIDE_QUALITY
        local ok,err=pcall(rainDynamicSceneCopyState.e1SourceUpdate,slot,origin,quality)
        if not ok then
            rainDynamicSceneCopyState.e1SourceDispose(slot)
            slot.status='Slot capture error: '..tostring(err)
        end
        slot.frame=multi.frame
    end
    local selected=math.max(0,math.min(2,math.floor(r.RAIN_VISOR_LAYER_E1_SOURCE_SLOT+0.5)))+1
    rainDynamicSceneCopyState.e1Source=multi.slots[selected]
end
render.onSceneReady(function()
    local ok, err = pcall(rainDynamicSceneCopyState.e1MultiUpdate)
    rainDynamicSceneCopyState.nativeCaptureHide()
    if not ok then
        rainDynamicSceneCopyState.e1Source.ready = false
        rainDynamicSceneCopyState.e1Source.status = 'Source error: ' .. tostring(err)
        -- Dispose partial allocations; the next frame can retry cleanly.
        rainDynamicSceneCopyState.e1SourceDispose()
    end
end)
rainDynamicSceneCopyState.e1SourceUI = function()
    local r = cfg.RUNTIME
    local st = rainDynamicSceneCopyState.e1Source
    ui.separator()
    ui.text('E1 stage 2: internal source preview (no reflection)')
    if ui.checkbox('BVH reflected camera colour experiment',r.RAIN_VISOR_LAYER_E1_REFLECTION_CAMERA) then
        r.RAIN_VISOR_LAYER_E1_REFLECTION_CAMERA=not r.RAIN_VISOR_LAYER_E1_REFLECTION_CAMERA
        rainDynamicSceneCopyState.e1SourceDispose()
        if rainDynamicSceneCopyState.materialSettings then rainDynamicSceneCopyState.materialSettings:markDirty() end
    end
    if r.RAIN_VISOR_LAYER_E1_REFLECTION_CAMERA then
        for _,setting in ipairs({
            {'Reflection plane local Z','RAIN_VISOR_LAYER_E1_REFLECTION_PLANE_Z',-0.10,0.30,'%.3f m'},
            {'Reflection plane pitch','RAIN_VISOR_LAYER_E1_REFLECTION_PLANE_PITCH',-45,45,'%.1f deg'},
            {'Reflection plane yaw','RAIN_VISOR_LAYER_E1_REFLECTION_PLANE_YAW',-60,60,'%.1f deg'},
        }) do
            local v,changed=ui.slider(setting[1],r[setting[2]],setting[3],setting[4],setting[5])
            if changed then
                r[setting[2]]=v
                if rainDynamicSceneCopyState.materialSettings then rainDynamicSceneCopyState.materialSettings:markDirty() end
            end
        end
        ui.textWrapped('Single native capture from reflected current eye; BVH hits unchanged. Source FOV/quality apply; anchor, offset, height, pitch and multiview are bypassed. Tune the representative visor plane; curved edges remain approximate.')
    end
    if not r.RAIN_VISOR_LAYER_E1_REFLECTION_CAMERA and ui.checkbox('E1 multiview experiment (manual selection)',r.RAIN_VISOR_LAYER_E1_MULTIVIEW) then
        r.RAIN_VISOR_LAYER_E1_MULTIVIEW=not r.RAIN_VISOR_LAYER_E1_MULTIVIEW
        rainDynamicSceneCopyState.e1SourceDispose()
    end
    if r.RAIN_VISOR_LAYER_E1_MULTIVIEW and not r.RAIN_VISOR_LAYER_E1_REFLECTION_CAMERA then
        for _,setting in ipairs({
            {'Source slot: 0 centre / 1 left / 2 right','RAIN_VISOR_LAYER_E1_SOURCE_SLOT',0,2,'%.0f'},
            {'Lateral source spacing','RAIN_VISOR_LAYER_E1_SOURCE_SPACING',0,0.100,'%.3f m'},
            {'Side source quality','RAIN_VISOR_LAYER_E1_SIDE_QUALITY',0,3,'%.0f'},
        }) do
            local v,changed=ui.slider(setting[1],r[setting[2]],setting[3],setting[4],setting[5])
            if changed then r[setting[2]]=setting[2]=='RAIN_VISOR_LAYER_E1_SOURCE_SPACING' and v or math.floor(v+0.5) end
        end
        if ui.button('Reset source anchor from current eye') then
            rainDynamicSceneCopyState.e1Multi.anchor=nil;r.RAIN_VISOR_LAYER_E1_ANCHOR_SAVED=false
        end
        ui.textWrapped('Three current-frame sources; selected slot drives preview and reflection. Anchor follows helmet, not eye translation.')
        for i,slot in ipairs(rainDynamicSceneCopyState.e1Multi.slots) do
            ui.text(string.format('%s: frame %d / %s / %dx%d',
                ({'Centre','Left','Right'})[i],slot.frame or 0,slot.ready and 'ready' or 'unavailable',slot.width or 0,slot.height or 0))
            if not slot.ready then ui.textWrapped(slot.status or 'Waiting') end
        end
    end
    if ui.checkbox('E1 internal source preview', r.RAIN_VISOR_LAYER_E1_SOURCE_PREVIEW) then
        r.RAIN_VISOR_LAYER_E1_SOURCE_PREVIEW = not r.RAIN_VISOR_LAYER_E1_SOURCE_PREVIEW
        if not r.RAIN_VISOR_LAYER_E1_SOURCE_PREVIEW and not r.RAIN_VISOR_LAYER_E1_PRIMARY then rainDynamicSceneCopyState.e1SourceDispose() end
    end
    if not r.RAIN_VISOR_LAYER_E1_SOURCE_PREVIEW then return end
    for _, setting in ipairs({
        {'Source mode: 0 lit / 1 lit luminance / 2 checker / 3 metric depth', 'RAIN_VISOR_LAYER_E1_SOURCE_MODE', 0, 3, '%.0f'},
        {'Source origin offset toward opening', 'RAIN_VISOR_LAYER_E1_SOURCE_OFFSET', -0.05, 0.15, '%.3f m'},
        {'Source height above eye', 'RAIN_VISOR_LAYER_E1_SOURCE_HEIGHT', -0.060, 0.060, '%.3f m'},
        {'Source pitch (positive looks down)', 'RAIN_VISOR_LAYER_E1_SOURCE_PITCH', -30, 30, '%.1f deg'},
        {'Source field of view', 'RAIN_VISOR_LAYER_E1_SOURCE_FOV', 60, 150, '%.0f deg'},
        {'Source quality: 0=384 / 1=768 / 2=1536 / 3=3072', 'RAIN_VISOR_LAYER_E1_SOURCE_QUALITY', 0, 3, '%.0f'},
        {'E1 source directional light weight', 'RAIN_VISOR_LAYER_E1_SOURCE_SUN_WEIGHT', 0, 1, '%.2f'},
    }) do
        local bypassed=r.RAIN_VISOR_LAYER_E1_REFLECTION_CAMERA and
            (setting[2]=='RAIN_VISOR_LAYER_E1_SOURCE_OFFSET' or setting[2]=='RAIN_VISOR_LAYER_E1_SOURCE_HEIGHT'
                or setting[2]=='RAIN_VISOR_LAYER_E1_SOURCE_PITCH')
        if not bypassed then
            local v, changed = ui.slider(setting[1], r[setting[2]], setting[3], setting[4], setting[5])
            if changed then
                r[setting[2]] = (setting[2] == 'RAIN_VISOR_LAYER_E1_SOURCE_MODE'
                    or setting[2] == 'RAIN_VISOR_LAYER_E1_SOURCE_QUALITY') and math.floor(v + 0.5) or v
                if rainDynamicSceneCopyState.materialSettings then rainDynamicSceneCopyState.materialSettings:markDirty() end
            end
        end
    end
    ui.text('Updates / housing callbacks: ' .. st.updates .. ' / ' .. st.calls)
    if st.width then ui.text(string.format('Source capture: %d x %d',st.width,st.height)) end
    ui.textWrapped(st.status or 'Waiting for capture')
    if st.ready then
        ui.text(string.format('Legacy opening weight %.3f (unused) / directional HDR luminance %.5f', st.opening or 0, st.sunLum or 0))
        ui.image(st.preview, vec2(384, 256))
    end
    ui.text(string.format('Optional reflection actors: %d / 2 (DRIVER_FACE, DRIVER_BALAKLAVA)',
        #rainDynamicSceneCopyState.e1ReflectionActors()))
    ui.textWrapped('Housing/liner plus optional face/balaclava; no cockpit source. '
        .. 'Mode 1 displays native lit luminance, including local lights; it is not geometric aperture visibility. '
        .. 'Lit preview preserves RGB ratios; source retains HDR. Glass is unchanged.')
    if r.RAIN_VISOR_LAYER_NATIVE_HOUSING then
        ui.textWrapped('Lit source: native engine materials, original lighting, '
            ..(r.RAIN_VISOR_LAYER_NATIVE_DEDICATED_SHADOWS and 'dedicated shadows' or 'shared scene shadows')
            ..'. Legacy opening weight is diagnostic only; no legacy shadow probe.')
    else
        ui.textWrapped('Legacy custom source: main-camera shadow probe disabled for this capture view.')
    end
end
-- Stage 3 directional internal-source prototype. Real mesh normal/view
-- selects the source direction; no screen UV offset or camera-HDR image.
-- Source-depth parallax intersects housing and optional face/balaclava within the finite capture.
-- Missing/occluded source layers and the INT/EXT ghost remain future work.
rainDynamicSceneCopyState.e1Primary = {attempts = 0}
rainDynamicSceneCopyState.e1PrimaryDraw = function(capture)
    local r = cfg.RUNTIME
    if r.RAIN_VISOR_OPTICS_ENABLED then return end
    local source = rainDynamicSceneCopyState.e1Source
    local st = rainDynamicSceneCopyState.e1Primary
    if st.resolving and not capture then return end
    if not r.RAIN_VISOR_LAYER_E1_PRIMARY then return end
    if r.RAIN_VISOR_LAYER_E1_GEOMETRY_TRACE then
        rainDynamicSceneCopyState.e1GeometryDraw()
        return
    end
    if not source.ready or not source.shot then return end
    if not capture and r.RAIN_VISOR_LAYER_E1_PRIMARY_MODE==0
        and r.RAIN_VISOR_LAYER_E1_SOURCE_MODE==0 and r.RAIN_VISOR_LAYER_E1_PRIMARY_RESOLVE_BLUR>0 then
        rainDynamicSceneCopyState.e1PrimaryResolveDraw()
        return
    end
    if r.RAIN_VISOR_LAYER_E1_SOURCE_MODE == 2 and r.RAIN_VISOR_LAYER_E1_PRIMARY_MODE == 0 then
        st.status = 'Material checker source: final radiance output blocked; use mode 3'
        return
    end
    local e = rainDynamicSceneCopyState.visorLayerEditor('GLASS_INT_FX')
    if not e or not e.targetMesh or #e.targetMesh == 0 or e.visible == false then return end
    st.params = st.params or {transform = 'original', async = true,
        textures = {}, values = {}, shader = [[
        float2 e1Project(float3 p, out float w) {
            float4 h = mul(float4(p,1),gE1Projection);
            w = h.w;
            float2 xy = h.xy / max(h.w,1e-5);
            return float2(xy.x*0.5+0.5,0.5-xy.y*0.5);
        }
        float e1Edge(float2 uv,float w) {
            float e = min(min(uv.x,1-uv.x),min(uv.y,1-uv.y));
            return smoothstep(0,0.025,e)*smoothstep(0,0.003,w);
        }
        bool e1ClipPlane(float a,float b,inout float lo,inout float hi) {
            if (abs(b)<1e-7) return a>=0;
            float t=-a/b;
            if (b>0) lo=max(lo,t);else hi=min(hi,t);
            return hi>=lo;
        }
        bool e1ClipRay(float3 p,float3 r,out float lo,out float hi) {
            lo=0.001;hi=gE1TraceRange;
            float4 a=mul(float4(p,1),gE1Projection);
            float4 b=mul(float4(r,0),gE1Projection);
            // Clip in homogeneous space before marching. Use a screen margin
            // and positive w only; metric depth has no hardware Z convention.
            bool valid=e1ClipPlane(a.w-0.003,b.w,lo,hi);
            valid=valid && e1ClipPlane(0.98*a.w+a.x,0.98*b.w+b.x,lo,hi);
            valid=valid && e1ClipPlane(0.98*a.w-a.x,0.98*b.w-b.x,lo,hi);
            valid=valid && e1ClipPlane(0.98*a.w+a.y,0.98*b.w+b.y,lo,hi);
            valid=valid && e1ClipPlane(0.98*a.w-a.y,0.98*b.w-b.y,lo,hi);
            return valid && hi>lo;
        }
        float4 e1Metric(float2 uv) {
            float4 nearestMetric=txE1Depth.SampleLevel(samPointClamp,saturate(uv),0);
            float4 smoothMetric=txE1Depth.SampleLevel(samLinearClamp,saturate(uv),0);
            // Interpolate continuous surfaces, but never fill empty coverage or
            // blend across a large depth jump into a fictitious reflector.
            float tolerance=max(0.002,nearestMetric.r*0.01);
            return nearestMetric.a>=0.5 && smoothMetric.a>0.999
                && abs(smoothMetric.g-nearestMetric.g)<0.001
                && abs(smoothMetric.r-nearestMetric.r)<tolerance ? smoothMetric : nearestMetric;
        }
        float4 main(PS_IN pin) {
            float3 V = normalize(-pin.PosC);
            float3 N = normalize(pin.NormalW);
            if (dot(N,V)<0) N=-N;
            float3 R = reflect(-V,N);
            float3 rv = mul(float4(R,0),gE1View).xyz;
            float w;
            float2 uv = e1Project(rv,w);
            float hit = 1;
            bool entered=false,sawGeometry=false;
            if (gE1Parallax>0.5) {
                // Translate between camera-relative origins first, then use
                // only the capture view rotation. No assumption about the
                // engine's absolute-world view translation or hardware Z.
                float3 pv = mul(float4(pin.PosC+gE1EyeToSource,0),gE1View).xyz;
                hit=0;
                float rayLo,rayHi;
                bool inFrustum=e1ClipRay(pv,rv,rayLo,rayHi);
                uint depthWidth,depthHeight;
                txE1Depth.GetDimensions(depthWidth,depthHeight);
                float startW,endW;
                float2 startUV=e1Project(pv+rv*rayLo,startW);
                float2 endUV=e1Project(pv+rv*rayHi,endW);
                float projectedPixels=length((endUV-startUV)*float2(depthWidth,depthHeight));
                int steps=(int)clamp(ceil(projectedPixels/2)+1,2,clamp(gE1TraceSamples,32,512));
                float invStartW=rcp(max(startW,1e-5)),invEndW=rcp(max(endW,1e-5));
                float previousT=rayLo,previousGap=0;
                float previousSurface=0;
                bool previousValid=false;
                [loop] for (int j=0;j<steps && inFrustum;j++) {
                    // Uniform projected steps, with perspective-correct ray t.
                    // Uniform metre steps undersample nearby stretched surfaces.
                    float s=j/(float)(steps-1);
                    float t=lerp(rayLo*invStartW,rayHi*invEndW,s)
                        /lerp(invStartW,invEndW,s);
                    float3 rayPoint=pv+rv*t;
                    float2 candidate=e1Project(rayPoint,w);
                    if (e1Edge(candidate,w)<=0) { previousValid=false;continue; }
                    entered=true;
                    float4 metric=e1Metric(candidate);
                    if (metric.a<0.5) { previousValid=false;continue; }
                    sawGeometry=true;
                    float gap=metric.r-abs(rayPoint.z);
                    // Direct near-surface samples need no invented bracket.
                    if (abs(gap)<0.00025) {uv=candidate;hit=1;break;}
                    if (previousValid && abs(metric.g-previousSurface)<0.001 && gap*previousGap<=0) {
                        // Both front-to-back and back-to-front intersections
                        // are legitimate for these two-sided source surfaces.
                        float lo=previousT,hi=t,loGap=previousGap;
                        bool validBracket=true;
                        [unroll] for (int k=0;k<8;k++) {
                            float mid=(lo+hi)*0.5;
                            float3 mp=pv+rv*mid;
                            float mw;
                            float2 mu=e1Project(mp,mw);
                            float4 md=e1Metric(mu);
                            if (e1Edge(mu,mw)<=0 || md.a<0.5
                                || abs(md.g-metric.g)>0.001) {validBracket=false;break;}
                            float mg=md.r-abs(mp.z);
                            if (mg*loGap>0) {lo=mid;loGap=mg;}else hi=mid;
                        }
                        float3 hp=pv+rv*((lo+hi)*0.5);
                        candidate=e1Project(hp,w);
                        float4 hd=e1Metric(candidate);
                        float residual=abs(hd.r-abs(hp.z));
                        if (validBracket && hd.a>=0.5 && abs(hd.g-metric.g)<0.001
                            && residual<0.002 && e1Edge(candidate,w)>0) {
                            uv=candidate;hit=1;break;
                        }
                    }
                    previousT=t;previousGap=gap;previousValid=true;
                    previousSurface=metric.g;
                }
            }
            if (gE1Mode>5.5) {
                float3 traceColor=gE1Parallax<0.5 ? float3(0,1,1)
                    : hit>0.5 ? float3(0,1,0)
                    : !entered ? float3(1,0,0)
                    : !sawGeometry ? float3(0,0,1) : float3(1,0.5,0);
                return float4(traceColor*0.7,0.7);
            }
            float fade=e1Edge(uv,w)*hit;
            // Respect the projected pixel footprint when the reflected source
            // is compressed or stretched; manual roughness MIP remains a floor.
            uint sourceWidth,sourceHeight,sourceMips;
            txE1Source.GetDimensions(0,sourceWidth,sourceHeight,sourceMips);
            float2 dx=ddx(uv)*float2(sourceWidth,sourceHeight),dy=ddy(uv)*float2(sourceWidth,sourceHeight);
            float footprintMip=max(0,0.5*log2(max(max(dot(dx,dx),dot(dy,dy)),1)));
            float lod=gE1Checker>0.5 ? 0 : max(gE1Mip,min(footprintMip,5));
            float4 sample=txE1Source.SampleLevel(samLinearClamp,saturate(uv),lod);
            float coverage=fade*smoothstep(0.01,0.2,sample.a);
            float3 image=max(sample.rgb,0)/max(sample.a,0.01);
            float4 avg=txE1Source.SampleLevel(samLinearClamp,float2(0.5,0.5),sourceMips-1);
            float3 meanColor=max(avg.rgb,0)/max(avg.a,0.001);
            float meanLum=dot(meanColor,float3(0.2126,0.7152,0.0722));
            float lum=dot(image,float3(0.2126,0.7152,0.0722));
            float q=lum/max(meanLum,gE1MeanFloor);
            float gateWidth=max(max(gE1Knee,0.001),fwidth(q));
            float gate=smoothstep(gE1Threshold,gE1Threshold+gateWidth,q);
            float c=1-saturate(dot(N,V));
            float fresnel=0.05135+0.94865*c*c*c*c*c;
            if (gE1Mode>0.5) {
                // Diagnostics are drawn before exposure/tonemapping. Unit LDR
                // values disappear in a bright HDR scene; use scene energy.
                float3 sceneMean=max(txE1DebugLight.SampleLevel(samLinearClamp,float2(0.5,0.5),9).rgb,0);
                float debugScale=max(1,dot(sceneMean,float3(0.2126,0.7152,0.0722)));
                float3 debugColor=gE1Mode<1.5 ? float3(0,1,0)
                    : gE1Mode<2.5 ? fresnel.xxx
                    : gE1Mode<3.5 ? image/(1+image)
                    : gE1Mode<4.5 ? gate.xxx : float3(saturate(uv),0);
                debugColor*=debugScale;
                if(gE1Mode>2.5 && gE1Mode<3.5 && gE1Checker<0.5) debugColor=image;
                return float4(debugColor*coverage,coverage);
            }
            // Resolve alpha carries reflector distance, not source coverage.
            return float4(image*coverage*gate*fresnel*max(gE1Gain,0),gE1Resolve>0.5 ? length(pin.PosC) : 0);
        }]]}
    local p = st.params
    p.mesh = e.targetMesh
    p.textures.txE1Source = source.shot
    p.textures.txE1Depth = source.positionShot
    p.textures.txE1DebugLight = source.lightFrame
    local v = p.values
    v.gE1View = source.view
    v.gE1Projection = source.projection
    v.gE1EyeToSource = ac.getSim().cameraPosition - source.origin
    v.gE1Parallax = r.RAIN_VISOR_LAYER_E1_PRIMARY_PARALLAX and 1.0 or 0.0
    v.gE1TraceRange = r.RAIN_VISOR_LAYER_E1_PRIMARY_TRACE_RANGE
    v.gE1TraceSamples = r.RAIN_VISOR_LAYER_E1_PRIMARY_TRACE_SAMPLES
    v.gE1Mode = r.RAIN_VISOR_LAYER_E1_PRIMARY_MODE
    v.gE1Gain = r.RAIN_VISOR_LAYER_E1_PRIMARY_GAIN
    v.gE1Mip = r.RAIN_VISOR_LAYER_E1_SOURCE_MODE == 2 and 0.0 or r.RAIN_VISOR_LAYER_E1_PRIMARY_MIP
    v.gE1Checker = r.RAIN_VISOR_LAYER_E1_SOURCE_MODE == 2 and 1.0 or 0.0
    v.gE1Threshold = r.RAIN_VISOR_LAYER_E1_PRIMARY_THRESHOLD
    v.gE1Knee = r.RAIN_VISOR_LAYER_E1_PRIMARY_KNEE
    v.gE1MeanFloor = r.RAIN_VISOR_LAYER_E1_PRIMARY_MEAN_FLOOR
    v.gE1Resolve = capture and 1.0 or 0.0
    local wasVisible = {}
    for i = 1, #e.targetMesh do wasVisible[i] = e.targetMesh:isVisible(i) end
    render.setCullMode(render.CullMode.None)
    render.setDepthMode(capture and render.DepthMode.Normal or render.DepthMode.ReadOnly)
    render.setBlendMode(capture and render.BlendMode.Opaque or render.BlendMode.BlendPremultiplied)
    st.attempts = st.attempts + 1
    local ok, result = pcall(function()
        e.targetMesh:setVisible(true,false)
        return render.mesh(p)
    end)
    for i = 1, #e.targetMesh do e.targetMesh:at(i):setVisible(wasVisible[i],false) end
    render.setCullMode(render.CullMode.None)
    render.setDepthMode(render.DepthMode.ReadOnly)
    render.setBlendMode(render.BlendMode.BlendPremultiplied)
    st.status = ok and ('Draw API: '..tostring(result)..'; verify visually') or ('Draw error: '..tostring(result))
    if capture then
        if not ok then error(st.status) end
        st.capturePending=result==false
        if st.capturePending then return false end
    end
end
-- Trace once into an HDR reflection buffer; filter AFTER hit selection so small
-- hit/miss gaps and fine colour aliasing are treated for every source material.
-- No previous frame or material-specific image is accumulated here.
rainDynamicSceneCopyState.e1PrimaryResolve = {ready=false}
rainDynamicSceneCopyState.e1PrimaryResolveDispose = function()
    local st=rainDynamicSceneCopyState.e1PrimaryResolve
    if st.shot then st.shot:dispose();st.shot=nil end
    st.ready=false
end
rainDynamicSceneCopyState.e1PrimaryResolveUpdate = function()
    if cfg.RUNTIME.RAIN_VISOR_OPTICS_ENABLED then rainDynamicSceneCopyState.e1PrimaryResolveDispose();return end
    local r=cfg.RUNTIME
    local st=rainDynamicSceneCopyState.e1PrimaryResolve
    st.ready=false
    if not (r.RAIN_VISOR_LAYER_E1_PRIMARY and r.RAIN_VISOR_LAYER_E1_PRIMARY_MODE==0
        and r.RAIN_VISOR_LAYER_E1_SOURCE_MODE==0 and r.RAIN_VISOR_LAYER_E1_PRIMARY_RESOLVE_BLUR>0
        and not r.RAIN_VISOR_LAYER_E1_GEOMETRY_TRACE) then
        rainDynamicSceneCopyState.e1PrimaryResolveDispose();return
    end
    if not rainDynamicSceneCopyState.e1Source.ready then return end
    local sim=ac.getSim()
    local scale=math.max(0.5,math.min(1,r.RAIN_VISOR_LAYER_E1_PRIMARY_RESOLVE_SCALE))
    local w=math.max(64,math.floor((rainDynamicSceneCopyState.mainTargetWidth or sim.windowWidth or 1280)*scale))
    local h=math.max(64,math.floor((rainDynamicSceneCopyState.mainTargetHeight or sim.windowHeight or 720)*scale))
    if st.shot and (st.w~=w or st.h~=h) then rainDynamicSceneCopyState.e1PrimaryResolveDispose() end
    if not st.shot then
        st.w,st.h=w,h
        st.shot=ac.GeometryShot({opaque=function() rainDynamicSceneCopyState.e1PrimaryDraw(true) end},
            vec2(w,h),1,true,render.AntialiasingMode.None,render.TextureFormat.R16G16B16A16.Float)
        st.shot:setName('E1 current-frame primary reflection resolve')
        st.shot:setSky(false);st.shot:setParticles(false)
        st.shot:setClearColor(rgbm(0,0,0,0))
    end
    st.shot:setClippingPlanes(math.max(sim.cameraClipNear or 0.001,0.001),sim.cameraClipFar or 1000)
    rainDynamicSceneCopyState.e1Primary.resolving=true
    rainDynamicSceneCopyState.e1Primary.capturePending=false
    local ok,res=pcall(function()
        return rainDynamicSceneCopyState.captureUpdate(st.shot,sim.cameraPosition,sim.cameraLook,sim.cameraUp,sim.cameraFOV)
    end)
    rainDynamicSceneCopyState.e1Primary.resolving=false
    if not ok then error(res) end
    if res==false or rainDynamicSceneCopyState.e1Primary.capturePending then return false end
    st.view=st.shot:viewMatrix():clone();st.projection=st.shot:projectionMatrix():clone()
    st.eye=sim.cameraPosition:clone()
    st.ready=true
end
rainDynamicSceneCopyState.e1PrimaryResolveDraw = function()
    local st=rainDynamicSceneCopyState.e1PrimaryResolve
    if not st.ready then return end
    local ed=rainDynamicSceneCopyState.visorLayerEditor('GLASS_INT_FX')
    if not ed or ed.visible==false or not ed.targetMesh or #ed.targetMesh==0 then return end
    st.params=st.params or {transform='original',async=true,textures={},values={},shader=[[
        float4 main(PS_IN pin) {
            float3 p=mul(float4(pin.PosC+gResolveEyeDelta,0),gResolveView).xyz;
            float4 clipPos=mul(float4(p,1),gResolveProjection);
            float2 uv=float2(clipPos.x/clipPos.w*0.5+0.5,0.5-clipPos.y/clipPos.w*0.5);
            float reflectorDistance=length(pin.PosC+gResolveEyeDelta);
            float capturedDistance=txResolve.SampleLevel(samPointClamp,uv,0).a;
            // A read-only main draw must not add the nearest reflection again
            // on an overlapping rear INT surface.
            float distanceTolerance=max(0.002,2*fwidth(reflectorDistance)/gResolveScale);
            if (capturedDistance<=0 || abs(capturedDistance-reflectorDistance)>distanceTolerance)
                return float4(0,0,0,0);
            float2 radius=gResolveRadius/gResolveSize;
            float4 sum=txResolve.SampleLevel(samLinearClamp,uv,0)*4;
            sum+=txResolve.SampleLevel(samLinearClamp,uv+float2(radius.x,0),0)*2;
            sum+=txResolve.SampleLevel(samLinearClamp,uv-float2(radius.x,0),0)*2;
            sum+=txResolve.SampleLevel(samLinearClamp,uv+float2(0,radius.y),0)*2;
            sum+=txResolve.SampleLevel(samLinearClamp,uv-float2(0,radius.y),0)*2;
            sum+=txResolve.SampleLevel(samLinearClamp,uv+radius,0);
            sum+=txResolve.SampleLevel(samLinearClamp,uv-radius,0);
            sum+=txResolve.SampleLevel(samLinearClamp,uv+float2(radius.x,-radius.y),0);
            sum+=txResolve.SampleLevel(samLinearClamp,uv+float2(-radius.x,radius.y),0);
            // Filter premultiplied radiance directly; do not divide by coverage
            // and amplify bright values at empty hit boundaries.
            return float4(max(sum.rgb/16,0),0);
        }]]}
    local p=st.params
    p.mesh=ed.targetMesh;p.textures.txResolve=st.shot
    p.values.gResolveView=st.view;p.values.gResolveProjection=st.projection
    p.values.gResolveEyeDelta=ac.getSim().cameraPosition-st.eye
    p.values.gResolveSize=vec2(st.w,st.h)
    p.values.gResolveRadius=cfg.RUNTIME.RAIN_VISOR_LAYER_E1_PRIMARY_RESOLVE_BLUR
    p.values.gResolveScale=cfg.RUNTIME.RAIN_VISOR_LAYER_E1_PRIMARY_RESOLVE_SCALE
    local visible={}
    for i=1,#ed.targetMesh do visible[i]=ed.targetMesh:isVisible(i) end
    render.setCullMode(render.CullMode.None)
    render.setDepthMode(render.DepthMode.ReadOnly)
    render.setBlendMode(render.BlendMode.BlendPremultiplied)
    local ok,res=pcall(function() ed.targetMesh:setVisible(true,false);return render.mesh(p) end)
    for i=1,#ed.targetMesh do ed.targetMesh:at(i):setVisible(visible[i],false) end
    if not ok or res==false then rainDynamicSceneCopyState.e1Primary.status='Resolve draw error: '..tostring(res) end
end
render.onSceneReady(function()
    local ok,err=pcall(rainDynamicSceneCopyState.e1PrimaryResolveUpdate)
    if not ok then
        rainDynamicSceneCopyState.e1Primary.resolving=false
        rainDynamicSceneCopyState.e1PrimaryResolveDispose()
        rainDynamicSceneCopyState.e1Primary.status='Resolve error: '..tostring(err)
    end
end)
-- Geometry verification path: trace actual housing triangles at reduced
-- resolution, then composite on INT. Capture origin/FOV/depth is not input.
rainDynamicSceneCopyState.e1Geometry = {}
rainDynamicSceneCopyState.e1GeometryValidate = function()
    local st=rainDynamicSceneCopyState.e1Geometry
    local model=cfg.RUNTIME.MODEL_PATH
    if st.dataModel~=model then
        st.dataModel=model;st.dataValid=false;st.dataStatus='Checking BVH model hash'
        local file=io.open(appFolder..'/texture/GLASS/E1_GEOMETRY/manifest.verify','rb')
        if not file then st.dataStatus='Missing eight-mesh BVH manifest; run bake tool';return false end
        local data=file:read('*a');file:close()
        local path,hash=data:match('^([^\r\n]+)\r?\n([0-9a-f]+)')
        st.expectedHash=hash
        if path~=model:gsub('\\','/') or not hash or #hash~=64 then
            st.dataStatus='BVH manifest/model mismatch';return false
        end
        for _,name in ipairs({'FRAME_MAIN','BAND_INNER','BODY_FABRIC_TRACE','DRIVER_FACE','DRIVER_BALAKLAVA','CAM','CAM_COVER','CAM_FABRIC'}) do
            if not data:find('\n'..name..'\r?\n') then st.dataStatus='BVH manifest missing '..name;return false end
        end
        io.checksumSHA256(appFolder..'/'..model,function(err,actual)
            if st.dataModel~=model then return end
            st.dataValid=not err and actual==hash
            st.dataStatus=st.dataValid and 'Eight-mesh BVH SHA256 verified' or ('BVH hash mismatch/error: '..tostring(err or actual))
        end)
    end
    return st.dataValid
end
render.onSceneReady(function()
    local st=rainDynamicSceneCopyState.e1Geometry
    if st.shot and (cfg.RUNTIME.RAIN_VISOR_OPTICS_ENABLED or not cfg.RUNTIME.RAIN_VISOR_LAYER_E1_PRIMARY
        or not cfg.RUNTIME.RAIN_VISOR_LAYER_E1_GEOMETRY_TRACE) then
        st.shot:dispose();st.shot=nil;st.ready=false
        if st.preview then st.preview:dispose();st.preview=nil end
    end
    if not cfg.RUNTIME.RAIN_VISOR_OPTICS_ENABLED and cfg.RUNTIME.RAIN_VISOR_LAYER_E1_PRIMARY and cfg.RUNTIME.RAIN_VISOR_LAYER_E1_GEOMETRY_TRACE then
        st.ready=false
        local ok,err=pcall(rainDynamicSceneCopyState.e1GeometryUpdate)
        if not ok then
            rainDynamicSceneCopyState.e1Primary.status='Geometry capture error: '..tostring(err)
        end
    end
end)
-- Render auxiliary shots before the main scene, never inside an INT mesh draw.
rainDynamicSceneCopyState.e1GeometryUpdate = function()
    local r=cfg.RUNTIME
    local st=rainDynamicSceneCopyState.e1Geometry
    local primary=rainDynamicSceneCopyState.e1Primary
    st.ready=false
    if (r.RAIN_VISOR_LAYER_E1_PRIMARY_MODE==0 or r.RAIN_VISOR_LAYER_E1_PRIMARY_MODE==4)
        and r.RAIN_VISOR_LAYER_E1_SOURCE_MODE~=0 then
        primary.status='Geometry final/gate requires source mode 0 lit'
        return
    end
    if not rainDynamicSceneCopyState.e1GeometryValidate() then primary.status=st.dataStatus;return end
    local e=rainDynamicSceneCopyState.visorLayerEditor('GLASS_INT_FX')
    if not e or not e.targetMesh or #e.targetMesh~=1 or e.visible==false then return end
    local sim=ac.getSim()
    if not st.shader then
        local file,err=io.open(appFolder..'/shaders/e1HousingGeometry.hlsl','rb')
        if not file then primary.status='Geometry shader: '..tostring(err);return end
        st.shader=file:read('*a');file:close()
        if st.shader:sub(1,3)==string.char(239,187,191) then st.shader=st.shader:sub(4) end
    end
    local mode=r.RAIN_VISOR_LAYER_E1_PRIMARY_MODE
    local colourMode=mode==0 or mode==4 or mode>=9 or (mode==3 and r.RAIN_VISOR_LAYER_E1_SOURCE_MODE~=2)
    local w=colourMode and math.max(128,math.min(1024,math.floor(r.RAIN_VISOR_LAYER_E1_GEOMETRY_WIDTH+0.5))) or 256
    local h=math.max(64,math.floor(w*(rainDynamicSceneCopyState.mainTargetHeight or 720)
        /math.max(rainDynamicSceneCopyState.mainTargetWidth or 1280,1)+0.5))
    if not st.shot or st.h~=h or st.w~=w then
        if st.shot then st.shot:dispose() end
        st.shot=ac.GeometryShot({opaque=function()
            local mesh=st.params.mesh
            local visible=mesh:isVisible(1)
            render.setCullMode(render.CullMode.None)
            render.setBlendMode(render.BlendMode.Opaque)
            render.setDepthMode(render.DepthMode.Normal)
            local ok,res=pcall(function()
                mesh:setVisible(true,false)
                return render.mesh(st.params)
            end)
            mesh:setVisible(visible,false)
            render.setCullMode(render.CullMode.None)
            render.setBlendMode(render.BlendMode.BlendPremultiplied)
            render.setDepthMode(render.DepthMode.ReadOnly)
            if not ok then error('Geometry trace: '..tostring(res)) end
            st.capturePending=res==false
        end},vec2(w,h),1,true,render.AntialiasingMode.None,render.TextureFormat.R16G16B16A16.Float)
        st.shot:setSky(false);st.shot:setParticles(false)
        st.shot:setClearColor(rgbm(0,0,0,0))
        st.w,st.h=w,h
    end
    st.params=st.params or {transform='original',async=true,textures={},values={}}
    local p=st.params
    p.mesh=e.targetMesh;p.shader=st.shader
    local v=p.values
    v.gE1Eye=sim.cameraPosition
    v.gE1LocalOrigin=axisRollNode:getWorldTransformationRaw():transformPoint(vec3(0,0,0))
    v.gE1Range=r.RAIN_VISOR_LAYER_E1_PRIMARY_TRACE_RANGE
    v.gE1Mode=r.RAIN_VISOR_LAYER_E1_PRIMARY_MODE
    v.gE1Checker=r.RAIN_VISOR_LAYER_E1_SOURCE_MODE==2 and 1.0 or 0.0
    v.gE1RubberGrey=r.RAIN_VISOR_LAYER_BORDER_GREY
    v.gE1Gain=r.RAIN_VISOR_LAYER_E1_PRIMARY_GAIN
    v.gE1Threshold=r.RAIN_VISOR_LAYER_E1_PRIMARY_THRESHOLD
    v.gE1Knee=r.RAIN_VISOR_LAYER_E1_PRIMARY_KNEE
    v.gE1MeanFloor=r.RAIN_VISOR_LAYER_E1_PRIMARY_MEAN_FLOOR
    v.gE1FixedReference=r.RAIN_VISOR_LAYER_E1_HIGHLIGHT_FIXED_REFERENCE and 1 or 0
    v.gE1Isolation=r.RAIN_VISOR_LAYER_E1_HIGHLIGHT_ISOLATION
    v.gE1ColourTolerance=r.RAIN_VISOR_LAYER_E1_COLOUR_TOLERANCE
    local multi=rainDynamicSceneCopyState.e1Multi
    for i=0,2 do
        local src
        if r.RAIN_VISOR_LAYER_E1_MULTIVIEW and not r.RAIN_VISOR_LAYER_E1_REFLECTION_CAMERA then src=multi.slots[i+1]
        elseif i==0 then src=rainDynamicSceneCopyState.e1Source end
        local active=src and src.ready and src.nativeCapture and src.origin and src.view and src.projection
            and (r.RAIN_VISOR_LAYER_E1_REFLECTION_CAMERA or not r.RAIN_VISOR_LAYER_E1_MULTIVIEW or src.frame==multi.frame)
            and r.RAIN_VISOR_LAYER_E1_SOURCE_MODE==0
        v['gE1SourceActive'..i]=active and 1 or 0
        v['gE1View'..i]=active and src.view or axisRollNode:getWorldTransformationRaw()
        v['gE1Projection'..i]=active and src.projection or axisRollNode:getWorldTransformationRaw()
        v['gE1EyeToSource'..i]=active and (sim.cameraPosition-src.origin) or vec3(0,0,0)
        p.textures['txE1Colour'..i]=active and src.shot or false
        p.textures['txE1Depth'..i]=active and src.positionShot or false
    end
    local T=appFolder..'/texture/GLASS/E1_GEOMETRY/'
    local records=dofile(T..'optics_materials.lua')
    p.textures.txE1Geometry=T..'optics_geometry.dds'
    for _,pair in ipairs({{'frame','Frame','FRAME_MAIN'},
        {'rubber','Rubber','BAND_INNER'},{'fabric','Fabric','BODY_FABRIC_TRACE'},
        {'face','Face','DRIVER_FACE'},{'balaklava','Balaklava','DRIVER_BALAKLAVA'},
        {'cam','Cam','CAM'},{'camCover','CamCover','CAM_COVER'},{'camFabric','CamFabric','CAM_FABRIC'}}) do
        local ed=rainDynamicSceneCopyState.e1SourceEditor(pair[3])
        if not ed or not ed.targetMesh or #ed.targetMesh~=1 then
            primary.status='Geometry requires one mesh: '..pair[3];return
        end
        local matrix=ed.targetMesh:getWorldTransformationRaw()
        if not matrix then primary.status='Missing world transform: '..pair[3];return end
        v['gE1'..pair[2]..'Inverse']=matrix:inverse()
        v['gE1'..pair[2]..'Visible']=ed.visible~=false and 1.0 or 0.0
        local rec=records[pair[1]].records
        v['gE1'..pair[2]..'Records']=vec3(rec[1],rec[2],rec[3])
    end
    p.textures.txE1FrameDiffuse=appFolder..'/texture/GLASS/E1_GEOMETRY/frame_txDiffuse.dds'
    p.textures.txE1FabricDiffuse=appFolder..'/texture/GLASS/E1_GEOMETRY/fabric_txDiffuse.dds'
    st.capturePending=false
    local ok,result=pcall(function()
        st.shot:setClippingPlanes(math.max(sim.cameraClipNear or 0.008,0.001),sim.cameraClipFar or 1000)
        return rainDynamicSceneCopyState.captureUpdate(st.shot,sim.cameraPosition,sim.cameraLook,sim.cameraUp,sim.cameraFOV)
    end)
    st.ready=ok and result~=false and not st.capturePending
    primary.status=st.ready and 'Geometry capture ready; waiting for INT composite'
        or (ok and 'Geometry capture preparing' or ('Geometry capture error: '..tostring(result)))
end
-- Preserve materials and render states authored in KN5. Only visibility and
-- retired overlay shadow participation are managed here.
rainDynamicSceneCopyState.nativeHousing = {}
rainDynamicSceneCopyState.nativeHousingEnsure = function()
    local st=rainDynamicSceneCopyState.nativeHousing
    local r=cfg.RUNTIME
    -- The archived experiments must never replace authored native materials.
    r.RAIN_VISOR_LAYER_NATIVE_HOUSING=true
    r.RAIN_VISOR_LAYER_NATIVE_SCENE_PASS=false
    r.RAIN_VISOR_LAYER_NATIVE_SHELL_SHADOW=false
    local union
    local visibilityKey=''
    local missing={}
    for _,item in ipairs(rainDynamicSceneCopyState.visorLayerDefs().housing) do
        local ed=rainDynamicSceneCopyState.visorLayerEditor(item.mesh)
        local ref=ed and ed.targetMesh
        if ref and #ref>0 then
            if not st[item.mesh] or st[item.mesh].ref~=ref then
                st[item.mesh]={ref=ref}
                if item.mesh=='FRAME_MAIN' then ref:setCullMode(render.CullMode.None) end
                st.generation=(st.generation or 0)+1
            end
            visibilityKey=visibilityKey..item.mesh..tostring(ed.visible~=false)
            ref:setVisible(ed.visible~=false,false)
            if item.mesh=='FRAME_MAIN' then
                -- 284: the CSP shadow pass is single-sided whatever setCullMode says, so the open shell put only its far
                -- (lee) side into the shadow map and never shadowed its own interior (face lit through the frame).
                -- Same fix CSP uses for inner wheels: DOUBLE_FACE_SHADOW_BIASED.
                local want=r.RAIN_VISOR_FRAME_DOUBLE_SHADOW~=false and 1 or 0
                if st[item.mesh].dblShadow~=want then
                    local ok=pcall(function() ref:applyShaderReplacements('DOUBLE_FACE_SHADOW_BIASED = '..want) end)
                    st[item.mesh].dblShadow=want
                    st.dblShadowStatus=(ok and 'FRAME_MAIN double-face shadow = ' or 'FRAME_MAIN double-face shadow FAILED = ')..want
                end
            end
            if ed.visible~=false then union=union and union:append(ref) or ref:clone() end
        else
            missing[#missing+1]=item.mesh
        end
    end
    if st.visibilityKey~=visibilityKey then
        st.visibilityKey=visibilityKey;st.generation=(st.generation or 0)+1
    end
    rainDynamicSceneCopyState.nativeHousingStatus=#missing>0
        and ('Missing baked KN5 housing: '..table.concat(missing,', '))
        or 'KN5-authored native housing: original shader, textures and render states'
    return union
end
render.onSceneReady(function()
    local ok,err=pcall(rainDynamicSceneCopyState.nativeHousingEnsure)
    if not ok then rainDynamicSceneCopyState.nativeHousingStatus='Native housing error: '..tostring(err) end
    for _,actor in ipairs(rainDynamicSceneCopyState.e1ReflectionActors()) do
        actor.targetMesh:setVisible(actor.visible~=false,false)
    end
end)
-- Native shading is evaluated offscreen, before any main scene draw. The main
-- scene uses real housing geometry/depth with a colour-only custom shader,
-- avoiding the KN5 colour pass and its per-node temporal history.
rainDynamicSceneCopyState.nativeHousingScene = {}
rainDynamicSceneCopyState.nativeHousingSceneUpdate = function()
    local st=rainDynamicSceneCopyState.nativeHousingScene
    local r=cfg.RUNTIME
    st.ready=false
    if not (r.RAIN_VISOR_LAYER_NATIVE_HOUSING and r.RAIN_VISOR_LAYER_NATIVE_SCENE_PASS
        and r.RAIN_VISOR_SCENE_STACK and r.RAIN_VISOR_LAYER) then
        if st.shot then st.shot:dispose();st.shot=nil end
        return
    end
    if not rainDynamicSceneCopyState.nativeHousingEnsure() then return end
    local refs=rainDynamicSceneCopyState.nativeCaptureRefs(false)
    local sim=ac.getSim()
    if not refs or not sim then return end
    local w=math.max(64,rainDynamicSceneCopyState.mainTargetWidth or 1280)
    local h=math.max(64,rainDynamicSceneCopyState.mainTargetHeight or 720)
    local generation=rainDynamicSceneCopyState.nativeHousing.generation
    if st.shot and (st.w~=w or st.h~=h or st.generation~=generation
        or st.captureKey~=rainDynamicSceneCopyState.nativeCaptureModel.housing.captureKey
        or st.dedicatedShadows~=r.RAIN_VISOR_LAYER_NATIVE_DEDICATED_SHADOWS) then
        st.shot:dispose();st.shot=nil
    end
    if not st.shot then
        st.shot=ac.GeometryShot(refs,vec2(w,h),5,true,render.AntialiasingMode.None,
            render.TextureFormat.R16G16B16A16.Float)
        st.shot:setName('Native housing lighting for custom scene pass')
        st.shot:setSky(false);st.shot:setParticles(false)
        st.shot:setClearColor(rgbm(0,0,0,0))
        st.shot:setClippingPlanes(0.001,2.0)
        st.shot:setOriginalLighting(true)
        st.shot:setShadersType(render.ShadersType.Main)
        st.dedicatedShadows=r.RAIN_VISOR_LAYER_NATIVE_DEDICATED_SHADOWS
        if st.dedicatedShadows then st.shot:setAlternativeShadowsSet('dedicated') end
        st.shot:setOpaqueAlphaFix(true)
        st.refs=refs;st.w=w;st.h=h;st.generation=generation
        st.captureKey=rainDynamicSceneCopyState.nativeCaptureModel.housing.captureKey
    end
    if rainDynamicSceneCopyState.nativeCaptureUpdate(st.shot,st.refs,
        sim.cameraPosition,sim.cameraLook,sim.cameraUp,sim.cameraFOV)==false then
        error('Native housing scene capture pending')
    end
    if st.shot:mipsUpdate()==false then error('Housing capture MIPs pending') end
    st.view=st.shot:viewMatrix():clone()
    st.projection=st.shot:projectionMatrix():clone()
    st.origin=sim.cameraPosition:clone()
    st.preview=st.preview or ui.ExtraCanvas(vec2(320,180),1,render.AntialiasingMode.None,
        render.TextureFormat.R16G16B16A16.Float)
    if st.preview:updateSceneWithShader({async=true,textures={txHousingPreview=st.shot},
        shader=[[float4 main(PS_IN pin) {
            float3 c=max(txHousingPreview.SampleLevel(samLinearClamp,pin.Tex,0).rgb,0);
            return float4(c/(1+c),1);
        }]]})==false then error('Housing preview update pending') end
    st.ready=true
    st.updates=(st.updates or 0)+1
    st.status=string.format('Registered root HDR capture -> custom scene; updates %d (%dx%d)',
        st.updates,w,h)
    local model=rainDynamicSceneCopyState.nativeCaptureModel.housing
    if model then
        st.status=st.status..string.format('; shadow casters %d/%d',model.casterCount or 0,model.meshCount or 0)
    end
    local shell=rainDynamicSceneCopyState.nativeCaptureModel.occluder
    st.status=st.status..(st.dedicatedShadows and '; dedicated shadows' or '; shared scene shadows')
        ..'; shell '..(r.RAIN_VISOR_LAYER_NATIVE_SHELL_SHADOW
            and ((shell and (shell.count or 0)>0) and 'FRAME_MAIN found' or 'FRAME_MAIN missing') or 'off')
end
render.onSceneReady(function()
    local ok,err=pcall(rainDynamicSceneCopyState.nativeHousingSceneUpdate)
    if not ok then
        rainDynamicSceneCopyState.nativeHousingScene.ready=false
        rainDynamicSceneCopyState.nativeHousingScene.status='Housing capture error: '..tostring(err)
    end
end)
-- RainFX v2 H-mask (docs/RAINFX_V2_TRAIL_REVIEW3.md sections 41, 59): coverage of the helmet housing ALONE at the main camera
-- view, for the RainFX2 refraction source (rainfx2/shaders/source.hlsl). Depth alone cannot tell the head-fixed housing from a
-- car part touching the visor (both 5-15 cm away); the housing copy (nativeCaptureRefs 'housing', no face) is drawn into a
-- half-resolution RGBA8 shot (alpha = covered). The housing moves with the head, so the shot is retaken only when the camera
-- relative pose of the housing, the FOV or the target size changes (a few times per second at most while NeckFX moves).
rainDynamicSceneCopyState.r2HousingMask = {}
-- H-mask3 (section 59: the KN5 housing COPY drew nothing into the shot -- colour empty, depth all far): draw the LIVE housing
-- meshes themselves in the shot's opaque callback with a flat shader (the proven E1 depth-capture path, e1SourceDepthDraw),
-- alpha = 1 where covered. Their main-camera visibility is restored after the draw.
rainDynamicSceneCopyState.r2HousingMaskDraw = function(st)
    local restore={}
    local defs=rainDynamicSceneCopyState.visorLayerDefs().housing
    local ok,err=pcall(function()
        render.setCullMode(render.CullMode.None)
        render.setDepthMode(render.DepthMode.Normal)
        render.setBlendMode(render.BlendMode.Opaque)
        st.drawn=0
        for i,item in ipairs(defs) do
            local e=rainDynamicSceneCopyState.visorLayerEditor(item.mesh)
            local m=e and e.visible~=false and e.targetMesh
            if m and #m>0 then
                for j=1,#m do restore[#restore+1]={ref=m:at(j),visible=m:isVisible(j)} end
                st.params=st.params or {}
                local q=st.params[i] or {transform='original',async=true,values={},textures={},
                    shader='float4 main(PS_IN pin) { return float4(1, 1, 1, 1); }'}
                st.params[i]=q
                q.mesh=m
                m:setVisible(true,false)
                if render.mesh(q)~=false then st.drawn=st.drawn+1 end
            end
        end
    end)
    for _,entry in ipairs(restore) do entry.ref:setVisible(entry.visible,false) end
    render.setCullMode(render.CullMode.None)
    render.setDepthMode(render.DepthMode.ReadOnly)
    render.setBlendMode(render.BlendMode.BlendPremultiplied)
    if not ok then error(err) end
end
rainDynamicSceneCopyState.r2HousingMaskUpdate = function()
    local st=rainDynamicSceneCopyState.r2HousingMask
    local core=rainDynamicSceneCopyState.rainfx2Active and rainDynamicSceneCopyState.rainfx2Active()
    if not core or (core.p and core.p.housingMask==false) then st.ready=false;return end
    if rainDynamicSceneCopyState.eyeOutside then return end   -- 263e: not used from outside; the shot waits (kept)
    if core.drySkipDraw and core:drySkipDraw() then return end   -- D3 (section 205): asleep, no RainFX2 draw -> the shot waits (kept)
    local sim=ac.getSim()
    if not sim or not axisRollNode then st.ready=false;return end
    local w=math.max(64,math.floor((rainDynamicSceneCopyState.mainTargetWidth or 1280)*0.5))
    local h=math.max(64,math.floor((rainDynamicSceneCopyState.mainTargetHeight or 720)*0.5))
    if st.shot and (st.w~=w or st.h~=h) then st.shot:dispose();st.shot=nil;st.key=nil end
    if not st.shot then
        st.shot=ac.GeometryShot({opaque=function() rainDynamicSceneCopyState.r2HousingMaskDraw(st) end},
            vec2(w,h),1,true,render.AntialiasingMode.None,render.TextureFormat.R8G8B8A8.UNorm)
        st.shot:setName('RainFX2 housing mask (H-mask)')
        st.shot:setSky(false);st.shot:setParticles(false);st.shot:setGrass(false)
        st.shot:setClearColor(rgbm(0,0,0,0))
        st.shot:setClippingPlanes(0.001,2.0)
        st.w=w;st.h=h
    end
    -- camera-relative pose of the housing (it hangs on axisRollNode) + FOV: unchanged -> keep the shot (cost 0)
    local pose=axisRollNode:getWorldTransformationRaw()
    local key
    if pose then
        local o=pose:transformPoint(vec3(0,0,0))-sim.cameraPosition
        local f=pose:transformVector(vec3(0,0,1));local u=pose:transformVector(vec3(0,1,0))
        local L,U=sim.cameraLook,sim.cameraUp
        local S=U:cross(L,vec3())   -- cross() rewrites its own vector unless out is given (cameraUp is constant)
        key=string.format('%.4f %.4f %.4f %.4f %.4f %.4f %.4f %.3f',o:dot(L),o:dot(U),o:dot(S),f:dot(L),f:dot(U),u:dot(L),u:dot(S),sim.cameraFOV)
    end
    if key and key==st.key and st.ready then return end
    if rainDynamicSceneCopyState.captureUpdate(st.shot,sim.cameraPosition,sim.cameraLook,sim.cameraUp,sim.cameraFOV)==false then
        st.ready=false;return
    end
    st.key=key;st.ready=true
    st.updates=(st.updates or 0)+1
    st.status=string.format('H-mask %dx%d, retakes %d%s',w,h,st.updates,(st.drawn or 0)==0 and ' (no housing mesh drawn!)' or '')
end
render.onSceneReady(function()
    local ok,err=pcall(rainDynamicSceneCopyState.r2HousingMaskUpdate)
    if not ok then
        rainDynamicSceneCopyState.r2HousingMask.ready=false
        rainDynamicSceneCopyState.r2HousingMask.status='H-mask error: '..tostring(err)
    end
end)
rainDynamicSceneCopyState.nativeHousingSceneDraw = function(item)
    local st=rainDynamicSceneCopyState.nativeHousingScene
    local ed=rainDynamicSceneCopyState.visorLayerEditor(item.mesh)
    if not st.ready or not ed or not ed.targetMesh or ed.visible==false then return end
    st.params=st.params or {transform='original',async=true,textures={},values={},shader=[[
        float4 main(PS_IN pin) {
            float3 p=mul(float4(pin.PosC+gHousingEyeToCapture,0),gHousingView).xyz;
            float4 h=mul(float4(p,1),gHousingProjection);
            float2 xy=h.xy/max(h.w,1e-5);
            float2 uv=float2(xy.x*0.5+0.5,0.5-xy.y*0.5);
            clip(h.w-1e-5);
            clip(min(min(uv.x,1-uv.x),min(uv.y,1-uv.y)));
            return float4(txHousingLit.SampleGrad(samLinearClamp,uv,ddx(uv),ddy(uv)).rgb,1);
        }
    ]]}
    local p=st.params
    p.mesh=ed.targetMesh;p.textures.txHousingLit=st.shot
    p.values.gHousingView=st.view;p.values.gHousingProjection=st.projection
    p.values.gHousingEyeToCapture=ac.getSim().cameraPosition-st.origin
    render.setCullMode(render.CullMode.None)
    render.setBlendMode(render.BlendMode.Opaque)
    render.setDepthMode(render.DepthMode.Normal)
    ed.targetMesh:setVisible(true,false)
    local ok,res=pcall(function() return render.mesh(p) end)
    ed.targetMesh:setVisible(false,false)
    if not ok or res==false then
        st.status='Housing scene draw error: '..tostring(res)
        if not ok then error(res) end
    end
end
rainDynamicSceneCopyState.e1GeometryDraw = function()
    local st=rainDynamicSceneCopyState.e1Geometry
    local primary=rainDynamicSceneCopyState.e1Primary
    if not st.ready or not st.shot then return end
    local e=rainDynamicSceneCopyState.visorLayerEditor('GLASS_INT_FX')
    if not e or not e.targetMesh or #e.targetMesh~=1 or e.visible==false then return end
    local ok,err=pcall(function()
        st.composite=st.composite or {transform='original',async=true,textures={},values={},shader=[[
            float4 main(PS_IN pin) {
                float2 uv=pin.PosH.xy*gE1InvTarget;
                float4 c=txE1Geometry.SampleLevel(samLinearClamp,uv,0);
                if(gE1Final<0.5) return c;
                float distance=txE1Geometry.SampleLevel(samPointClamp,uv,0).a;
                if(distance<=0 || abs(distance-length(pin.PosC))>max(0.002,2*fwidth(length(pin.PosC))*gE1Scale)) return 0;
                float2 radius=gE1Blur*gE1InvBuffer;
                float3 sum=c.rgb*4;
                sum+=txE1Geometry.SampleLevel(samLinearClamp,uv+float2(radius.x,0),0).rgb*2;
                sum+=txE1Geometry.SampleLevel(samLinearClamp,uv-float2(radius.x,0),0).rgb*2;
                sum+=txE1Geometry.SampleLevel(samLinearClamp,uv+float2(0,radius.y),0).rgb*2;
                sum+=txE1Geometry.SampleLevel(samLinearClamp,uv-float2(0,radius.y),0).rgb*2;
                sum+=txE1Geometry.SampleLevel(samLinearClamp,uv+radius,0).rgb;
                sum+=txE1Geometry.SampleLevel(samLinearClamp,uv-radius,0).rgb;
                sum+=txE1Geometry.SampleLevel(samLinearClamp,uv+float2(radius.x,-radius.y),0).rgb;
                sum+=txE1Geometry.SampleLevel(samLinearClamp,uv+float2(-radius.x,radius.y),0).rgb;
                return float4(max(sum/16,0),0);
            }
        ]]}
        local c=st.composite
        c.mesh=e.targetMesh;c.textures.txE1Geometry=st.shot
        local targetSize=render.getRenderTargetSize()
        c.values.gE1InvTarget=vec2(1/math.max(targetSize.x,1),1/math.max(targetSize.y,1))
        c.values.gE1InvBuffer=vec2(1/st.w,1/st.h)
        c.values.gE1Scale=math.max(targetSize.x/st.w,targetSize.y/st.h)
        c.values.gE1Blur=cfg.RUNTIME.RAIN_VISOR_LAYER_E1_PRIMARY_RESOLVE_BLUR
        c.values.gE1Final=cfg.RUNTIME.RAIN_VISOR_LAYER_E1_PRIMARY_MODE==0 and 1 or 0
        local visible=e.targetMesh:isVisible(1)
        render.setCullMode(render.CullMode.None)
        render.setDepthMode(render.DepthMode.ReadOnly)
        render.setBlendMode(render.BlendMode.BlendPremultiplied)
        local drawn,result=pcall(function()
            e.targetMesh:setVisible(true,false)
            return render.mesh(c)
        end)
        e.targetMesh:setVisible(visible,false)
        if not drawn or result==false then error(tostring(result)) end
    end)
    render.setCullMode(render.CullMode.None)
    render.setDepthMode(render.DepthMode.ReadOnly)
    render.setBlendMode(render.BlendMode.BlendPremultiplied)
    primary.attempts=primary.attempts+1
    primary.status=ok and 'Actual housing geometry: API success; verify shape' or ('Geometry error: '..tostring(err))
end
rainDynamicSceneCopyState.e1PrimaryUI = function()
    local r = cfg.RUNTIME
    local st = rainDynamicSceneCopyState.e1Primary
    ui.separator()
    ui.text('E1 stage 3: INT internal primary reflection')
    if ui.checkbox('E1 internal primary reflection',r.RAIN_VISOR_LAYER_E1_PRIMARY) then
        r.RAIN_VISOR_LAYER_E1_PRIMARY = not r.RAIN_VISOR_LAYER_E1_PRIMARY
    end
    if not r.RAIN_VISOR_LAYER_E1_PRIMARY then return end
    if ui.checkbox('Primary actual geometry (five-mesh validation)',r.RAIN_VISOR_LAYER_E1_GEOMETRY_TRACE) then
        r.RAIN_VISOR_LAYER_E1_GEOMETRY_TRACE=not r.RAIN_VISOR_LAYER_E1_GEOMETRY_TRACE
        rainDynamicSceneCopyState.e1Geometry.ready=false
        if r.RAIN_VISOR_LAYER_E1_GEOMETRY_TRACE then r.RAIN_VISOR_LAYER_E1_PRIMARY_MODE=6 end
        if not r.RAIN_VISOR_LAYER_E1_GEOMETRY_TRACE and r.RAIN_VISOR_LAYER_E1_PRIMARY_MODE>6 then
            r.RAIN_VISOR_LAYER_E1_PRIMARY_MODE=6
        end
    end
    ui.text(r.RAIN_VISOR_LAYER_E1_GEOMETRY_TRACE and 'Active path: eight-mesh BVH geometry diagnostics'
        or 'Active path: captured native housing depth / lit source')
    for _, setting in ipairs({
        {'Primary mode: 0 final / 1 coverage / 2 Fresnel / 3 image / 4 gate / 5 UV / 6 trace / 7 distance / 8 position / 9 colour coverage / 10 source', 'RAIN_VISOR_LAYER_E1_PRIMARY_MODE',0,r.RAIN_VISOR_LAYER_E1_GEOMETRY_TRACE and 10 or 6,'%.0f'},
        {'Primary HDR gain','RAIN_VISOR_LAYER_E1_PRIMARY_GAIN',0,r.RAIN_VISOR_LAYER_E1_GEOMETRY_TRACE and 100 or 10,'%.2f'},
        {'Primary source blur MIP','RAIN_VISOR_LAYER_E1_PRIMARY_MIP',0,5,'%.2f'},
        {'Primary relative luminance threshold','RAIN_VISOR_LAYER_E1_PRIMARY_THRESHOLD',0,5,'%.2f'},
        {'Primary threshold soft knee','RAIN_VISOR_LAYER_E1_PRIMARY_KNEE',0.01,2,'%.2f'},
        {r.RAIN_VISOR_LAYER_E1_GEOMETRY_TRACE and (r.RAIN_VISOR_LAYER_E1_HIGHLIGHT_FIXED_REFERENCE
            and 'Highlight fixed reference (HDR luminance)' or 'Highlight reference minimum (HDR luminance)')
            or 'Primary mean luminance floor','RAIN_VISOR_LAYER_E1_PRIMARY_MEAN_FLOOR',0.001,
            r.RAIN_VISOR_LAYER_E1_GEOMETRY_TRACE and 200 or 0.2,'%.3f'},
        {'Primary trace range','RAIN_VISOR_LAYER_E1_PRIMARY_TRACE_RANGE',0.1,3.0,'%.2f m'},
        {'Primary trace sample budget','RAIN_VISOR_LAYER_E1_PRIMARY_TRACE_SAMPLES',32,512,'%.0f'},
        {'Primary reflection-space blur (0 bypass)','RAIN_VISOR_LAYER_E1_PRIMARY_RESOLVE_BLUR',0,4,'%.2f px'},
        {'Primary reflection trace scale','RAIN_VISOR_LAYER_E1_PRIMARY_RESOLVE_SCALE',0.5,1,'%.2f'},
    }) do
        local unused=r.RAIN_VISOR_LAYER_E1_GEOMETRY_TRACE and (setting[2]=='RAIN_VISOR_LAYER_E1_PRIMARY_MIP'
            or setting[2]=='RAIN_VISOR_LAYER_E1_PRIMARY_TRACE_SAMPLES' or setting[2]=='RAIN_VISOR_LAYER_E1_PRIMARY_RESOLVE_SCALE')
        if not unused then
            local v,changed = ui.slider(setting[1],r[setting[2]],setting[3],setting[4],setting[5])
            if changed then
                r[setting[2]] = setting[2] == 'RAIN_VISOR_LAYER_E1_PRIMARY_MODE' and math.floor(v+0.5) or v
                rainDynamicSceneCopyState.materialSettings:markDirty()
            end
        end
    end
    if not r.RAIN_VISOR_LAYER_E1_GEOMETRY_TRACE and ui.checkbox('Primary near-field depth parallax',r.RAIN_VISOR_LAYER_E1_PRIMARY_PARALLAX) then
        r.RAIN_VISOR_LAYER_E1_PRIMARY_PARALLAX = not r.RAIN_VISOR_LAYER_E1_PRIMARY_PARALLAX
    end
    ui.text('Primary draw attempts: '..st.attempts)
    ui.textWrapped(st.status or 'Waiting for INT draw and a ready source')
    if r.RAIN_VISOR_LAYER_E1_GEOMETRY_TRACE then
        if ui.checkbox('Highlight fixed HDR reference',r.RAIN_VISOR_LAYER_E1_HIGHLIGHT_FIXED_REFERENCE) then
            r.RAIN_VISOR_LAYER_E1_HIGHLIGHT_FIXED_REFERENCE=not r.RAIN_VISOR_LAYER_E1_HIGHLIGHT_FIXED_REFERENCE
            rainDynamicSceneCopyState.materialSettings:markDirty()
        end
        local isolation,changed=ui.slider('Highlight baseline removal',r.RAIN_VISOR_LAYER_E1_HIGHLIGHT_ISOLATION,0,1,'%.2f')
        if changed then r.RAIN_VISOR_LAYER_E1_HIGHLIGHT_ISOLATION=isolation;rainDynamicSceneCopyState.materialSettings:markDirty() end
        ui.textWrapped('Automatic reference uses source mean, clamped by the minimum; the minimum has no effect below that mean. '
            .. 'Fixed reference makes the HDR value the active highlight baseline. Mode 4 shows gate; mode 0 applies baseline removal and gain. '
            .. 'BVH uses validated MIP 0 taps: use reflection-space blur for sharpness and geometry output width for resolution.')
        for _,setting in ipairs({
            {'Geometry colour output width','RAIN_VISOR_LAYER_E1_GEOMETRY_WIDTH',128,1024,'%.0f px'},
            {'Geometry colour depth tolerance','RAIN_VISOR_LAYER_E1_COLOUR_TOLERANCE',0.001,0.010,'%.4f m'},
        }) do
            local v,changed=ui.slider(setting[1],r[setting[2]],setting[3],setting[4],setting[5])
            if changed then r[setting[2]]=v;rainDynamicSceneCopyState.materialSettings:markDirty() end
        end
        if ui.button('Recheck geometry model hash') then rainDynamicSceneCopyState.e1Geometry.dataModel=nil end
        ui.textWrapped('Geometry validation: source offset/FOV and depth-parallax toggle do not affect intersections. '
            .. '6: green=hit, red=miss, blue=traversal budget. 3 + source checker: frame red / rubber green / fabric blue / face yellow / balaclava magenta. '
            .. '7: distance/range. 8: hit position relative to helmet origin, in world axes. '
            .. 'Source lit + 9: red geometry miss / orange colour unseen / green validated colour / blue traversal limit. '
            .. '10: dominant centre red / left green / right blue. 3 lit: raw HDR. 0: final. '
            .. 'Colour taps use MIP 0 with depth/ID validation; final blur is applied after reprojection.')
        local geometry=rainDynamicSceneCopyState.e1Geometry
        if geometry.ready and geometry.shot then
            ui.text('Geometry output preview (opaque; HDR compressed)')
            geometry.preview=geometry.preview or ui.ExtraCanvas(vec2(384,216),1,
                render.AntialiasingMode.None,render.TextureFormat.R16G16B16A16.Float)
            local shown=geometry.preview:updateSceneWithShader({async=true,textures={txGeometryPreview=geometry.shot},
                values={gPreviewHDR=(r.RAIN_VISOR_LAYER_E1_PRIMARY_MODE==0
                    or (r.RAIN_VISOR_LAYER_E1_PRIMARY_MODE==3 and r.RAIN_VISOR_LAYER_E1_SOURCE_MODE==0)) and 1 or 0},
                shader=[[
                    float4 main(PS_IN pin) {
                        float3 c=max(txGeometryPreview.SampleLevel(samLinearClamp,pin.Tex,0).rgb,0);
                        if(gPreviewHDR>0.5) c/=1+max(max(c.r,c.g),c.b);
                        return float4(c,1);
                    }
                ]]})
            if shown~=false then ui.image(geometry.preview,vec2(384,216)) end
        end
    else
        ui.textWrapped('Checker diagnostic samples MIP 0. Trace 6: green=hit, red=outside source, blue=no geometry, orange=no crossing, cyan=parallax off. '
        .. 'Engine capture matrices; metric depth; finite source view. Depth parallax traces captured housing/actors; no ghost. '
        .. 'EXT band remains above INT. Debug modes replace only covered INT pixels; '
        .. 'final mode adds HDR without hiding existing overlays.')
    end
end
-- s49 scene-shadow probe instance.
-- Registered white probe copy: captured separately, never drawn in the main
-- image. Its native shaders consume engine shadow maps without touching KN5.
rainDynamicSceneCopyState.opticsProbeEnsure = function()
    local models=rainDynamicSceneCopyState.nativeCaptureModel
    local st=models.opticsProbe or {};models.opticsProbe=st
    local names={'FRAME_MAIN','BAND_INNER','BODY_FABRIC_TRACE','DRIVER_FACE','DRIVER_BALAKLAVA','CAM','CAM_FABRIC'}
    local flags={}
    for _,name in ipairs(names) do
        local ed=rainDynamicSceneCopyState.e1SourceEditor(name)
        flags[#flags+1]=ed and ed.visible==false and '0' or '1'
    end
    local key=table.concat(flags)
    if st.owner==visor and st.captureKey==key then return st.captureRefs and st or nil end
    if not axisRollNode or not visor then return nil end
    if st.owner~=visor or not st.root then
        if st.root then st.root:dispose() end
        st.root=axisRollNode:loadKN5({filename=cfg.RUNTIME.MODEL_PATH,forceRenderableOn=true})
        st.owner=visor;st.prepared=false;st.root:ensureUniqueMaterials()
        st.all=st.root:findMeshes('*')   -- PERF-1: cached
    end
    st.captureKey=key
    st.root:findMeshes('*'):setVisible(false,false);st.root:findMeshes('*'):setShadows(false)
    local union
    for index,name in ipairs(names) do
        local ref=st.root:findMeshes(name)
        if flags[index]=='1' and ref and #ref>0 then
            ref:setMaterialTexture('txDiffuse',rgbm(1,1,1,1))
            ref:setMaterialTexture('txNormal',rgbm(.5,.5,1,1))
            ref:setMaterialTexture('txMaps',rgbm(1,1,1,1))
            for property,value in pairs({ksDiffuse=.05,ksAmbient=0,ksSpecular=0,fresnelC=0,fresnelMaxLevel=0,useDetail=0}) do
                pcall(function() ref:setMaterialProperty(property,value) end)
            end
            ref:setMaterialProperty('ksEmissive',rgb(0,0,0))
            if name=='FRAME_MAIN' then ref:setCullMode(render.CullMode.None) end
            union=union and union:append(ref) or ref:clone()
        end
    end
    st.captureRefs=union;st.root:setVisible(false,false)
    return union and st or nil
end
-- Section 259b: on the neck anchor the eye is NOT the rig origin. The local-frame shortcut below assumed it is (true
-- on the game-camera anchor), so the optical bake kept the eye of the moment it was taken while the real camera moved
-- against the neck: the optical layers came apart from the mesh, the same shape at the same track spot (the bone vs
-- camera relation there), back in place after visiting another camera (the bake key changed). Real camera in the
-- cameraRoot frame: camera through the car's worldToLocal (this frame), bone through the car root node (one consistent
-- state), then down the anchor / root locals. Quantised (0.5 mm / ~0.03 deg) so bone jitter doesn't re-bake per frame.
rainDynamicSceneCopyState.camNeckEyeRoot = function()
    local st = rainDynamicSceneCopyState
    if not st.camNeckAttached or not cameraAnchor or not cameraRoot then return nil end
    local sim = ac.getSim()
    if st.camNeckEyeFrame == sim.frame then return st.camNeckEyeR, st.camNeckLookR, st.camNeckUpR end
    st.camNeckEyeFrame = sim.frame
    st.camNeckEyeR = nil
    local ok = pcall(function()
        local idx = st.camNeckCar or sim.focusedCar or 0
        if st.camNeckRootIdx ~= idx then st.camNeckRootIdx, st.camNeckRoot = idx, ac.findNodes('carRoot:' .. idx) end
        local car = ac.getCar(idx)
        if not car or not st.camNeckRoot then return end
        local bone = st.camNeckAttached:at(1)
        local boneInCar = bone:getWorldTransformationRaw():clone():mul(st.camNeckRoot:getWorldTransformationRaw():clone():inverse())
        local M = cameraRoot:getTransformationRaw():clone():mul(cameraAnchor:getTransformationRaw()):mul(boneInCar)
        local inv = M:inverse()
        local w2l = car.worldToLocal
        local e = inv:transformPoint(w2l:transformPoint(sim.cameraPosition))
        local l = inv:transformVector(w2l:transformVector(sim.cameraLook)):normalize()
        local u = inv:transformVector(w2l:transformVector(sim.cameraUp)):normalize()
        local function qz(v, k) return vec3(math.floor(v.x / k + 0.5) * k, math.floor(v.y / k + 0.5) * k, math.floor(v.z / k + 0.5) * k) end
        st.camNeckEyeDev = e:length()
        st.camNeckEyeR, st.camNeckLookR, st.camNeckUpR = qz(e, 0.0005), qz(l, 0.0005):normalize(), qz(u, 0.0005):normalize()
    end)
    if not ok then st.camNeckEyeR = nil end
    return st.camNeckEyeR, st.camNeckLookR, st.camNeckUpR
end
-- Camera-attached neutral frame: compute using small local coordinates only.
-- Exclude the transient motion node, so G-force never restarts the bake.
rainDynamicSceneCopyState.opticsLocalFrame = function()
    if not offsetNode or not scaleNode or not axisPitchNode or not axisYawNode or not axisRollNode then return nil end
    local eye=offsetNode:getTransformationRaw():inverse():transformPoint(vec3())
    local look,up=vec3(0,0,1),vec3(0,1,0)
    local nE,nL,nU=rainDynamicSceneCopyState.camNeckEyeRoot()
    if nE then
        local oi=offsetNode:getTransformationRaw():inverse()
        eye,look,up=oi:transformPoint(nE),oi:transformVector(nL),oi:transformVector(nU)
    end
    for _,node in ipairs({scaleNode,axisPitchNode,axisYawNode,axisRollNode}) do
        local inverse=node:getTransformationRaw():inverse()
        eye=inverse:transformPoint(eye)
        look=inverse:transformVector(look);up=inverse:transformVector(up)
    end
    return eye,look:normalize(),up:normalize()
end
rainDynamicSceneCopyState.nativeGlassLocalFrame = function()
    if not visor or not offsetNode or not motionNode or not scaleNode or not axisRollNode then return nil end
    local eye,look,up=vec3(),vec3(0,0,1),vec3(0,1,0)
    local nE,nL,nU=rainDynamicSceneCopyState.camNeckEyeRoot()   -- 259b: neck anchor, real camera
    if nE then eye,look,up=nE:clone(),nL:clone(),nU:clone() end
    -- Camera-attached hierarchy: include real G-force motion and the model
    -- root, without subtracting large noisy world-space translations.
    for _,node in ipairs({offsetNode,motionNode,scaleNode,axisPitchNode,axisYawNode,axisRollNode,visor}) do
        local inverse=node:getTransformationRaw():inverse()
        eye=inverse:transformPoint(eye);look=inverse:transformVector(look);up=inverse:transformVector(up)
    end
    return eye,look:normalize(),up:normalize()
end
rainDynamicSceneCopyState.cachedOptics = dofile(appFolder..'/visor_optics.lua')({
    folder=appFolder,runtime=cfg.RUNTIME,captureUpdate=rainDynamicSceneCopyState.captureUpdate,
    editor=function(name) return rainDynamicSceneCopyState.e1SourceEditor(name) end,
    nativeOcclusion=function(p) rainDynamicSceneCopyState.nativeGlass:bind(p,'Opt',true) end,
    measure=function(...) return rainDynamicSceneCopyState.measure(...) end,   -- section 210: E7 split (profiling only)
    pose=function() return axisRollNode and axisRollNode:getWorldTransformationRaw() end,
    localFrame=function() return rainDynamicSceneCopyState.opticsLocalFrame() end,
    localTransform=function(ref) return ref:getTransformationRaw() end,
    rootTransform=function() return visor:getTransformationRaw() end,
    motionWorld=function()
        return motionNode and offsetNode and offsetNode:getWorldTransformationRaw():transformVector(motionNode:getPosition()) or vec3()
    end,
    profileKey=function() return table.concat({tostring(activeProfile),activeScale,activePitch,activeYaw,activeRoll,
        activeOffset.x,activeOffset.y,activeOffset.z},',') end,
    width=function() return math.max(1,rainDynamicSceneCopyState.mainTargetWidth or 1280) end,
    height=function() return math.max(1,rainDynamicSceneCopyState.mainTargetHeight or 720) end,
    validate=function() return rainDynamicSceneCopyState.e1GeometryValidate() end,
    validationStatus=function() return rainDynamicSceneCopyState.e1Geometry.dataStatus end,
    modelHash=function() return rainDynamicSceneCopyState.e1Geometry.expectedHash end,
    recheck=function() rainDynamicSceneCopyState.e1Geometry.dataModel=nil end,
    probeEnsure=function() return rainDynamicSceneCopyState.opticsProbeEnsure() end,
    probeUpdate=function(shot,refs,origin,look,up,fov)
        return rainDynamicSceneCopyState.nativeCaptureUpdate(shot,refs,origin,look,up,fov)
    end,
    dirty=function() rainDynamicSceneCopyState.materialSettings:markDirty() end,
})
-- A GeometryShot changes capture camera/viewport state. Refresh the moving
-- native mask before main rendering, never between main glass submissions.
rainDynamicSceneCopyState.nativeGlassPrepare=function()
    local st=rainDynamicSceneCopyState;local r=cfg.RUNTIME;local sim=ac.getSim()
    if (st.offscreenCaptureActive or 0)>0 then return false end
    st.nativeGlassPreparedFrame=nil
    if not initialized or not visor or activeEnableMode~=1 or not sim
        or not r.RAIN_VISOR_LAYER or not r.RAIN_VISOR_SCENE_STACK then return false end
    if not st.nativeGlass then
        local factory,err=st.loadRuntimeModule('native_glass_occlusion.lua')
        if not factory then st.visorLayer.err=err;return false end
        st.nativeGlass=factory({owner=function() return visor end,
            localFrame=function() return st.nativeGlassLocalFrame() end,
            editor=function(name) return st.visorLayerEditor(name) end,captureUpdate=st.captureUpdate})
    end
    local w=math.max(1,st.mainTargetWidth or sim.windowWidth or 1280)
    local h=math.max(1,st.mainTargetHeight or sim.windowHeight or 720)
    local ok,result=pcall(st.measure,'Native glass mask',st.nativeGlass.update,st.nativeGlass,w,h)
    if not ok or result==false then
        st.visorLayer.err=not ok and tostring(result) or st.nativeGlass.error;return false
    end
    st.nativeGlassPreparedFrame=sim.frame;return true
end
render.onSceneReady(rainDynamicSceneCopyState.nativeGlassPrepare)
render.onSceneReady(function()
    local optics=rainDynamicSceneCopyState.cachedOptics
    -- E-1 (TRAIL_REVIEW3 section 131): CSP cloth shader on the fabric / balaclava -- material only, so it runs before the
    -- idle return below (the A/B toggle must also restore while the INT glass is hidden).
    -- 274: and before the optics switch: the material improvements stay with the optics off (release plan 2.3; the
    -- authored KN5 fabric / balaclava textures are slimmed and must never come back). Only CSP_CLOTH / CSP_BALAKLAVA off
    -- restores them.
    local okC,errC=pcall(optics.updateCspCloth,optics)
    if not okC then optics.cspError=tostring(errC) end
    -- 276: the bake / sun / probe also serve the H1 opening fill (housing material), kept with the optics off
    if not optics:bakeWanted() then
        if optics.mask or optics.hit then optics:dispose() end
        return
    end
    optics.pending=false
    -- PERF-8: bake / probe / native source feed only optics:draw, which returns before drawing for exactly this
    -- condition (visor_optics.lua st:draw) -> no updates (nothing disposed: showing the mesh resumes from the cache).
    local ed=rainDynamicSceneCopyState.e1SourceEditor('GLASS_INT_FX')
    if not ed or not ed.targetMesh or #ed.targetMesh~=1 or ed.visible==false then optics.idle=true;return end
    optics.idle=false
    local m=rainDynamicSceneCopyState.measure   -- PERF-6 probe (same helper as 'Native glass mask')
    -- 266f: from outside the eye stack is not drawn (263c), and the camera moves freely against the visor, so the bake
    -- key (eye in the helmet frame) changed every frame -> an endless rebake + probe. Paused (the cache is kept; going
    -- back inside rebakes once if the eye moved). H2 sun keeps running: with no fill draw it restores the engine sun.
    if rainDynamicSceneCopyState.eyeOutside then
        optics.status='Paused: eye outside the visor (bake kept; resumes inside)'
        local okS,errS=pcall(m,'E7/H2 sun visibility',optics.updateSunVis,optics)
        if not okS then pcall(optics.restoreNativeSun,optics);optics.sunVisStatus='H2 sun error: '..tostring(errS) end
        return
    end
    local ok,err=pcall(function() m('E7/bake',optics.updateBake,optics)
        m('E7/probe',optics.updateExternalProbe,optics) end)   -- PERF-13: measure adds CPU to the profile table
    -- H2a (TRAIL_REVIEW3 section 122): housing sun visibility; its own pcall so a failure leaves the engine sun restored
    local okS,errS=pcall(m,'E7/H2 sun visibility',optics.updateSunVis,optics)
    if not okS then pcall(optics.restoreNativeSun,optics);optics.sunVisStatus='H2 sun error: '..tostring(errS) end
    optics.error=not ok and ('Optics update: '..tostring(err)) or nil
end)

-- s53 scene stack: called from the in-scene drop callback.
-- All inner optics use a stable copy AFTER rain colour, before lens draws.
-- Never sample the live render target or the pre-rain tone snapshot here.
rainDynamicSceneCopyState.visorOpticsCapture = function(w, h, cached)
    local vl = rainDynamicSceneCopyState.visorLayer
    local r = cfg.RUNTIME
    -- R2h rim blur samples SampleLevel(lod <= ~2): 6 mips while the rim optics blur (section 101; was the legacy interior soft).
    local soft = r.RAIN_VISOR_LAYER_OPTICS
        and ((r.RAIN_VISOR_LAYER_RIM_CLIFF_BLUR or 1.93) > 0.05 or (r.RAIN_VISOR_LAYER_RIM_BLUR or 1.27) > 0.05)
    -- The rim optics own a fixed source and LOD policy, independent of cached E1.
    local slot = cached and 'cachedScene' or 'optics'
    local mips = cached and (math.floor(math.log(math.max(w,h))/math.log(2))+1) or soft and 6 or 1
    if not vl[slot..'Source'] or vl[slot..'W'] ~= w or vl[slot..'H'] ~= h or vl[slot..'Mips'] ~= mips then
        if vl[slot..'Source'] then vl[slot..'Source']:dispose() end
        vl[slot..'Source'] = ui.ExtraCanvas(vec2(w, h), mips, render.AntialiasingMode.None,
            render.TextureFormat.R16G16B16A16.Float)
        vl[slot..'Source']:setName(cached and 'Cached optics HDR source' or 'E2/E3 source (scene + rain)')
        vl[slot..'W'], vl[slot..'H'] = w, h
        vl[slot..'Mips'] = mips
    end
    local ok, err = pcall(rainDynamicSceneCopyState.measure, 'Glass/capture '..slot, function()   -- PERF-6 probe
        vl[slot..'Source']:copyFrom('dynamic::hdr')
        if mips > 1 and vl[slot..'Source']:mipsUpdate() == false then error('Optics MIP generation pending') end
    end)
    vl[slot..'Ready'] = ok
    if not ok then vl.err = 'post-rain optics capture: ' .. tostring(err); return nil end
    return vl[slot..'Source']
end
-- phase 'pre'  : housing (opaque, depth write) + glass items before rain
-- phase 'post' : glass items after rain (before the drop depth pass)
-- O1 (section 89): depth-only re-draw of the glass items that own their pixel, after the colour 'post' (same params, the
-- shader compiled with LAYER_DEPTH_CLAIM). The colour state is untouched (premultiplied 0 output).
rainDynamicSceneCopyState.visorLayerDepthClaim = function()
    local r=cfg.RUNTIME
    local vl=rainDynamicSceneCopyState.visorLayer
    if r.RAIN_VISOR_LAYER_DEPTH_CLAIM==false or not vl.defs or not vl.shader then return end
    local n=0
    render.setBlendMode(render.BlendMode.BlendPremultiplied)
    render.setDepthMode(render.DepthMode.Normal)
    for _,item in ipairs(vl.defs.glass) do
        local p=item.params
        if not item.rain and p and item.mesh and r['RAIN_VISOR_LAYER_DEPTH_CLAIM_'..item.mesh]==true then
            local e=rainDynamicSceneCopyState.visorLayerEditor(item.mesh)
            if e and e.targetMesh and #e.targetMesh>0 and e.visible~=false then
                local d=item.claimParams
                if not d or d.srcShader~=vl.shader then
                    d={srcShader=vl.shader,shader='#define LAYER_DEPTH_CLAIM 1\n'..vl.shader,transform='original',async=true}
                    item.claimParams=d
                end
                d.mesh=p.mesh;d.textures=p.textures;d.values=p.values
                p.values.gLayerDepthClaimA=r.RAIN_VISOR_LAYER_DEPTH_CLAIM_A or 0.1
                render.setCullMode(item.two and render.CullMode.None or render.CullMode.Back)
                e.targetMesh:setVisible(true,false)
                local ok,res=pcall(render.mesh,d)
                e.targetMesh:setVisible(false,false)
                if ok and res~=false then n=n+1 end
                if not ok then vl.claimErr=item.mesh..': '..tostring(res) end
            end
        end
    end
    vl.claimDrawn=n
    render.setDepthMode(render.DepthMode.ReadOnly)
end
-- V-D1b (docs/RAINFX_V2_TRAIL_REVIEW3.md section 148): the glass items of the 'post' stack (after the rain marker: drawn after
-- the defocus background B) once more with LAYER_VD_COVER -> their own alpha added into B of the visor-defocus G-buffer.
-- Same params as this frame's colour draw (like the O1 claim); no depth (housing in front is rejected by the defocus pass).
rainDynamicSceneCopyState.visorLayerCoverDraw = function()
    local vl=rainDynamicSceneCopyState.visorLayer
    if not vl.defs or not vl.shader then return 0 end
    local n,afterRain=0,false
    render.setBlendMode(render.BlendMode.BlendAdd)
    render.setDepthMode(render.DepthMode.Off)
    for _,item in ipairs(vl.defs.glass) do
        if item.rain then afterRain=true
        elseif afterRain and item.params and item.mesh then
            local p=item.params
            local e=rainDynamicSceneCopyState.visorLayerEditor(item.mesh)
            if e and e.targetMesh and #e.targetMesh>0 and e.visible~=false then
                local d=item.coverParams
                if not d or d.srcShader~=vl.shader then
                    d={srcShader=vl.shader,shader='#define LAYER_VD_COVER 1\n'..vl.shader,transform='original',async=true}
                    item.coverParams=d
                end
                d.mesh=p.mesh;d.textures=p.textures;d.values=p.values
                render.setCullMode(item.two and render.CullMode.None or render.CullMode.Back)
                e.targetMesh:setVisible(true,false)
                local ok,res=pcall(render.mesh,d)
                e.targetMesh:setVisible(false,false)
                if ok and res~=false then n=n+1 end
                if not ok then vl.coverErr=item.mesh..': '..tostring(res) end
            end
        end
    end
    render.setCullMode(render.CullMode.None)
    return n
end
rainDynamicSceneCopyState.visorSceneStack = function(phase)
    local r = cfg.RUNTIME
    if rainDynamicSceneCopyState.eyeOutside then return end   -- 263c
    if not r.RAIN_VISOR_SCENE_STACK then return end
    local vl = rainDynamicSceneCopyState.visorLayer
    local viewKey=rainDynamicSceneCopyState.renderViewKey();if not viewKey then return false end
    if not vl.shader then
        for _, sh in ipairs(shaders) do
            if sh.ID == 'RAINFXVISORLAYER' and sh.LOADED then vl.shader = sh.HLSL end
        end
        if not vl.shader then vl.status = 'shader not loaded'; return false end
    end
    vl.defs = vl.defs or rainDynamicSceneCopyState.visorLayerDefs()
    local st = rainDynamicSceneCopyState
    local src = vl.fallbackSourceViewKey==viewKey and vl.fallbackSource or 'dynamic::hdr'   -- LEGACY-3: v1 tone / geometry shots gone
    local sov = vl.sceneOv or {}
    vl.sceneOv = sov
    sov.src, sov.hdr = src, true
    sov.viewKey=viewKey
    local drawReady=true
    sov.w = math.max(1, st.mainTargetWidth or 1280)
    sov.h = math.max(1, st.mainTargetHeight or 720)
    if (phase=='pre' or phase=='post') and (not st.nativeGlass
        or st.nativeGlassPreparedFrame~=ac.getSim().frame) then
        vl.status='Waiting for scene-ready native mask';return false
    end
    -- GLASS-ORDER-1 (2026-11-06): the INT optics / E2/E3 captures are taken right before the first INT (kind 3) item,
    -- i.e. after everything drawn before it in 'post' -- with the EXT band now drawn first, the band is IN the capture
    -- and E2/E3 refract it like the rest of the scene (rev s55-s57 drew EXT last because the band was not in the
    -- capture). Same sources / formats as before; only the moment moves.
    local cachedSource
    local captured = false
    local function opticsCaptures(intVisible)
        captured = true
        if r.RAIN_VISOR_LAYER_OPTICS then
            vl.opticsReady=false
            -- section 252: the rim source = the V-D background (copied after 'pre', full mips) -> one full-res copy less.
            -- That copy is taken before the RainFX2 water and the EXT band: inside the rim lens the refracted image has
            -- no drops / band. RIM_SRC_VD false = the own 'post' copy (scene + water + band, 6 mips).
            local vd = rainDynamicSceneCopyState.visorDefocus
            local opticsSource
            if r.RAIN_VISOR_LAYER_RIM_SRC_VD == true and vd.bgReady and vd.bg then
                opticsSource = vd.bg
                if vl.opticsSource then vl.opticsSource:dispose(); vl.opticsSource = nil; vl.opticsMips = nil end
            else
                opticsSource = rainDynamicSceneCopyState.visorOpticsCapture(sov.w, sov.h)
            end
            vl.opticsReady=opticsSource~=nil
            if opticsSource then
                sov.src = opticsSource
            end
        end
        -- PERF-8: the cached snapshot feeds only the E7 composite, which draws nothing while GLASS_INT_FX is hidden
        if intVisible and rainDynamicSceneCopyState.cachedOptics:needsComposite() then
            -- section 247e: the E7 scene input = the V-D background (copied right after 'pre', the frame's first HDR copy).
            -- Read here in 'post', dynamic::hdr comes back black whatever the method (copyFrom or a shader pass, section
            -- 247d): diagnostics showed scene mean 0 and centre px 0 day and night -> ghost 0, auto pupil fed 0.
            local vd = rainDynamicSceneCopyState.visorDefocus
            if vd.bgReady and vd.bg then
                cachedSource = vd.bg; vl.cachedSourceMips = vd.mips or 1
                if vl.cachedSceneSource then
                    vl.cachedSceneSource:dispose(); vl.cachedSceneSource = nil; vl.cachedSceneReady = false
                end
            else
                -- Snapshot before E2/E3; cached blur never feeds transmitted colour. (V-D off: black in 'post', see above)
                cachedSource = rainDynamicSceneCopyState.visorOpticsCapture(sov.w, sov.h, true)
                vl.cachedSourceMips = vl.cachedSceneMips or 1
            end
        elseif vl.cachedSceneSource then
            vl.cachedSceneSource:dispose(); vl.cachedSceneSource = nil; vl.cachedSceneReady = false
        end
    end
    if phase == 'pre' then
        rainDynamicSceneCopyState.visorLayerSceneHide(true)
        render.setBlendMode(render.BlendMode.Opaque)
        render.setDepthMode(render.DepthMode.Normal)
        for _, item in ipairs(vl.defs.housing) do
            if rainDynamicSceneCopyState.visorLayerDrawItem(item, sov)==false then drawReady=false end
        end
        -- H1 opening fill (section 114): additive light through the opening on the native housing
        if r.RAIN_VISOR_LAYER_H1_FILL ~= false then   -- 276: independent of the cached optics switch
            local co = rainDynamicSceneCopyState.cachedOptics
            local okF, errF = pcall(rainDynamicSceneCopyState.measure, 'Glass/H1 opening fill', co.drawFill, co)
            co.fillError = not okF and tostring(errF) or nil
            render.setBlendMode(render.BlendMode.Opaque)
            render.setDepthMode(render.DepthMode.Normal)
        end
        -- E-A1 (section 169): additive sun on the E-1 housing where the engine shadow map is wrong
        if r.RAIN_VISOR_LAYER_EA1 == true and rainDynamicSceneCopyState.cachedOptics:bakeWanted() then   -- 276
            local co = rainDynamicSceneCopyState.cachedOptics
            local okA, errA = pcall(rainDynamicSceneCopyState.measure, 'Glass/E-A1 sun fill', co.drawSunFillEA1, co)
            if not okA then co.ea1Status = 'E-A1 error: ' .. tostring(errA) end
            render.setBlendMode(render.BlendMode.Opaque)
            render.setDepthMode(render.DepthMode.Normal)
        end
        -- E-A0 (section 165): engine shadow visibility debug, independent of H1
        if (r.RAIN_VISOR_LAYER_EA_DEBUG or 0) > 0 and r.RAIN_VISOR_OPTICS_ENABLED then
            local co = rainDynamicSceneCopyState.cachedOptics
            local okE, errE = pcall(co.drawEngineShadowDebug, co)
            co.eaStatus = not okE and ('E-A0 error: ' .. tostring(errE)) or co.eaStatus
            render.setBlendMode(render.BlendMode.Opaque)
            render.setDepthMode(render.DepthMode.Normal)
        end
    end
    local afterRain = false
    -- PERF-8 (2026-11-06; FX-off measurement: both captures still ran, ~0.06 ms GPU): visible = the same test
    -- visorLayerDrawItem uses before drawing anything (editor, target mesh, Visible).
    local function itemVisible(it)
        local e = it.mesh and rainDynamicSceneCopyState.visorLayerEditor(it.mesh)
        return (e and e.targetMesh and #e.targetMesh > 0 and e.visible ~= false) and true or false
    end
    for gi, item in ipairs(vl.defs.glass) do
        if item.rain then
            afterRain = true
        elseif (phase == 'pre' and not afterRain) or (phase == 'post' and afterRain) then
            if phase == 'post' and item.kind == 3 and not captured then   -- GLASS-ORDER-1
                -- PERF-8: the optics capture is sov.src for this item and every item after it in 'post' (EXT under
                -- RAIN_VISOR_LAYER_EXT_LAST); with none of them visible nothing reads it -> no capture.
                local intVisible = itemVisible(item)
                local consumer = intVisible
                for gj = gi + 1, #vl.defs.glass do
                    local it = vl.defs.glass[gj]
                    if not consumer and not it.rain and itemVisible(it) then consumer = true end
                end
                if consumer then
                    opticsCaptures(intVisible)
                else
                    captured = true
                    vl.opticsReady = true   -- not needed: keeps the stack 'drawn' (postViewKey) exactly as when captured
                    if vl.cachedSceneSource then
                        vl.cachedSceneSource:dispose(); vl.cachedSceneSource = nil; vl.cachedSceneReady = false
                    end
                end
            end
            render.setBlendMode(render.BlendMode.BlendPremultiplied)
            render.setDepthMode(render.DepthMode.ReadOnly)
            if not (phase == 'post' and not vl.opticsReady and item.kind == 3 and r.RAIN_VISOR_LAYER_OPTICS) then
                -- section 210: per-item time of the 'post' layers (profiling only)
                if (phase == 'post' and st.measure('Glass/post item '..tostring(item.mesh),rainDynamicSceneCopyState.visorLayerDrawItem,item,sov)
                    or phase ~= 'post' and rainDynamicSceneCopyState.visorLayerDrawItem(item, sov))==false then drawReady=false end
                if phase == 'post' and itemVisible(item) then   -- section 179: something drawn after the V-D background
                    local vd = rainDynamicSceneCopyState.visorDefocus
                    vd.afterBg = (vd.afterBg or 0) + 1
                end
            else drawReady=false
            end
            if phase=='post' and item.kind==3 and cachedSource and vl.cachedCompositeViewKey~=viewKey then
                local before=rainDynamicSceneCopyState.cachedOptics.draws
                local ok,err=pcall(function() return rainDynamicSceneCopyState.measure('Glass/E7 composite',rainDynamicSceneCopyState.cachedOptics.draw,rainDynamicSceneCopyState.cachedOptics,cachedSource,(vl.cachedSourceMips or 1)-1) end)
                if not ok then rainDynamicSceneCopyState.cachedOptics.error='Optics composite: '..tostring(err) end
                if ok and rainDynamicSceneCopyState.cachedOptics.draws>before then vl.cachedCompositeViewKey=viewKey end
            end
        end
    end
    if phase == 'post' then rainDynamicSceneCopyState.e1SurfaceDraw('final') end
    if phase == 'post' then st.measure('Glass/depth claim (O1)',rainDynamicSceneCopyState.visorLayerDepthClaim) end
    -- state the rain draw / depth pass expect
    render.setBlendMode(render.BlendMode.BlendAccurate)
    render.setDepthMode(render.DepthMode.ReadOnly)
    render.setCullMode(render.CullMode.None)
    vl.status = drawReady and 'scene stack drawn' or 'Glass shader/source preparing'
    if not drawReady then return false end
    vl.err=nil
    vl[phase=='pre' and 'preFrame' or 'postFrame']=ac.getSim().frame
    vl[phase=='pre' and 'preViewKey' or 'postViewKey']=viewKey
    return true
end

-- Glass and the routing test also draw while rain initialization/compilation
-- is pending or rain is off. Their geometry does not depend on rain atlases.
-- V-D0 WHOLE-VISOR DEFOCUS (docs/RAINFX_V2_TRAIL_REVIEW3.md sections 139-142, roadmap 8): after every visor layer and the
-- depth writes (RainFX2 water depth, O1 claim), copy the composed HDR frame and redraw the GLASS_INT_FX pixels with an
-- image-space gather (shaders/visorDefocus.hlsl): engine-DOF-like result, our thin-lens CoC (A, zf, gain), the INT rim lens
-- body excluded. Called at the end of the visor path (glassFrame).
rainDynamicSceneCopyState.visorDefocus = {}
-- V-D0b (section 143): 'dynamic::depth' read from a Lua shader is the depth BEFORE the transparent stage -- the water
-- depth pass / O1 claim (written in it) were invisible to V-D0 (game: only the opaque rubber band classified near). The visor
-- content is therefore the DIFFERENCE between the composed frame and this copy taken right after the 'pre' stack.
rainDynamicSceneCopyState.vdCanvas = function(st,key,w,h)   -- field, not a local: the main chunk is at the 200-local limit
    if st[key] and (st[key..'W']~=w or st[key..'H']~=h) then st[key]:dispose();st[key]=nil end
    if not st[key] then
        st.mips=math.floor(math.log(math.max(w,h))/math.log(2))+1
        st[key]=ui.ExtraCanvas(vec2(w,h),st.mips,render.AntialiasingMode.None,render.TextureFormat.R16G16B16A16.Float)
        st[key]:setName('V-D0 '..key);st[key..'W']=w;st[key..'H']=h
    end
    return st[key]
end
-- section 177-178: V-D is the helmet camera's lens. The visor rig stays attached to the camera in other camera modes, where
-- the pass treated the view as seen from inside the helmet (blurred visor surroundings). Each camera CSP distinguishes
-- (ac.CameraMode, and ac.DrivableCamera inside Drivable) has its own switch RAIN_VISOR_LAYER_VD_CAM_<KEY>; cockpit only by default.
rainDynamicSceneCopyState.vdCameras = {
    {'COCKPIT', 'Cockpit (first person)', 0}, {'CAR', 'Car (F6)', 1},
    {'CHASE', 'Drivable: chase', 2, 0}, {'CHASE2', 'Drivable: chase 2', 2, 1}, {'BONNET', 'Drivable: bonnet', 2, 2},
    {'BUMPER', 'Drivable: bumper', 2, 3}, {'DASH', 'Drivable: dash', 2, 4},
    {'TRACK', 'Track (replay)', 3}, {'HELICOPTER', 'Helicopter (moving replay)', 4},
    {'ONBOARD_FREE', 'On-board free (F5)', 5}, {'FREE', 'Free (F7)', 6},
    {'IMAGE_GENERATOR', 'Image generator', 8}, {'START', 'Start', 9}, {'OTHER', 'Other / unknown', -1},
}
rainDynamicSceneCopyState.vdCameraEntry = function()
    local sim = ac.getSim()
    if not sim then return nil end
    local mode = tonumber(sim.cameraMode)
    local drivable = tonumber(sim.driveableCameraMode)
    for _, c in ipairs(rainDynamicSceneCopyState.vdCameras) do
        if c[3] == mode and (c[4] == nil or c[4] == drivable) then return c end
    end
    return rainDynamicSceneCopyState.vdCameras[#rainDynamicSceneCopyState.vdCameras]
end
rainDynamicSceneCopyState.vdCameraOk = function()
    local c = rainDynamicSceneCopyState.vdCameraEntry()
    if not c then return true end
    return cfg.RUNTIME['RAIN_VISOR_LAYER_VD_CAM_' .. c[1]] == true
end
rainDynamicSceneCopyState.visorDefocusCaptureBg = function(viewKey)
    local st=rainDynamicSceneCopyState.visorDefocus
    if cfg.RUNTIME.RAIN_VISOR_LAYER_VD~=true then
        if st.bg then st.bg:dispose();st.bg=nil end
        return
    end
    if not rainDynamicSceneCopyState.vdCameraOk() then st.bgReady=false;return end
    if viewKey and st.bgViewKey==viewKey then return end
    local size=render.getRenderTargetSize()
    local bg=rainDynamicSceneCopyState.vdCanvas(st,'bg',math.floor(size.x),math.floor(size.y))
    if bg:copyFrom('dynamic::hdr')==false or bg:mipsUpdate()==false then st.bgReady=false;return end
    st.bgReady=true;st.bgViewKey=viewKey
    st.afterBg=0   -- section 179: draws after B (post glass, water, E1 test); 0 at the defocus -> S = B, no second copy
end
-- V-D1a (section 146): SCREEN-SPACE pass. INT_FX is one glass region; drawing the defocus on it cut the lower fabric
-- housing at the INT footprint (section 145). After the composed copy (S) the HDR target is borrowed as a visor G-buffer
-- (cleared, GLASS_RAINFX then GLASS_INT_FX write R = visor distance, G = rim lens body), copied, and the fullscreen pass
-- rewrites the whole frame from S. If the pass cannot draw (async compile) the frame is restored from S.
rainDynamicSceneCopyState.visorDefocus.clearShader='float4 main(PS_IN pin) { return float4(0.0, 0.0, 0.0, gVDInvSize.x * 0.0); }'
rainDynamicSceneCopyState.visorDefocus.restoreShader='float4 main(PS_IN pin) { return float4(txVDSource.SampleLevel(samPointClamp, pin.PosH.xy * gVDInvSize, 0).rgb, 1.0); }'
-- V-D EVAL (docs/RAINFX_V2_TRAIL_REVIEW3.md section 207): tools to judge V-D savings before building them.
-- (1) stage timings: 'RealVisor/V-D/...' Render Stats entries (performance profiling on)
-- (2) hybrid class shares: VD_CLASS_STATS on a 48 x 27 grid (4 x 4 samples per block), read back at 2 Hz; debug 7 = the map
-- (3) A/B: the frame's V-D result copied (reference), the same gather with candidate settings into a canvas (candidate),
--     relative difference per region (housing / scene vs visor) at 2 Hz; debug 8 = difference, debug 9 = candidate
rainDynamicSceneCopyState.vdEvalCanvas = function(st,key,w,h,fmt,name)
    if st[key] and (st[key..'W']~=w or st[key..'H']~=h) then st[key]:dispose();st[key]=nil end
    if not st[key] then
        st[key]=ui.ExtraCanvas(vec2(w,h),1,render.AntialiasingMode.None,fmt)
        st[key]:setName(name);st[key..'W']=w;st[key..'H']=h
    end
    return st[key]
end
rainDynamicSceneCopyState.vdEval = function(st,p,w,h)
    local r=cfg.RUNTIME
    local M=rainDynamicSceneCopyState.measure
    local mk=rainDynamicSceneCopyState.vdEvalCanvas
    local f32=render.TextureFormat.R32G32B32A32.Float
    local v=p.values
    local now=os.clock()
    if r.RAIN_VISOR_LAYER_VD_EVAL_CLASS==true and not st.clsBusy and (not st.clsT or now-st.clsT>=.5) then
        st.clsT=now
        local c=mk(st,'clsC',48,27,f32,'V-D eval class stats')
        local cp=st.clsParams
        if not cp then cp={async=true,blendMode=render.BlendMode.Opaque,shader='#define VD_CLASS_STATS 1\n'..st.shader,textures={}};st.clsParams=cp end
        cp.values=v;cp.textures.txVDGeom=st.gb;cp.textures.txVDDepth='dynamic::depth'
        if M('V-D/eval class stats',function() return c:updateWithShader(cp) end)~=false then
            st.clsBusy=true
            c:accessData(function(err,data)
                st.clsBusy=false
                if err or not data then st.clsErr=tostring(err or 'no data');return end
                local t,s=rgbm(),{0,0,0,0}
                for y=0,26 do for x=0,47 do
                    data:colorTo(t,x,y);s[1]=s[1]+t.rgb.r;s[2]=s[2]+t.rgb.g;s[3]=s[3]+t.rgb.b;s[4]=s[4]+t.mult
                end end
                data:dispose()
                local n=48*27
                st.cls={half=s[1]/n,full=s[2]/n,cheap=s[3]/n,edge=s[4]/n,t=os.clock()};st.clsErr=nil
            end)
        else st.clsErr='class pass pending' end
    end
    if r.RAIN_VISOR_LAYER_VD_AB~=true then
        for _,k in ipairs({'abRef','abCand'}) do if st[k] then st[k]:dispose();st[k]=nil end end
        return
    end
    local hdr=render.TextureFormat.R16G16B16A16.Float
    local ref,cand=mk(st,'abRef',w,h,hdr,'V-D eval A/B reference'),mk(st,'abCand',w,h,hdr,'V-D eval A/B candidate')
    if M('V-D/eval A/B reference copy',function() return ref:copyFrom('dynamic::hdr') end)==false then st.abErr='reference copy failed';return end
    local ap=st.abParams
    if not ap then ap={async=true,blendMode=render.BlendMode.Opaque,shader=st.shader,textures={},values={}};st.abParams=ap end
    for k,x in pairs(v) do ap.values[k]=x end
    for k,x in pairs(p.textures) do ap.textures[k]=x end
    ap.values.gVDDebug=0
    ap.values.gVDTaps=math.floor((r.RAIN_VISOR_LAYER_VD_AB_TAPS or 12)+.5)
    ap.values.gVDLodBias=r.RAIN_VISOR_LAYER_VD_AB_LOD_BIAS or 0
    if M('V-D/eval A/B candidate gather',function() return cand:updateWithShader(ap) end)==false then st.abErr='candidate pass pending';return end
    st.abErr=nil
    if not st.abBusy and (not st.abT or now-st.abT>=.5) then
        st.abT=now
        local sc=mk(st,'abS',64,18,f32,'V-D eval A/B difference')
        local dp=st.abDiffParams
        if not dp then dp={async=true,blendMode=render.BlendMode.Opaque,shader='#define VD_DIFF_STATS 1\n'..st.shader,textures={}};st.abDiffParams=dp end
        dp.values=v
        dp.textures.txVDRef=ref;dp.textures.txVDCand=cand;dp.textures.txVDGeom=st.gb;dp.textures.txVDDepth='dynamic::depth'
        if M('V-D/eval A/B difference stats',function() return sc:updateWithShader(dp) end)~=false then
            st.abBusy=true
            local cTaps,cBias=ap.values.gVDTaps,ap.values.gVDLodBias
            sc:accessData(function(err,data)
                st.abBusy=false
                if err or not data then st.abErr=tostring(err or 'no data');return end
                local t=rgbm()
                local sH,nH,sV,nV,oH,oV,mH,mV=0,0,0,0,0,0,0,0
                for y=0,17 do
                    for x=0,31 do data:colorTo(t,x,y);sH,nH,sV,nV=sH+t.rgb.r,nH+t.rgb.g,sV+t.rgb.b,nV+t.mult end
                    for x=32,63 do data:colorTo(t,x,y);oH,oV=oH+t.rgb.r,oV+t.rgb.g;mH,mV=math.max(mH,t.rgb.b),math.max(mV,t.mult) end
                end
                data:dispose()
                st.ab={meanH=nH>0 and sH/nH or 0,meanV=nV>0 and sV/nV or 0,overH=nH>0 and oH/nH or 0,overV=nV>0 and oV/nV or 0,
                    maxH=mH,maxV=mV,shareV=(nH+nV)>0 and nV/(nH+nV) or 0,taps=cTaps,bias=cBias,t=os.clock()}
            end)
        end
    end
    if v.gVDDebug==8 or v.gVDDebug==9 then   -- the frame shows the difference / the candidate (reference already copied)
        local vp=st.abViewParams
        if not vp then vp={async=true,blendMode=render.BlendMode.Opaque,depthMode=render.DepthMode.Off,shader='#define VD_DIFF_VIEW 1\n'..st.shader,textures={}};st.abViewParams=vp end
        -- the shared helpers above main (vdLinearDepth / vdPixel) name txVDDepth and txVDGeom: every variant needs them bound
        vp.values=v;vp.textures.txVDRef=ref;vp.textures.txVDCand=cand;vp.textures.txVDGeom=st.gb;vp.textures.txVDDepth='dynamic::depth'
        render.fullscreenPass(vp)
    end
end
rainDynamicSceneCopyState.vdEvalUI = function(ck,sl)
    local r=cfg.RUNTIME;local st=rainDynamicSceneCopyState.visorDefocus
    ui.text('  V-D evaluation (section 207; stage timings: RealVisor/V-D/* in Render Stats with performance profiling on)')
    ck('    hybrid class shares (half-res candidates; debug 7 = class map)', 'RAIN_VISOR_LAYER_VD_EVAL_CLASS')
    if r.RAIN_VISOR_LAYER_VD_EVAL_CLASS==true or (r.RAIN_VISOR_LAYER_VD_DEBUG or 0)>=6.5 then
        sl('    half-res candidate: own CoC at least (px)', 'RAIN_VISOR_LAYER_VD_HALF_MIN_PX', 1.0, 5.0, '%.1f')
        sl('    class boundary reach (px)', 'RAIN_VISOR_LAYER_VD_HALF_EDGE_PX', 1.0, 4.0, '%.1f')
    end
    local c=st.cls
    if r.RAIN_VISOR_LAYER_VD_EVAL_CLASS==true and c then
        local now=1-c.cheap
        local hyb=c.full+c.edge+c.half/4
        ui.textWrapped(string.format('    pixels: half candidates %.1f %% | full %.1f %% | boundary (full) %.1f %% | cheap %.1f %%  -> gather work hybrid / now = %.0f %% (upsample / composite not counted)%s',
            c.half*100,c.full*100,c.edge*100,c.cheap*100,now>0 and 100*hyb/now or 0,st.clsErr and (' | '..st.clsErr) or ''))
    elseif r.RAIN_VISOR_LAYER_VD_EVAL_CLASS==true then ui.text('    '..(st.clsErr or 'waiting for the first read')) end
    ck('    A/B candidate (a second gather into a canvas: extra cost while on; debug 8 = difference, 9 = candidate)', 'RAIN_VISOR_LAYER_VD_AB')
    if r.RAIN_VISOR_LAYER_VD_AB==true then
        sl('    candidate taps', 'RAIN_VISOR_LAYER_VD_AB_TAPS', 4.0, 48.0, '%.0f')
        sl('    candidate mip bias', 'RAIN_VISOR_LAYER_VD_AB_LOD_BIAS', -1.0, 2.0, '%.2f')
        sl('    visible difference threshold (relative)', 'RAIN_VISOR_LAYER_VD_AB_THR', 0.005, 0.1, '%.3f')
        sl('    debug 8 gain', 'RAIN_VISOR_LAYER_VD_AB_GAIN', 1.0, 100.0, '%.0f')
        local a=st.ab
        if a then
            ui.textWrapped(string.format('    candidate %d taps, mip bias %.2f | housing / scene: mean %.2f %%, over threshold %.2f %%, max %.1f %% | visor (%.0f %% of samples): mean %.2f %%, over %.2f %%, max %.1f %%%s',
                a.taps,a.bias,a.meanH*100,a.overH*100,a.maxH*100,a.shareV*100,a.meanV*100,a.overV*100,a.maxV*100,st.abErr and (' | '..st.abErr) or ''))
        else ui.text('    '..(st.abErr or 'waiting for the first read')) end
    end
    if st.evalErr then ui.textColored('    eval error: '..st.evalErr,rgbm(1,.4,.3,1)) end
end
rainDynamicSceneCopyState.visorDefocusDraw = function(viewKey)
    local st=rainDynamicSceneCopyState.visorDefocus
    local r=cfg.RUNTIME
    if r.RAIN_VISOR_LAYER_VD~=true then
        for _,k in ipairs({'src','bg','gb'}) do if st[k] then st[k]:dispose();st[k]=nil end end
        st.status='V-D off';return
    end
    if not rainDynamicSceneCopyState.vdCameraOk() then
        local c=rainDynamicSceneCopyState.vdCameraEntry()
        st.status='V-D paused: off for this camera ('..(c and c[2] or '?')..')';st.bgReady=false;return
    end
    if viewKey and st.viewKey==viewKey then return end
    local eR=rainDynamicSceneCopyState.e1SourceEditor('GLASS_RAINFX')
    local eI=rainDynamicSceneCopyState.e1SourceEditor('GLASS_INT_FX')
    -- section 162: the defocus is the camera lens, not a glass layer -- the overlay "Visible" checkboxes (debug hiding of
    -- RAINFX / INT) must not switch it off, so only a loaded mesh is required here
    local function usable(e) return e and e.targetMesh and #e.targetMesh>0 end
    if not usable(eR) and not usable(eI) then st.status='V-D1a: no visor mesh (GLASS_RAINFX / GLASS_INT_FX)';return end
    local size=render.getRenderTargetSize();local w,h=math.floor(size.x),math.floor(size.y)
    local mk=rainDynamicSceneCopyState.vdCanvas
    mk(st,'gb',w,h)
    if not st.bgReady or not st.bg or st.bgW~=w then st.status='V-D1a: background copy pending';return end
    -- section 179: with every 'post' layer hidden (EXT / INT / RAINFX) nothing is drawn after B, yet the second
    -- copyFrom('dynamic::hdr') came back black (debug 4 = |S - B| x 4 showed the whole scene, debug 0 black). S is B then.
    local srcTex,srcNote
    if (st.afterBg or 0)==0 then
        srcTex=st.bg;srcNote='S = B'
        if st.src then st.src:dispose();st.src=nil end
    else
        mk(st,'src',w,h)
        if rainDynamicSceneCopyState.measure('V-D/source copy+mips',function()   -- section 207: stage timings (profiling on)
            return st.src:copyFrom('dynamic::hdr')~=false and st.src:mipsUpdate()~=false end)==false then st.status='V-D1a: copy pending';return end
        srcTex=st.src;srcNote='S copied'
    end
    if not st.shader then
        local f=assert(io.open(appFolder..'/shaders/visorDefocus.hlsl','rb'));st.shader=f:read('*a');f:close()
    end
    local sim=ac.getSim()
    local p=st.params
    if not p then
        p={async=true,blendMode=render.BlendMode.Opaque,depthMode=render.DepthMode.Off,shader=st.shader,textures={},values={}}
        st.params=p
        st.gParams={transform='original',async=true,shader='#define VD_GBUFFER 1\n'..st.shader,textures={},values={}}
        st.clearParams={async=false,blendMode=render.BlendMode.Opaque,depthMode=render.DepthMode.Off,shader=st.clearShader,textures={},values={gVDInvSize=vec2(1,1)}}
        st.restoreParams={async=false,blendMode=render.BlendMode.Opaque,depthMode=render.DepthMode.Off,shader=st.restoreShader,
            textures={txVDSource=false},values={gVDInvSize=vec2(1,1)}}
    end
    local v=p.values
    v.gVDInvSize=vec2(1/w,1/h)
    v.gVDNear=sim.cameraClipNear or .0035;v.gVDFar=sim.cameraClipFar or 30000
    v.gVDReversed=r.RAIN_GLASS_DEPTH_REVERSED and 1 or 0
    v.gVDApertureMM=r.RAIN_VISOR_LAYER_VD_APERTURE_MM or 1.2
    v.gVDFocusM=r.RAIN_VISOR_LAYER_VD_FOCUS_M or .12
    v.gVDFocalPx=.5*h/math.tan(math.rad(sim.cameraFOV)*.5)
    v.gVDGain=r.RAIN_VISOR_LAYER_VD_GAIN or 1
    v.gVDMaxPx=r.RAIN_VISOR_LAYER_VD_MAX_PX or 48
    v.gVDTaps=math.floor((r.RAIN_VISOR_LAYER_VD_TAPS or 12)+.5)
    v.gVDNearSlack=r.RAIN_VISOR_LAYER_VD_NEAR_SLACK or 1.5
    v.gVDOpenNearM=r.RAIN_VISOR_LAYER_VD_OPEN_NEAR_M or 0.45   -- section 176
    v.gVDMaxLod=st.mips-1
    -- section 141: exclusion only exists while the INT rim optics are drawn (same step width as the rim shader)
    v.gVDRimOn=(r.RAIN_VISOR_LAYER_OPTICS~=false and r.RAIN_VISOR_LAYER_VD_EXCLUDE_RIM~=false) and 1 or 0
    v.gVDCover=r.RAIN_VISOR_LAYER_VD_COVER or 0.25
    v.gVDDebug=math.floor((r.RAIN_VISOR_LAYER_VD_DEBUG or 0)+.5)
    v.gVDLodBias=0   -- section 207: the A/B candidate's mip bias; the frame's own pass keeps 0
    v.gVDHalfMinPx=r.RAIN_VISOR_LAYER_VD_HALF_MIN_PX or 3
    v.gVDHalfEdgePx=r.RAIN_VISOR_LAYER_VD_HALF_EDGE_PX or 2
    v.gVDStatsSize=vec2(48,27)
    v.gVDDiffThr=r.RAIN_VISOR_LAYER_VD_AB_THR or .02
    v.gVDDiffGain=r.RAIN_VISOR_LAYER_VD_AB_GAIN or 20
    local rp=st.restoreParams
    rp.textures.txVDSource=srcTex;rp.values.gVDInvSize=v.gVDInvSize
    local function finish(status)
        render.setBlendMode(render.BlendMode.BlendAccurate)
        render.setDepthMode(render.DepthMode.ReadOnly)
        st.status=status
    end
    -- 1. borrow the HDR target: clear, visor G-buffer (RAINFX = outer surface with the drops; INT over it: rim lens body)
    local gDrawn,gErr=0,nil
    rainDynamicSceneCopyState.measure('V-D/G-buffer meshes',function()   -- section 207: stage timings
        render.fullscreenPass(st.clearParams)
        render.setBlendMode(render.BlendMode.Opaque)
        render.setDepthMode(render.DepthMode.Off)
        render.setCullMode(render.CullMode.None)
        local g=st.gParams
        g.textures.txVDRim=appFolder..'/texture/GLASS/FX/int_rim.dds'
        g.values.gVDRimStepTex=r.RAIN_VISOR_LAYER_RIM_STEP_TEX or .86
        for _,item in ipairs({{eR,0},{eI,1}}) do
            local e=item[1]
            if usable(e) then
                g.mesh=e.targetMesh;g.values.gVDGRim=item[2]*v.gVDRimOn
                e.targetMesh:setVisible(true,false)
                local ok,res=pcall(render.mesh,g)
                e.targetMesh:setVisible(false,false)
                if ok and res~=false then gDrawn=gDrawn+1 elseif not ok then gErr=tostring(res) end
            end
        end
    end)
    -- V-D1b (section 148): real coverage (B) / surface scatter kept sharp (G) from the layers drawn after B, added
    local nCover=rainDynamicSceneCopyState.measure('V-D/cover layers',rainDynamicSceneCopyState.visorLayerCoverDraw)
    local rfx2=rainDynamicSceneCopyState.rainfx2Active()
    local water='off'
    if rfx2 then
        local okW,resW=pcall(rainDynamicSceneCopyState.measure,'Glass/V-D cover RainFX2',rfx2.draw,rfx2,st.src,viewKey,'cover')
        water=okW and (resW==true and 'drawn' or 'pending') or ('error '..tostring(resW))
    end
    -- the water coverage decides the mode: without it (legacy drops, RainFX2 off / compiling) the V-D0c estimate stays
    v.gVDCoverMode=water=='drawn' and 1 or 0
    render.setBlendMode(render.BlendMode.Opaque)
    render.setDepthMode(render.DepthMode.Off)
    -- V-D1f (section 157): coverage mips -- the layer is gathered from mip-prefiltered S / B, its coverage must be averaged alike
    local gOk=gDrawn>0 and rainDynamicSceneCopyState.measure('V-D/G-buffer copy+mips',function()
        return st.gb:copyFrom('dynamic::hdr')~=false and st.gb:mipsUpdate()~=false end)
    -- 2. the defocus pass rewrites the whole frame; otherwise put S back
    local ok,res=false,false
    if gOk then
        p.textures.txVDSource=srcTex;p.textures.txVDBack=st.bg;p.textures.txVDGeom=st.gb
        p.textures.txVDDepth='dynamic::depth'
        ok,res=pcall(rainDynamicSceneCopyState.measure,'V-D/gather',render.fullscreenPass,p)
    end
    if not ok or res==false then
        render.fullscreenPass(rp)
        st.bgReady=false
        finish(not ok and gOk and ('V-D1b error: '..tostring(res)) or gErr and ('V-D1b G-buffer error: '..gErr)
            or 'V-D1f: shader compiling (frame restored)')
        return
    end
    st.viewKey=viewKey
    st.bgReady=false   -- the next view captures its own background
    do   -- section 207: evaluation tools (off by default); never let them break the frame
        local okE,errE=pcall(rainDynamicSceneCopyState.vdEval,st,p,w,h)
        st.evalErr=not okE and tostring(errE) or nil
    end
    finish(string.format('V-D1f: drawn (%s) | G-buffer %d mesh(es), cover %d layer(s), water %s (%s) | A %.2f mm, focus %.3f m, gain %.2f, max %.0f px, %d taps, f %.0f px',
        srcNote,gDrawn,nCover,water,v.gVDCoverMode>0 and 'real coverage' or 'estimated coverage',
        v.gVDApertureMM,v.gVDFocusM,v.gVDGain,v.gVDMaxPx,v.gVDTaps,v.gVDFocalPx))
end
-- Rain-off/pending glass (and 263d the outside view) gets a stable copy of the current frame (+ mips), once per view.
rainDynamicSceneCopyState.glassFallbackSource = function(viewKey,sim)
    local st=rainDynamicSceneCopyState
    local vl=st.visorLayer
    if vl.fallbackSourceViewKey~=viewKey then
        local w,h=st.mainTargetWidth,st.mainTargetHeight
        if not vl.fallbackSource or vl.fallbackW~=w or vl.fallbackH~=h then
            if vl.fallbackSource then vl.fallbackSource:dispose() end
            vl.fallbackSource=ui.ExtraCanvas(vec2(w,h),math.floor(math.log(math.max(w,h))/math.log(2))+1,
                render.AntialiasingMode.None,render.TextureFormat.R16G16B16A16.Float)
            vl.fallbackSource:setName('Glass rain-off/pending source')
            vl.fallbackW,vl.fallbackH=w,h
        end
        -- PERF-6 probe: profiling-only Render Stats entries (st.measure is a plain call when profiling is off)
        if st.measure('Glass/fallback copy+mips',function()
            return vl.fallbackSource:copyFrom('dynamic::hdr')~=false and vl.fallbackSource:mipsUpdate()~=false
        end)==false then error('Glass source pending') end
        vl.fallbackSourceFrame=sim.frame;vl.fallbackSourceViewKey=viewKey
    end
end
rainDynamicSceneCopyState.glassFrame = function()   -- LEGACY-1: was glassFallback
    local st=rainDynamicSceneCopyState;local r=cfg.RUNTIME;local sim=ac.getSim()
    if (st.offscreenCaptureActive or 0)>0 then return end
    if not initialized or not visor or activeEnableMode~=1 or not sim
        or not r.RAIN_VISOR_LAYER or not r.RAIN_VISOR_SCENE_STACK then return end
    local size=render.getRenderTargetSize()
    st.mainTargetWidth,st.mainTargetHeight=math.floor(size.x),math.floor(size.y)
    local viewKey=st.renderViewKey();if not viewKey then return end
    -- 263d: eye outside the visor -> no eye stack (263c), but the rain on the visor stays: exterior tint first (the drops
    -- refract the tinted visor behind them), then the frame copy and RainFX2 colour + depth. Once per view.
    if st.eyeOutside then
        local vl=st.visorLayer
        if vl.outsideViewKey==viewKey then return end
        vl.outsideViewKey=viewKey
        local okT,errT=pcall(st.tintExtDraw,false)
        if not okT then st.tintExt.status='error: '..tostring(errT) end
        st.tintExt.viewKey=viewKey
        local rfx2=st.rainfx2Active()
        if not rfx2 then return end
        local ok,err=pcall(function()
            st.glassFallbackSource(viewKey,sim)
            local okR,errR=pcall(render.measure,'RainFX2 draw',rfx2.draw,rfx2,vl.fallbackSource,viewKey,false)
            if not okR then rfx2.err='Draw: '..tostring(errR) end
            local okD,errD=pcall(render.measure,'RainFX2 draw/depth',rfx2.draw,rfx2,vl.fallbackSource,viewKey,true)
            if not okD then rfx2.err='Depth: '..tostring(errD) end
        end)
        if not ok then vl.err='Glass outside: '..tostring(err) end
        return
    end
    if st.visorLayer.postViewKey~=viewKey then
        local ok,err=pcall(function()
            -- Rain-off/pending glass gets a stable current frame, rather than
            -- an old world capture or a read from its own live colour target.
            local vl=st.visorLayer
            st.glassFallbackSource(viewKey,sim)
            if st.visorLayer.preViewKey~=viewKey then st.measure('Glass/stack pre',st.visorSceneStack,'pre') end
            -- V-D0b (section 143): background for the difference layer = the frame after 'pre' (housing, COAT tint), before
            -- the water and the 'post' layers
            local okB,errB=pcall(st.measure,'Glass/V-D background',st.visorDefocusCaptureBg,viewKey)
            if not okB then st.visorDefocus.status='V-D0 background error: '..tostring(errB) end
            -- RainFX v2: water between glass 'pre' (housing, COAT) and 'post' (EXT band, INT).
            local rfx2=st.rainfx2Active()   -- PERF-1: off with the GLASS_RAINFX mesh (KN5 Visible)
            if rfx2 then   -- LIFE-1: a RainFX failure must never skip the glass 'post' stack (E2/E3, INT, EXT)
                local okR,errR=pcall(render.measure,'RainFX2 draw',rfx2.draw,rfx2,vl.fallbackSource,viewKey,false)
                if not okR then rfx2.err='Draw: '..tostring(errR) end
                st.visorDefocus.afterBg=(st.visorDefocus.afterBg or 0)+1   -- section 179: the water may be in S
            end
            st.measure('Glass/stack post',st.visorSceneStack,'post')
            -- Depth after 'post' so the same-surface EXT is not rejected; later car glass cannot blend over water.
            if rfx2 then local okD,errD=pcall(st.measure,'RainFX2 draw/depth',rfx2.draw,rfx2,vl.fallbackSource,viewKey,true);if not okD then rfx2.err='Depth: '..tostring(errD) end end
            -- V-D0 (section 142): last, after every visor layer and both depth writes
            local okV,errV=pcall(st.measure,'Glass/V-D defocus',st.visorDefocusDraw,viewKey)
            if not okV then st.visorDefocus.status='V-D0 error: '..tostring(errV) end
            -- R-1' (TRAIL_REVIEW3 section 215): E7 reflection composite after V-D (additive, the eye lens of its own)
            local okE,errE=pcall(st.cachedOptics.drawDeferred,st.cachedOptics)
            if not okE then st.cachedOptics.error='Optics composite (after V-D): '..tostring(errE) end
        end)
        if not ok then st.visorLayer.err='Glass frame: '..tostring(err) end
    end
    if r.RAIN_VISOR_LAYER_E1_SURFACE_TEST and st.e1SurfaceTest.viewKey~=viewKey then
        st.e1SurfaceDraw('slot');st.e1SurfaceDraw('final')
    end
end

-- RainFX v2 core (docs/RAINFX_V2_CORE.md). GPU cell-gather visor rain; replaces the
-- legacy RainFX path (removed: LEGACY-2, TRAIL_REVIEW3 section 265b).
rainDynamicSceneCopyState.rainfx2Get=function()
    local st=rainDynamicSceneCopyState
    if st.rainfx2==nil then
        local ok,core=pcall(dofile,appFolder..'/rainfx2/init.lua')
        if ok and type(core)=='function' then
            ok,core=pcall(core,{folder=appFolder,targetMesh=function() return rainTargetMesh end,
                surface=st.surface,maskPath=textureRainBoundaryMask,
                housingMask=function()   -- H-mask (section 59): housing-only coverage shot at the main view, or nil
                    -- 263e: from outside the housing is not in front of the water -- removing it erased the visor itself
                    -- (exterior tint, band) from the refraction source
                    if rainDynamicSceneCopyState.eyeOutside then return nil,'off: eye outside the visor' end
                    local hm=rainDynamicSceneCopyState.r2HousingMask
                    if not (hm and hm.ready and hm.shot) then return nil,hm and hm.status end
                    return hm.shot,hm.status,vec2(hm.w,hm.h)   -- H-mask3: colour alpha = covered
                end,
                eyeOutside=function() return rainDynamicSceneCopyState.eyeOutside==true end,   -- 263e
                surfaceOffset=cfg.RUNTIME.RAIN_GLASS_SURFACE_OFFSET_M or 0})
        end
        if ok and type(core)=='table' then st.rainfx2=core
        else
            st.rainfx2=false;st.rainfx2Error=tostring(core)
            ac.warn(appNameDebug..' RainFX v2 load failed: '..tostring(core))
        end
    end
    return st.rainfx2 or nil
end
-- PERF-1 / LIFE-1: RainFX v2 runs only while its mesh GLASS_RAINFX is Visible (KN5 tab). The on/off TRANSITION is done
-- in script.update (outside every render callback): hidden -> core:suspend() releases all its GPU resources; shown ->
-- core:resume() clears the error / cached draw state and the next simulate rebuilds everything (the visor starts dry).
-- Render callbacks only ask rainfx2Active(); nothing there can dispose / throw into the glass stack.
rainDynamicSceneCopyState.rainfx2Lifecycle=function()
    local st=rainDynamicSceneCopyState
    local core=st.rainfx2Get();if not core then return end
    local ed=st.visorLayerEditor and st.visorLayerEditor('GLASS_RAINFX')
    local want=(core.store and core.store.enabled) and ed~=nil and ed.visible~=false and true or false
    if want==st.rainfx2On then return end
    st.rainfx2On=want
    local ok,err=pcall(want and core.resume or core.suspend,core)
    if not ok then st.rainfx2LifeErr=tostring(err);ac.warn(appNameDebug..' RainFX v2 '..(want and 'resume' or 'suspend')..': '..tostring(err)) end
end
rainDynamicSceneCopyState.rainfx2Active=function()
    local st=rainDynamicSceneCopyState
    if not st.rainfx2On then return nil end
    local core=st.rainfx2
    if not core or not core:enabled() then return nil end
    return core
end
render.onSceneReady(function()
    local st=rainDynamicSceneCopyState
    if (st.offscreenCaptureActive or 0)>0 or (st.nativeCaptureActive or 0)>0 then return end
    if not initialized or not visor or activeEnableMode~=1 then return end
    local core=st.rainfx2Active();local sim=ac.getSim()
    if not core or not sim then return end
    local ok,err=pcall(render.measure,'RainFX2 sim',core.simulate,core,sim)
    if not ok then core.err='Simulate: '..tostring(err) end
end)
ac.onRelease(function()
    if rainDynamicSceneCopyState.rainfx2 then rainDynamicSceneCopyState.rainfx2:dispose() end
end)
-- LEGACY-1: the one driver of the glass stack (was 'glassFallback', also re-registered after the v1 drop callback,
-- which owned the stack on v1-prepared frames). Same registration position as before (first of the two).
render.on(cfg.RUNTIME.RAIN_GLASS_STACK_DRAW_AT_SMOKE and 'main.smoke'
    or (cfg.RUNTIME.RAIN_GLASS_STACK_DRAW_AT_TRACK and 'main.track.transparent' or 'main.root.transparent'),
    function() rainDynamicSceneCopyState.glassFrame() end)

------------------------------------------------------------
-- Initialize
------------------------------------------------------------

local function initializeScene()
    local startup=rainDynamicSceneCopyState
    if startup.sceneLoadPending then return false end
    if startup.sceneLoadError then return false end
    if not startup.sceneTreeReady then

    --------------------------------------------------------
    -- carsRoot
    --------------------------------------------------------

    carsRoot =
        ac.findNodes('carsRoot:yes')

    if not carsRoot
        or #carsRoot == 0 then

        ac.warn(            
            appNameDebug .. ' carsRoot not found'
        )

        return false
    end


    --------------------------------------------------------
    -- Driver Head Observation
    --------------------------------------------------------

    findDriverHeadAndNeck()


    --------------------------------------------------------
    -- Temporal Crash patches (v0.2.0 method)
    --------------------------------------------------------
    cameraAnchor = carsRoot:createBoundingSphereNode(
        'REALVISOR_CAMERA_ANCHOR',
        5.0
    )

    if cameraAnchor == nil then
        ac.warn(appNameDebug .. ' Camera anchor creation failed')
        return false
    end
    

    --------------------------------------------------------
    -- IMPORTANT
    --
    -- Use a normal node.
    --
    -- Previous version used a BoundingSphereNode.
    -- Rotation tracking did not work correctly in testing.
    --------------------------------------------------------

    cameraRoot = cameraAnchor:createNode(
            'REALVISOR_CAMERA_ROOT'
        )

    if not cameraRoot then
        ac.warn(
            appNameDebug .. ' Camera root creation failed'
        )

        return false
    end


    --------------------------------------------------------
    -- Local offset
    --------------------------------------------------------

    offsetNode =
        cameraRoot:createNode(
            'REALVISOR_OFFSET'
        )


    --------------------------------------------------------
    -- G-Force Motion
    --------------------------------------------------------

    motionNode =
        offsetNode:createNode(
            'REALVISOR_MOTION'
        )

    if not cameraRoot then
    ac.warn(
        appNameDebug .. ' Motion node creation failed'
    )

        return false
    end

    --------------------------------------------------------
    -- Scale
    --------------------------------------------------------

    scaleNode =
        motionNode:createNode(
            'REALVISOR_SCALE'
        )


    --------------------------------------------------------
    -- Model axis
    --------------------------------------------------------

    -- axisNode =
    --     scaleNode:createNode(
    --         'REALVISOR_AXIS'
    --     )

    axisPitchNode =
    scaleNode:createNode(
        'REALVISOR_AXIS_PITCH'
    )

    axisYawNode =
    axisPitchNode:createNode(
        'REALVISOR_AXIS_YAW'
    )

    axisRollNode =
    axisYawNode:createNode(
        'REALVISOR_AXIS_ROLL'
    )

    if not offsetNode
        or not scaleNode
        or not axisPitchNode 
        or not axisYawNode 
        or not axisRollNode then

        ac.warn(
            appNameDebug .. ' Transform hierarchy failed'
        )

        return false
    end


    --------------------------------------------------------
    -- Load KN5
    --------------------------------------------------------

    startup.sceneTreeReady=true
    end
    if not visor then
        startup.sceneLoadPending=true;startup.sceneLoadStarted=os.preciseClock()
        startup.sceneLoadStatus='Loading visor KN5 asynchronously'
        local owner=axisRollNode
        owner:loadKN5Async({filename=cfg.RUNTIME.MODEL_PATH,forceRenderableOn=true},function(err,loaded)
            if axisRollNode~=owner then if loaded then loaded:dispose() end;return end
            startup.sceneLoadPending=false
            startup.sceneLoadMS=(os.preciseClock()-startup.sceneLoadStarted)*1000
            if err or not loaded then
                startup.sceneLoadError=tostring(err or 'No model returned')
                startup.sceneLoadStatus='KN5 load failed: '..startup.sceneLoadError
                ac.warn(appNameDebug..' '..startup.sceneLoadStatus);return
            end
            visor=loaded;visor:setVisible(false,false)
            startup.sceneLoadStatus='KN5 ready; applying saved profile/materials'
            ac.log(appNameDebug..' Async KN5 ready in '..string.format('%.1f ms',startup.sceneLoadMS))
        end)
        return false
    end


    if visor and cfg.RUNTIME.RAIN_VISOR_MOTION_STENCIL >= 0.0 then
        visor:setMotionStencil(cfg.RUNTIME.RAIN_VISOR_MOTION_STENCIL)
        -- visor:setDepthMode(render.DepthMode.Normal)
    end

    if not visor then

        ac.warn(
            appNameDebug .. ' Failed to load KN5: '
            .. cfg.RUNTIME.MODEL_PATH
        )

        return false
    end


    --------------------------------------------------------
    -- Setup Camera Clipping 
    --------------------------------------------------------

    if activeNearclip and ac.getSim().cameraClipFar then
        ac.overrideCameraClipPlanes(activeNearclip, ac.getSim().cameraClipFar)
    end


    --------------------------------------------------------
    -- Find glass mesh
    --  see Material Definition Section
    --------------------------------------------------------


    for i, editor in ipairs(MATERIAL_EDITORS) do
        editor.targetMesh = 
            visor:findMeshes(
                editor.meshName
            )
        
        if editor.targetMesh
            and #editor.targetMesh > 0 then

            ac.log(
            appNameDebug .. ' ' .. editor.meshName .. ' found'
        )

            --------------------------------------------------------
            -- binding target mesh for RainFX
            --------------------------------------------------------

            if editor.meshName == 'GLASS_RAINFX' then
                rainTargetMesh = editor.targetMesh 
            end


            --------------------------------------------------------
            -- Find Material
            --
            -- Locate mtVISOR_GLASS_EXT_DIRT (assigned to VISOR_GLASS_EXT_DIRT)
            -- using CSP's 'material:' scene query, then do the initial
            -- parameter read so the editor window has data as soon as it
            -- is opened.
            --------------------------------------------------------

            editor.materialQueryRef =
                visor:findMeshes(
                    'material:'
                    .. editor.materialName
                )

            if editor.materialQueryRef
                and #editor.materialQueryRef > 0 then
                    
                ac.log(
                    appNameDebug .. ' MATERIAL: ' .. editor.materialName .. ' found'
                )

                loadMaterialParams(editor)
            end
            
        else

        ac.warn(
            appNameDebug .. ' ' .. editor.meshName .. ' not found. Skip finding material..'
        )
        end
    end


    --------------------------------------------------------
    -- Apply profile
    --------------------------------------------------------

    -- activeProfile = math.clamp(
    --         tonumber(cfg.GENERAL.ACTIVE) or 1,
    --         1,
    --         2
    -- )

    loadProfiles()

    applyActiveProfileToRuntime()

    rainDynamicSceneCopyState.materialSettings:load()

    --------------------------------------------------------
    -- Apply initial transforms
    --------------------------------------------------------

    applyScale()

    applyAxisCorrection()


    initialized = true
    startup.sceneLoadStatus='Visor ready'


    ac.log(
        appNameDebug .. ' initialized'
    )


    return true
end


------------------------------------------------------------
-- Section 255: Config tab -- per-camera profile and visor anchor.
-- Cameras are those CSP tells apart (rainDynamicSceneCopyState.vdCameras: ac.CameraMode, and
-- ac.DrivableCamera inside Drivable). Saved in CSP storage (not settings.ini: saveProfiles
-- rewrites that file whole). Defaults (profile 0 = keep, anchor 1 = game camera) change nothing.
-- Anchor 1: game camera + profile offset (the current rig). 2: the focused car's driver neck
-- (DRIVER:RIG_Nek): visor pivot on the bone pivot plus a stored offset / rotation (260b), so the visor sits on
-- the driver's helmet in outside views. 3: hidden -- a runtime override of the effective enable;
-- the saved 'Enable Real Visor' (GENERAL.ENABLE) and the profile stay untouched.
------------------------------------------------------------
do
    local st = rainDynamicSceneCopyState
    -- 260b: the neck anchor is the bone's pivot plus an offset / rotation in the bone frame (no calibration).
    -- Default offset = the eye above / in front of RIG_Nek (section 257c).
    local def = { anchorBone = 1, nOffX = 0, nOffY = 0.113, nOffZ = 0.015, nPitch = 0, nYaw = 0, nRoll = 0 }
    for _, c in ipairs(st.vdCameras) do def['prof_' .. c[1]] = 0; def['anchor_' .. c[1]] = 1 end
    st.camStore = ac.storage(def, 'camcfg_')
end
------------------------------------------------------------
-- Section 267: Camera tab -- F6 car camera corrections (F6-1 .. F6-6). Per car model (ac.getCarID), stored in CSP storage.
-- ac.accessCarCamera(i) edits the car camera itself (transform relative to the car model, FOV): no grabbed camera, no
-- one-frame lag, no conflict with camera apps. The original of each camera is kept on first touch; a camera is set to
-- original + correction when entered (or when its values change) and back to the original when its correction is off.
-- Correction axes are the camera's own: side / up / forward (the stored .look faces backwards), angles in degrees:
-- pitch + = toward up, yaw + = toward the side axis, roll + = up toward the side axis. FOV 0 = keep the original.
------------------------------------------------------------
rainDynamicSceneCopyState.f6Cam = { n = 6, orig = {}, applied = {}, status = 'idle' }
rainDynamicSceneCopyState.f6CamStore = function(carId)
    local f = rainDynamicSceneCopyState.f6Cam
    f.stores = f.stores or {}
    if f.stores[carId] then return f.stores[carId] end
    local def = {}
    for i = 1, f.n do
        def['on' .. i] = false
        for _, k in ipairs({ 'x', 'y', 'z', 'p', 'w', 'r', 'fov' }) do def[k .. i] = 0 end
    end
    local st = ac.storage(def, 'f6cam_' .. tostring(carId):gsub('[^%w]', '_') .. '_')
    f.stores[carId] = st
    return st
end
rainDynamicSceneCopyState.f6CamCar = function()
    local sim = ac.getSim()
    local idx = sim and sim.focusedCar or 0
    if idx < 0 then idx = 0 end
    return idx, ac.getCarID(idx) or ('car' .. idx)
end
-- apply camera i (1-based) of the focused car: original + correction, or the original when off
rainDynamicSceneCopyState.f6CamApply = function(i)
    local st = rainDynamicSceneCopyState
    local f = st.f6Cam
    local carIdx, carId = st.f6CamCar()
    local cam = ac.accessCarCamera(i - 1)
    if not cam then return false end
    local ok_ = carId .. '#' .. (i - 1)
    local o = f.orig[ok_]
    if not o then
        -- 267a: an app reload empties f.orig while the car camera keeps the corrected transform, so the original is
        -- kept in the session store (ac.store, lives until AC closes): a reload finds the true original, not the last
        -- corrected one (which made the correction add up on every reload)
        local skey = '.realvisor.f6orig.' .. ok_
        local saved = ac.load(skey)
        local n = {}
        if type(saved) == 'string' then for v in saved:gmatch('[^,]+') do n[#n + 1] = tonumber(v) end end
        if #n == 13 then
            o = { pos = vec3(n[1], n[2], n[3]), side = vec3(n[4], n[5], n[6]), up = vec3(n[7], n[8], n[9]),
                look = vec3(n[10], n[11], n[12]), fov = n[13] }
        else
            local t = cam.transform
            o = { pos = t.position:clone(), side = t.side:clone(), up = t.up:clone(), look = t.look:clone(), fov = cam.fov }
            ac.store(skey, string.format('%.9g,%.9g,%.9g,%.9g,%.9g,%.9g,%.9g,%.9g,%.9g,%.9g,%.9g,%.9g,%.9g',
                o.pos.x, o.pos.y, o.pos.z, o.side.x, o.side.y, o.side.z, o.up.x, o.up.y, o.up.z,
                o.look.x, o.look.y, o.look.z, o.fov))
        end
        o.idx, o.car = i - 1, carId
        f.orig[ok_] = o
    end
    local s = st.f6CamStore(carId)
    local key
    if s['on' .. i] then
        key = table.concat({ s['x' .. i], s['y' .. i], s['z' .. i], s['p' .. i], s['w' .. i], s['r' .. i], s['fov' .. i] }, ',')
    else
        key = 'off'
    end
    if f.applied[ok_] == key then return true end
    local t = cam.transform
    if key == 'off' then
        t.position:set(o.pos); t.side:set(o.side); t.up:set(o.up); t.look:set(o.look)
        cam.fov = o.fov
    else
        local S, U, F = o.side:clone():normalize(), o.up:clone():normalize(), o.look:clone():normalize():scale(-1)
        local function turn(a, b, deg)   -- rotate the pair (a, b) by deg: a -> toward b
            local r = math.rad(deg); local c, sn = math.cos(r), math.sin(r)
            return a * c + b * sn, b * c - a * sn
        end
        F, S = turn(F, S, s['w' .. i])   -- yaw
        F, U = turn(F, U, s['p' .. i])   -- pitch
        U, S = turn(U, S, s['r' .. i])   -- roll
        local pos = o.pos + o.side:clone():normalize() * s['x' .. i] + o.up:clone():normalize() * s['y' .. i]
            - o.look:clone():normalize() * s['z' .. i]
        t.position:set(pos); t.side:set(S); t.up:set(U); t.look:set(F:clone():scale(-1))
        cam.fov = (s['fov' .. i] or 0) > 0 and s['fov' .. i] or o.fov
    end
    cam.transform = t   -- write back (the field may hand out a copy)
    f.applied[ok_] = key
    return true
end
-- 267a: app closed or reloaded: every touched camera goes back to its original (the session store keeps it as well)
ac.onRelease(function()
    local f = rainDynamicSceneCopyState.f6Cam
    local _, carId = rainDynamicSceneCopyState.f6CamCar()
    for _, o in pairs(f.orig) do
        pcall(function()
            if o.car ~= carId then return end   -- accessCarCamera() reaches the focused car only
            local cam = ac.accessCarCamera(o.idx)
            if not cam then return end
            local t = cam.transform
            t.position:set(o.pos); t.side:set(o.side); t.up:set(o.up); t.look:set(o.look)
            cam.transform = t
            cam.fov = o.fov
        end)
    end
end)
-- per frame: the F6 camera in use gets its correction when entered or changed
rainDynamicSceneCopyState.f6CamUpdate = function()
    local st = rainDynamicSceneCopyState
    local f = st.f6Cam
    local sim = ac.getSim()
    if not sim then return end
    f.active = nil
    if sim.cameraMode ~= ac.CameraMode.Car then f.status = 'not in an F6 camera'; return end
    local i = (sim.carCameraIndex or -1) + 1
    if i < 1 or i > f.n then f.status = string.format('F6-%d: outside the managed range (F6-1 .. F6-%d)', i, f.n); return end
    f.active = i
    local ok, res = pcall(st.f6CamApply, i)
    f.status = not ok and ('error: ' .. tostring(res)) or res == false and string.format('F6-%d: no such camera on this car', i)
        or string.format('F6-%d active', i)
end
rainDynamicSceneCopyState.f6CameraTabUI = function()
    local st = rainDynamicSceneCopyState
    local f = st.f6Cam
    local carIdx, carId = st.f6CamCar()
    local car = ac.getCar(carIdx)
    local count = car and car.carCamerasCount or 0
    ui.textWrapped('F6 car camera corrections (section 267): saved per car model and applied when the camera is entered.')
    ui.text(string.format('Car: %s | F6 cameras on this car: %d | %s', carId, count, f.status or ''))
    local s = st.f6CamStore(carId)
    for i = 1, f.n do
        ui.separator()
        local label = string.format('F6-%d%s%s', i, i > count and ' (not on this car)' or '', f.active == i and '  <- active' or '')
        if ui.checkbox(label .. '##f6on' .. i, s['on' .. i] == true) then
            s['on' .. i] = not s['on' .. i]; pcall(st.f6CamApply, i)
        end
        if s['on' .. i] and i <= count then
            local changed = false
            local function sl(name, k, lo, hi, fmt)
                local v, c = ui.slider('##f6' .. k .. i, s[k .. i] or 0, lo, hi, name .. ': ' .. fmt)
                if c then s[k .. i] = v; changed = true end
            end
            sl('side', 'x', -1.0, 1.0, '%.3f m'); sl('up', 'y', -1.0, 1.0, '%.3f m'); sl('forward', 'z', -1.0, 1.0, '%.3f m')
            sl('pitch (+ up)', 'p', -45.0, 45.0, '%.2f deg'); sl('yaw', 'w', -45.0, 45.0, '%.2f deg'); sl('roll', 'r', -45.0, 45.0, '%.2f deg')
            sl('FOV (0 = original)', 'fov', 0.0, 120.0, '%.1f deg')
            local o = f.orig[carId .. '#' .. (i - 1)]
            if o then ui.text(string.format('  original FOV %.1f deg', o.fov)) end
            if ui.button('Reset F6-' .. i .. '##f6rs' .. i) then
                for _, k in ipairs({ 'x', 'y', 'z', 'p', 'w', 'r', 'fov' }) do s[k .. i] = 0 end
                changed = true
            end
            if changed then pcall(st.f6CamApply, i) end
        end
    end
end
------------------------------------------------------------
-- Section 268: CSP car rain on FRAME_MAIN. Car rain (drops, streaks, tiny drops) is the wed_fx shader mode of the car
-- renderer (txRainDrops / txRainStreaks / txRainShadow / txRainTiny + _cbRainParams b5). frameRainCSP.hlsl is a port of
-- its RAINFX_USE_DROPS path; the per-car values come from b5 via the latch below (the 268a/b probes are gone, 268z).
------------------------------------------------------------
rainDynamicSceneCopyState.frameRain = { status = 'idle' }
-- 268d/268e/268i: copy b5 into fr.latch (17x1 float) when it holds this car's _cbRainParams (shaders/frameRainLatch.hlsl).
-- Main view only (the check uses the main camera). 'tag' counts where the copy is tried.
rainDynamicSceneCopyState.frameRainLatchTags = { ['track.opaque'] = 0, opaque = 1, ['track.transparent'] = 2, transparent = 3, smoke = 4 }
rainDynamicSceneCopyState.frameRainLatch = function(tag)
    local st = rainDynamicSceneCopyState
    local r = cfg.RUNTIME
    local fr = st.frameRain
    if r.RAIN_VISOR_OPTICS_FRAME_RAIN == false or activeEnableMode ~= 1 then return end
    if (st.offscreenCaptureActive or 0) > 0 then return end
    local sim = ac.getSim()
    if (sim.rainIntensity or 0) <= 0 and (sim.rainWetness or 0) <= 0 then return end
    local car = ac.getCar(math.max(sim.focusedCar or 0, 0))
    if not car then return end
    if not fr.latch then
        fr.latch = ui.ExtraCanvas(vec2(17, 1), 1, render.AntialiasingMode.None, render.TextureFormat.R32G32B32A32.Float)
        fr.latch:setName('RealVisor frame rain latch')
        fr.latch:clear(rgbm(0, 0, 0, 0))
    end
    if not fr.latchSrc then
        local f = io.open(appFolder .. '/shaders/frameRainLatch.hlsl', 'rb')
        if not f then fr.latchStatus = 'latch shader file missing'; return end
        fr.latchSrc = f:read('*a'); f:close()
        fr.latchP = { async = true, blendMode = render.BlendMode.Opaque, shader = fr.latchSrc, textures = {},
            values = { gRfxTagIdx = 0, gRfxOriginShift = vec3(), gRfxOrientMin = 0.9995, gRfxCarPosC = vec3(), gRfxCarSide = vec3(), gRfxCarUp = vec3(), gRfxCarLook = vec3(), gRfxMaxOffset = 4, gRfxFrame = 0 } }
    end
    local v = fr.latchP.values
    v.gRfxCarPosC:set(car.position):sub(sim.cameraPosition)
    v.gRfxCarSide:set(car.side)
    if sim.originShift then v.gRfxOriginShift:set(sim.originShift) end
    v.gRfxOrientMin = 0.9995   -- 268r: ~1.8 deg always (the 268o 30 deg took a wrong set with the head hidden)
    v.gRfxCarUp:set(car.up)
    v.gRfxCarLook:set(car.look)
    v.gRfxFrame = fr.frame or 0
    fr.latchTries = (fr.latchTries or 0) + 1
    fr.latchTag = tag
    v.gRfxTagIdx = st.frameRainLatchTags[tag] or 0
    if fr.latch:updateWithShader(fr.latchP) == false then fr.latchStatus = 'latch shader compiling (or failed)'; return end
end
-- 268c: CSP car rain on FRAME_MAIN (shaders/frameRainCSP.hlsl): pass 0 multiplies (k), pass 1 adds (CSP water layer)
rainDynamicSceneCopyState.frameRainDraw = function(mirror)
    local st = rainDynamicSceneCopyState
    local r = cfg.RUNTIME
    local fr = st.frameRain
    if r.RAIN_VISOR_OPTICS_FRAME_RAIN == false or not visor then fr.status = 'off'; return end
    local sim = ac.getSim()
    if (sim.rainIntensity or 0) <= 0 and (sim.rainWetness or 0) <= 0 then fr.status = 'dry: nothing to draw'; return end
    local mesh = visor:findMeshes('FRAME_MAIN')
    if mesh:size() == 0 then fr.status = 'FRAME_MAIN not found'; return end
    if not fr.src then
        local f = io.open(appFolder .. '/shaders/frameRainCSP.hlsl', 'rb')
        if not f then fr.status = 'shader file missing'; return end
        fr.src = f:read('*a'); f:close()
    end
    if not fr.p then
        local okT, tex = pcall(function() local d = mesh:getTextureSlotDetails(1, 'txDiffuse'); return d and d.filename end)
        local diffuse = okT and tex and tex ~= '' and tex or nil
        fr.diffuse = diffuse or 'color::#ffffff'
        fr.p = {}
        for pass = 0, 1 do
            fr.p[pass] = { transform = 'original', async = true, shader = fr.src, xf = mat4x4(),
                values = { gRfxPass = pass, gRfxOrigin = vec3(), gRfxAxX = vec3(), gRfxAxY = vec3(), gRfxAxZ = vec3(), gRfxFrame = 0 },
                textures = { txRfxDiffuse = fr.diffuse, txRfxLatch = 'color::#000000' } }
        end
    end
    local car = ac.getCar(math.max(sim.focusedCar or 0, 0))
    if not mirror then st.frameRainLatch('transparent') end
    if not fr.latch then fr.status = 'waiting for the rain parameter latch'; return end
    -- 268d: rain space = the helmet frame, each car axis (side, up, look) matched to the closest signed helmet axis
    -- (kept while it still matches, dot > 0.6), so the drops stay on the shell and the CSP wind keeps its car meaning
    local hw = mesh:getWorldTransformationRaw()
    fr.hAx = fr.hAx or { vec3(), vec3(), vec3() }
    fr.hAx[1]:set(hw.side):normalize(); fr.hAx[2]:set(hw.up):normalize(); fr.hAx[3]:set(hw.look):normalize()
    fr.axMap = fr.axMap or {}
    -- 268x: reference = car axes; the rain axes then follow the latched Q snapped to a signed permutation (268y).
    -- (268v/268w used the helmet mesh axes: they already hold the flip, so the flow stayed reversed)
    local cAx = car and { car.side, car.up, car.look } or { vec3(1, 0, 0), vec3(0, 1, 0), vec3(0, 0, 1) }
    local remap = false
    for k = 1, 3 do
        local m = fr.axMap[k]
        if not m or fr.hAx[m[1]]:dot(cAx[k]) * m[2] < 0.6 then remap = true end
    end
    if remap then
        for k = 1, 3 do
            local bi, bs, bd = 1, 1, -2
            for i = 1, 3 do
                local dd = fr.hAx[i]:dot(cAx[k])
                if math.abs(dd) > bd then bi, bs, bd = i, dd < 0 and -1 or 1, math.abs(dd) end
            end
            fr.axMap[k] = { bi, bs }
        end
    end
    local ok, res = true, nil
    for pass = 0, 1 do
        local p = fr.p[pass]
        p.textures.txRfxLatch = fr.latch
        local vv = p.values
        vv.gRfxOrigin:set(hw.position)
        -- 268w: rain axis j = our axis matched to reference axis rainMap[j].k, times its sign (from the latched Q:
        -- where CSP's extTransform sends the helmet mesh axes; identity until known)
        do   -- 268y: keep the rain axis map current without the editor (1 Hz latch readback)
            local now = os.clock()
            if fr.latch and not fr.qBusy and (not fr.qT or now - fr.qT > 1) then
                fr.qT, fr.qBusy = now, true
                fr.latch:accessData(function(err, data)
                    fr.qBusy = false
                    if err or not data then return end
                    local c = rgbm()
                    data:colorTo(c, 2, 0)
                    local lf = c.mult
                    rainDynamicSceneCopyState.frameRainQMap(fr, data, lf)
                    data:dispose()
                    fr.latchStatus = lf <= 0 and 'latch: no valid rain params yet (b5 never matched this car)'
                        or string.format('latch: %d frames old', (fr.frame or 0) - lf)
                end)
            end
        end
        local rm = fr.rainMap or { { 1, 1 }, { 2, 1 }, { 3, 1 } }
        if not fr.rainMap then fr.status = 'waiting for the rain axes (latch readback)'; return end   -- 268z
        for j, dst in ipairs({ vv.gRfxAxX, vv.gRfxAxY, vv.gRfxAxZ }) do
            local k, sg = rm[j][1], rm[j][2]
            dst:set(fr.hAx[fr.axMap[k][1]]):scale(fr.axMap[k][2] * sg)
        end
        vv.gRfxFrame = fr.frame or 0
        p.mesh = mesh
        p.transform = 'original'
        if not mirror then
            p.xf:set(mesh:getWorldTransformationRaw())
            local dir = sim.cameraPosition - p.xf.position
            local len = dir:length()
            if len > 1e-4 then p.xf.position = p.xf.position + dir * (0.001 / len) end
            p.transform = p.xf
        end
        local v = p.values
        v.gRfxWetMap = car and car.bodyWetness or 1
        v.gRfxExposure = r.RAIN_VISOR_OPTICS_FRAME_RAIN_EXPOSURE or 1
        v.gRfxUseShadow = r.RAIN_VISOR_OPTICS_FRAME_RAIN_SHADOW == false and 0 or 1
        v.gRfxDebug = r.RAIN_VISOR_OPTICS_FRAME_RAIN_DEBUG and 1 or 0
        render.setBlendMode(pass == 0 and render.BlendMode.BlendMultiply or render.BlendMode.BlendAdd)
        render.setDepthMode(render.DepthMode.ReadOnlyLessEqual)
        if r.RAIN_VISOR_OPTICS_FRAME_RAIN_DEBUG and pass == 0 then
        else
            ok, res = pcall(render.mesh, p)
            if not ok or res == false then break end
        end
    end
    local msg = not ok and ('draw error: ' .. tostring(res)) or res == false and 'compiling (or failed: custom_shaders_patch.log)'
        or string.format('drawn (body wetness %.2f, diffuse %s)', car and car.bodyWetness or -1,
            fr.diffuse == 'color::#ffffff' and 'white fallback' or 'KN5')
    if mirror then fr.mirrorStatus = msg else fr.status = msg end
end
rainDynamicSceneCopyState.camAnchorNames = { 'Game camera + offset', 'Driver neck', 'Hidden (visor off)' }
-- Profile switch without writing settings.ini: GENERAL.ACTIVE (the manual choice) stays as saved.
rainDynamicSceneCopyState.camApplyProfile = function(idx)
    idx = math.clamp(math.floor(idx), 1, 3)
    if activeProfile == idx then return end
    activeProfile = idx
    applyActiveProfileToRuntime()
    lastScale, lastPitch, lastYaw, lastRoll = -1, 99999, 99999, 99999
end
-- Hidden view: no shrunken driver head outside, no visor near clip.
rainDynamicSceneCopyState.camHiddenEnter = function()
    rainDynamicSceneCopyState.helmetHideRestore()   -- section 260: put back exactly what was hidden
    ac.overrideCameraClipPlanes(nil, nil)
end
rainDynamicSceneCopyState.camNeckNode = function()
    local st = rainDynamicSceneCopyState
    local sim = ac.getSim()
    local idx = sim and sim.focusedCar or 0
    if st.camNeckCar == idx and st.camNeckRef and #st.camNeckRef > 0 then return st.camNeckRef end
    local now = os.clock()
    if st.camNeckCar == idx and now < (st.camNeckRetry or 0) then return nil end
    st.camNeckCar, st.camNeckRetry = idx, now + 2
    -- 255b: bone 1 = DRIVER:RIG_Nek (default), 2 = DRIVER:RIG_Head (follows head turns; with the bone-scale fallback of
    -- 'Hide driver head' (section 260) its axes are scaled ~0 and the visor would shrink with it -- mesh mode leaves it intact)
    local bone = (st.camStore.anchorBone or 1) == 2 and 'DRIVER:RIG_Head' or 'DRIVER:RIG_Nek'
    local ok, ref = pcall(function() return ac.findNodes('carRoot:' .. idx):findNodes(bone) end)
    st.camNeckRef = ok and ref and #ref > 0 and ref or nil
    if not st.camNeckRef then   -- no carRoot filter: the first driver neck in the scene (single player: the own car)
        local ok2, ref2 = pcall(ac.findNodes, bone)
        st.camNeckRef = ok2 and ref2 and #ref2 > 0 and ref2 or nil
    end
    return st.camNeckRef
end
-- Section 260b: the visor pivot sits ON the bone pivot; the stored offset (m, bone axes: x side, y up, z look) and
-- rotation (deg) are applied on top. The bone's own scale (0.967 measured) is cancelled on the anchor, so the offset is
-- in metres and the visor keeps its size. No calibration: nothing is measured from the camera.
rainDynamicSceneCopyState.camNeckPose = function()
    local s = rainDynamicSceneCopyState.camStore
    local function rot(v, axis, deg)
        local a = math.rad(deg or 0)
        if a == 0 then return v end
        local c, si = math.cos(a), math.sin(a)
        return v * c + axis:clone():cross(v) * si + axis * (axis:dot(v) * (1 - c))
    end
    local look, up = vec3(0, 0, 1), vec3(0, 1, 0)
    look = rot(look, vec3(0, 1, 0), s.nYaw); up = rot(up, vec3(0, 1, 0), s.nYaw)
    local side = up:clone():cross(look):normalize()
    look = rot(look, side, s.nPitch); up = rot(up, side, s.nPitch)
    up = rot(up, look:clone():normalize(), s.nRoll)
    return vec3(s.nOffX or 0, s.nOffY or 0, s.nOffZ or 0), look:normalize(), up:normalize()
end
-- Section 255b: in neck mode the rig node hangs UNDER the neck bone (setParent) with a constant local pose, so the
-- engine carries it with the skinned animation in its own transform update -- no Lua copy of last frame's bone pose
-- (that copy lagged by one frame: ~1 m at 200 km/h). Leaving the mode puts the node back under carsRoot.
rainDynamicSceneCopyState.camNeckApply = function(want)
    local st = rainDynamicSceneCopyState
    local neck = want and st.camNeckNode() or nil
    if neck then
        if st.camNeckAttached ~= neck then
            local ok, err = pcall(function()
                cameraAnchor:setParent(neck:at(1))
                local w = neck:getWorldTransformationRaw()
                st.camNeckScale = vec3(w.side:length(), w.up:length(), w.look:length())
                local k = st.camNeckScale
                st.camNeckStatus = string.format('visor pivot on the bone pivot; bone scale (%.3f, %.3f, %.3f) cancelled', k.x, k.y, k.z)
            end)
            if not ok then st.camNeckStatus = 'neck attach failed: ' .. tostring(err); return false end
            st.camNeckAttached = neck
        end
        local p, f, u = st.camNeckPose()
        local k = st.camNeckScale or vec3(1, 1, 1)
        local m = mat4x4.scaling(vec3(1 / k.x, 1 / k.y, 1 / k.z))
        m.position:set(p.x / k.x, p.y / k.y, p.z / k.z)
        cameraAnchor:getTransformationRaw():set(m)
        cameraRoot:setOrientation(f, u)
        return true
    end
    if st.camNeckAttached then
        cameraAnchor:getTransformationRaw():set(mat4x4.identity())   -- drop the scale compensation
        cameraAnchor:setParent(carsRoot)
        st.camNeckAttached = nil
    end
    return false
end
-- Once per frame (script.update): which camera, its profile on change, its anchor, the effective enable.
rainDynamicSceneCopyState.cameraConfigUpdate = function()
    local st = rainDynamicSceneCopyState
    local c = st.vdCameraEntry()
    local key = c and c[1] or 'OTHER'
    local s = st.camStore
    if st.camKey ~= key then
        st.camKey = key
        local prof = s['prof_' .. key] or 0
        if prof >= 1 then st.camApplyProfile(prof) end
    end
    local anchor = s['anchor_' .. key] or 1
    if st.camAnchorNeck ~= (anchor == 2) then
        st.camAnchorNeck = anchor == 2
        -- 262a: the override applies on the camera anchor only; re-apply once on an anchor change
        if st.v2cStore['on_' .. activeProfile] == 1 then applyActiveProfileToRuntime() end
    end
    local hidden = anchor == 3
    if hidden ~= (st.camHidden == true) then
        st.camHidden = hidden
        if hidden then st.camHiddenEnter()
        else ac.overrideCameraClipPlanes(activeNearclip, ac.getSim().cameraClipFar) end
    end
    activeEnableMode = (cfg.GENERAL.ENABLE == 1 and not hidden) and 1 or 2
    -- 263c: the eye stack (visor layers, V-D, E7 composite, rain on the visor, its captures) models an eye INSIDE the
    -- visor. From outside (F6, chase, replay, free) it painted the visor with first-person optics on some frames and
    -- not on others (rain-prepared vs fallback path, per-frame dropped composites) -> the whole-visor flicker, and it
    -- covered the exterior tint. Outside = not the cockpit camera and the camera farther than EYE_INSIDE_M from the visor.
    local sim = ac.getSim()
    local outside = false
    if sim and sim.cameraMode ~= ac.CameraMode.Cockpit and axisRollNode and #axisRollNode > 0 then
        local pv = axisRollNode:getWorldTransformationRaw().position
        outside = sim.cameraPosition:distance(pv) > (cfg.RUNTIME.RAIN_VISOR_OPTICS_EYE_INSIDE_M or 0.3)
    end
    st.eyeOutside = outside and cfg.RUNTIME.RAIN_VISOR_OPTICS_EYE_GATE ~= false
    if st.mrrCleanUpdate then
        local okM, errM = pcall(st.mrrCleanUpdate)   -- section 264
        if not okM then st.mrrClean.status = 'error: ' .. tostring(errM) end
    end
    if st.neckDiag then st.neckDiag:update() end   -- section 257 (read only)
end
-- Section 263: visor tint for the user (Config tab) + the exterior tint pass on GLASS_EXT_MRR.
-- One source of truth: the R-2' stack preset (RAIN_VISOR_OPTICS_STACK_*, visor_stack.lua). First person reads it through
-- the stack LUT (unchanged); external cameras get shaders/visorTintExterior.hlsl drawn twice over the native mesh
-- (multiply = coloured transmission, add = coloured mirror), only where the band leaves glass (band priority).
-- Idle cost: clear visor, first person, hidden visor or hidden mesh -> one table lookup, no draw.
rainDynamicSceneCopyState.tintExt = { status = 'idle' }
-- Section 264: clean surfaces for the native exterior meshes (*_MRR): external cameras, replays and (264a) the car
-- mirrors seen from the cockpit. Built by docs/tools/build_glass_mrr_clean.py into texture/GLASS/MRR:
--   COAT: centre colour / alpha / detail noise flattened, edge patterns kept (from the INT riser ends out), film lip bevel
--   INT : solid diffuse + detail (the grunge and painted riser line go), riser normal kept, more gloss (props below);
--         264a: alpha / specular / reflection 0 under the band (INT is drawn after EXT and painted over the band)
--   EXT : glass alpha 0 under the band -> the exterior tint pass draws the glass for every preset, clear included
-- The replaced originals sit in MRR/orig (A/B and the way back inside without reloading the KN5).
rainDynamicSceneCopyState.mrrClean = { status = 'idle' }
rainDynamicSceneCopyState.mrrCleanUpdate = function()
    local st = rainDynamicSceneCopyState
    local m, r = st.mrrClean, cfg.RUNTIME
    local coat, int, ext = st.visorLayerEditor('GLASS_COAT_MRR'), st.visorLayerEditor('GLASS_INT_MRR'),
        st.visorLayerEditor('GLASS_EXT_MRR')
    local ref = ext and ext.targetMesh
    if not ref or #ref == 0 then m.status = 'GLASS_EXT_MRR not loaded'; m.extClear = false; return end
    -- 264a: the car mirrors show the helmet from the cockpit too -> on in the cockpit as well (the *_MRR faces point
    -- outward: culled for the eye inside, so the first-person view does not see them). COCKPIT=false = outside only.
    local want = r.RAIN_VISOR_OPTICS_MRR_CLEAN ~= false and activeEnableMode == 1   -- 266e: disabled -> KN5 originals
        and (st.eyeOutside == true or r.RAIN_VISOR_OPTICS_MRR_CLEAN_COCKPIT ~= false)
    local key = (want and 'on' or 'off') .. string.format('|%.3f|%.1f|%.3f', r.RAIN_VISOR_OPTICS_MRR_INT_SPEC or .6,
        r.RAIN_VISOR_OPTICS_MRR_INT_SPEC_EXP or 300, r.RAIN_VISOR_OPTICS_MRR_INT_FRESNEL_MAX or .3)
        .. (r.RAIN_VISOR_OPTICS_STICKER_FILM ~= false and '|film' or '')   -- 266b
        .. (r.RAIN_VISOR_OPTICS_COAT_FILM ~= false and '|coatfilm' or '')   -- 266c
    if m.key == key and m.ref == ref then return end
    local D = appFolder .. '/texture/GLASS/MRR/'
    if m.meta == nil then
        local f = io.open(D .. 'mrr_clean.json', 'rb')
        local ok, meta = false, nil
        if f then ok, meta = pcall(JSON.parse, f:read('*a')); f:close() end
        m.meta = ok and type(meta) == 'table' and meta or false
    end
    local meta = m.meta
    local model = tostring(r.MODEL_PATH or '')
    if not meta or not meta.kn5 or not model:lower():find(meta.kn5:lower(), 1, true) then
        m.key, m.ref, m.extClear, m.film, m.coatFilm = key, ref, false, false, false
        m.status = meta and ('built for ' .. tostring(meta.kn5) .. ', not this model: KN5 originals') or 'mrr_clean.json missing'
        return
    end
    if m.ref ~= ref then m.applied = false end
    if not want and not m.applied then m.key, m.ref, m.extClear, m.film, m.coatFilm = key, ref, false, false, false; m.status = 'KN5 originals (eye inside)'; return end
    m.key, m.ref = key, ref
    local O = D .. 'orig/'
    local function tex(e, slot, file)
        if not (e and e.targetMesh and #e.targetMesh > 0) then return end
        if type(file) == 'string' and not io.fileExists(file) then return end
        pcall(function() e.targetMesh:setMaterialTexture(slot, file) end)
    end
    local function c(t, a) return rgbm(t[1] / 255, t[2] / 255, t[3] / 255, (a or t[4]) / 255) end
    -- 266c: the sheet drawn by the film pass -> its diffuse alpha 0 and its light props 0 (below)
    local coatFilm = want and r.RAIN_VISOR_OPTICS_COAT_FILM ~= false and io.fileExists(D .. 'coat_film_mask.png')
        and io.fileExists(D .. 'coat_diffuse_film.png')
    tex(coat, 'txDiffuse', coatFilm and D .. 'coat_diffuse_film.png' or want and D .. 'coat_diffuse_clean.png'
        or O .. 'COAT_reflective_diffuse.dds')
    tex(coat, 'txNormal', want and D .. 'coat_normal_clean.png' or O .. 'COAT_normal.dds')
    tex(coat, 'txDetail', want and D .. 'coat_detail_clean.png' or O .. 'GLASS_COAT_NOISE1.png')
    -- 264a: INT flat diffuse with alpha 0 under the band + no specular / reflection there (int_*_band.png)
    tex(int, 'txDiffuse', want and D .. 'int_diffuse_band.png' or O .. 'INT_txDiffuse.dds')
    tex(int, 'txMaps', want and D .. 'int_maps_band.png' or O .. 'STICKER_balanced_maps.dds')
    tex(int, 'txDetail', want and c(meta.int_detail_rgba) or O .. 'GLASS_INT_txDetail.png')
    tex(ext, 'txDiffuse', want and D .. 'ext_diffuse_clear.png' or O .. 'EXT_dark_diffuse.dds')
    -- 266b: the tear-off tabs are drawn by the film pass; the native white diffuse and its light go to 0 (restored when off)
    local stk = st.visorLayerEditor('GLASS_STICKER_MRR')
    local film = want and r.RAIN_VISOR_OPTICS_STICKER_FILM ~= false and io.fileExists(D .. 'sticker_film_mask.png')
    tex(stk, 'txDiffuse', film and D .. 'sticker_diffuse_clear.png' or O .. 'STICKER_balanced_diffuse.dds')
    local function unlit(e, on)
        if not (e and e.targetMesh and #e.targetMesh > 0) then return end
        for _, name in ipairs({ 'ksAmbient', 'ksDiffuse', 'ksSpecular', 'fresnelMaxLevel', 'fresnelC', 'sunSpecular' }) do
            local saved = e.values and e.values[name] and e.values[name].value
            local v = on and 0 or saved
            if type(v) == 'number' then pcall(function() e.targetMesh:setMaterialProperty(name, v) end) end
        end
    end
    unlit(stk, film)
    if coatFilm or m.coatFilm then unlit(coat, coatFilm) end
    m.film, m.coatFilm = film, coatFilm
    if int and int.targetMesh and #int.targetMesh > 0 then
        local props = { ksSpecular = r.RAIN_VISOR_OPTICS_MRR_INT_SPEC or .6, ksSpecularEXP = r.RAIN_VISOR_OPTICS_MRR_INT_SPEC_EXP or 300,
            fresnelMaxLevel = r.RAIN_VISOR_OPTICS_MRR_INT_FRESNEL_MAX or .3 }
        for name, value in pairs(props) do
            local saved = int.values and int.values[name] and int.values[name].value
            local v = want and value or saved
            if type(v) == 'number' then pcall(function() int.targetMesh:setMaterialProperty(name, v) end) end
        end
    end
    m.applied = want
    m.extClear = want
    m.swaps = (m.swaps or 0) + 1
    m.status = (want and 'clean' or 'KN5 originals') .. ' | eye ' .. (st.eyeOutside and 'outside' or 'inside')
        .. ' | swaps ' .. m.swaps
end
-- Helmet design profile (future: designs/<name>/design.ini swaps band / frame_main / fabric per car). Today only the
-- band mask is read from it; a missing folder or key falls back to the built-in textures.
rainDynamicSceneCopyState.helmetDesign = function()
    local st = rainDynamicSceneCopyState
    local name = cfg.RUNTIME.RAIN_VISOR_DESIGN or 'default'
    if st.helmetDesignCache and st.helmetDesignCache.name == name then return st.helmetDesignCache end
    local d = { name = name, bandMask = appFolder .. '/texture/GLASS/FX/ext_txBand_sdf.png', bandSDF = true }
    local dir = appFolder .. '/designs/' .. name .. '/'
    local ok, ini = pcall(ac.INIConfig.load, dir .. 'design.ini')
    if ok and ini then
        local function file(key)
            local v = ini:get('DESIGN', key, '')
            if v ~= '' and io.fileExists(dir .. v) then return dir .. v end
        end
        local m = file('BAND_MASK')
        if m then d.bandMask = m; d.bandSDF = ini:get('DESIGN', 'BAND_MASK_SDF', 1) ~= 0 end
        d.title = ini:get('DESIGN', 'NAME', name)
    end
    st.helmetDesignCache = d
    return d
end
-- 263a: the exterior look is for external cameras and car mirrors only. It does not depend on the cockpit pipeline
-- (optics bakes, captures, V-D): its own visor_stack instance (preset maths only, no LUT), no shadow, no light blocking.
-- Offscreen GeometryShots (bakes / probes / overlay) re-enter main.* callbacks: skipped, as every other main.* hook.
rainDynamicSceneCopyState.tintStack = function()
    local st = rainDynamicSceneCopyState
    if st.tintStackObj == nil then
        local ok, f = pcall(dofile, appFolder .. '/visor_stack.lua')
        st.tintStackObj = ok and type(f) == 'function' and f({ runtime = cfg.RUNTIME, shader = function() end }) or false
    end
    return st.tintStackObj or nil
end
-- Section 266: the frame's luminance just before the exterior tint pass, 1/8 res (4x4 box from 4 bilinear taps). Main view
-- only; the tint pass caps the through-view interior with it. Returns the canvas or nil (then no cap this frame).
rainDynamicSceneCopyState.tintExtLumUpdate = function()
    local st = rainDynamicSceneCopyState
    local t = st.tintExt
    local size = render.getRenderTargetSize()
    local w, h = math.max(8, math.floor(size.x / 8)), math.max(8, math.floor(size.y / 8))
    if not t.lum or t.lumW ~= w or t.lumH ~= h then
        if t.lum then t.lum:dispose() end
        t.lum = ui.ExtraCanvas(vec2(w, h), 1, render.AntialiasingMode.None, render.TextureFormat.R16G16B16A16.Float)
        t.lum:setName('Exterior tint interior luminance')
        t.lumW, t.lumH = w, h
    end
    t.lumParams = t.lumParams or { async = true, blendMode = render.BlendMode.Opaque, textures = {}, values = {}, shader = [[
        float4 main(PS_IN pin) {
            float2 o = gTexel;   // one source texel: 4 bilinear taps at +-1 texel = a 4x4 box
            float3 c = txHdr.SampleLevel(samLinearClamp, pin.Tex + float2(-o.x, -o.y), 0).rgb
                     + txHdr.SampleLevel(samLinearClamp, pin.Tex + float2( o.x, -o.y), 0).rgb
                     + txHdr.SampleLevel(samLinearClamp, pin.Tex + float2(-o.x,  o.y), 0).rgb
                     + txHdr.SampleLevel(samLinearClamp, pin.Tex + float2( o.x,  o.y), 0).rgb;
            float l = dot(max(c * 0.25, 0.0), float3(0.2126, 0.7152, 0.0722));
            return float4(l, l, l, 1.0);
        }
    ]] }
    local lp = t.lumParams
    lp.textures.txHdr = 'dynamic::hdr'
    lp.values.gTexel = vec2(1 / math.max(size.x, 1), 1 / math.max(size.y, 1))
    if st.measure('Tint/interior luminance', function() return t.lum:updateWithShader(lp) end) == false then return nil end
    t.lumScreenInv = vec2(1 / math.max(size.x, 1), 1 / math.max(size.y, 1))
    return t.lum
end
-- Section 266 check (dev UI only, 1 Hz): mean of the luminance capture and of the RainFX2 frame copy taken after the tint
-- (CSP once gave a black second hdr copy in one phase: section 247). Both must be non-zero.
rainDynamicSceneCopyState.tintExtLumDiag = function()
    local st = rainDynamicSceneCopyState
    local t, vl = st.tintExt, st.visorLayer
    local now = os.clock()
    if t.diagBusy or (t.diagT and now - t.diagT < 1) or not t.lum then return end
    t.diagT = now
    t.diag = t.diag or ui.ExtraCanvas(vec2(16, 9), 1, render.AntialiasingMode.None, render.TextureFormat.R32G32B32A32.Float)
    t.diagParams = t.diagParams or { async = true, blendMode = render.BlendMode.Opaque, textures = {}, values = {}, shader = [[
        float4 main(PS_IN pin) {
            float a = txLum.SampleLevel(samLinearClamp, pin.Tex, 0).r;
            float b = gHasFrame > 0.5 ? dot(txFrame.SampleLevel(samLinearClamp, pin.Tex, 4.0).rgb, float3(0.2126, 0.7152, 0.0722)) : -1.0;
            return float4(a, b, 0, 1);
        }
    ]] }
    local dp = t.diagParams
    dp.textures.txLum = t.lum
    dp.textures.txFrame = vl and vl.fallbackSource or t.lum
    dp.values.gHasFrame = vl and vl.fallbackSource and 1 or 0
    if t.diag:updateWithShader(dp) == false then return end
    t.diagBusy = true
    t.diag:accessData(function(err, data)
        t.diagBusy = false
        if err or not data then t.diagStatus = 'readback error: ' .. tostring(err or 'no data'); return end
        local c, a, b = rgbm(), 0, 0
        for y = 0, 8 do for x = 0, 15 do data:colorTo(c, x, y); a = a + c.rgb.r; b = b + c.rgb.g end end
        data:dispose()
        t.diagStatus = string.format('interior luminance copy mean %.4g | RainFX2 frame copy mean %s', a / 144,
            b < 0 and 'n/a (no copy yet)' or string.format('%.4g', b / 144))
    end)
end
rainDynamicSceneCopyState.tintExtDraw = function(mirror)
    local st = rainDynamicSceneCopyState
    local t, r = st.tintExt, cfg.RUNTIME
    if (st.offscreenCaptureActive or 0) > 0 then t.skipCapture = (t.skipCapture or 0) + 1; return end
    -- 266e: the fallback / mirror callbacks run whatever the app state: 'Enable Real Visor' off (or the camera anchor
    -- 'Hidden') must leave no exterior glass behind
    if activeEnableMode ~= 1 then t.status = 'off (Real Visor disabled)'; if mirror then t.mirrorStatus = t.status end; return end
    if mirror or st.eyeOutside then   -- 268c: the helmet shell is not seen from inside
        pcall(st.frameRainDraw, mirror)
        render.setBlendMode(render.BlendMode.BlendPremultiplied)
        render.setDepthMode(render.DepthMode.ReadOnly)
    end
    if r.RAIN_VISOR_OPTICS_TINT_EXT == false then t.status = 'off'; return end
    local stack = st.tintStack()
    local clearExt = st.mrrClean.extClear == true   -- 264a: cockpit too (mirrors), unless MRR_CLEAN_COCKPIT = false
    local ex = stack and stack.exterior(clearExt)   -- 264: under the cleared EXT texture the clear visor is drawn too
    if not ex then t.status = 'clear visor: nothing to draw'; return end
    if not mirror then
        local sim = ac.getSim()
        if not st.eyeOutside and not r.RAIN_VISOR_OPTICS_TINT_EXT_DEBUG then
            t.status = 'eye inside the visor: the visor stack tints the view (mirrors: ' .. (t.mirrorStatus or 'not drawn yet') .. ')'
            return
        end
        if st.camHidden then t.status = 'visor hidden for this camera'; return end
    end
    local e = st.visorLayerEditor('GLASS_EXT_MRR')
    if not e or not e.targetMesh or #e.targetMesh == 0 then t.status = 'GLASS_EXT_MRR not found'; return end
    if e.visible == false then t.status = 'GLASS_EXT_MRR hidden (Visible off)'; return end
    if not t.p then
        local f = io.open(appFolder .. '/shaders/visorTintExterior.hlsl', 'rb')
        if not f then t.status = 'shader file missing'; return end
        local src = f:read('*a'); f:close()
        t.p = {}
        for pass = 0, 1 do
            t.p[pass + 1] = { transform = 'original', async = true, shader = src, textures = { txTintBand = false, txTintInterior = false },
                values = { gTintPass = pass } }
        end
    end
    local dz = st.helmetDesign()
    local lum = not mirror and r.RAIN_VISOR_OPTICS_TINT_EXT_LUM_CAP ~= false and st.tintExtLumUpdate() or nil   -- 266
    -- 263b: the same surface as the native glass -> z-fighting (frame-to-frame flicker black / clear in F6). Main view:
    -- the copy is moved toward the camera by PUSH metres (world translation = row 4), so the depth test is stable and
    -- occluders still cut it. Mirrors keep 'original' + LessEqual (stable there).
    local push = r.RAIN_VISOR_OPTICS_TINT_EXT_PUSH or 0.002
    local xf = 'original'
    if not mirror and push > 0 then
        t.xf = t.xf or mat4x4()
        t.xf:set(e.targetMesh:getWorldTransformationRaw())
        local cam = ac.getSim().cameraPosition
        local dir = cam - t.xf.position
        local len = dir:length()
        if len > 1e-4 then t.xf.position = t.xf.position + dir * (push / len) end
        xf = t.xf
    end
    for i = 1, 2 do
        local p = t.p[i]
        local v = p.values
        p.mesh = e.targetMesh
        p.transform = xf
        p.textures.txTintBand = dz.bandMask
        p.textures.txTintInterior = lum or dz.bandMask   -- 266 (any texture when the cap is off: gTintLumCap 0)
        v.gTintLumCap = lum and 1 or 0
        v.gTintLumK = r.RAIN_VISOR_OPTICS_TINT_EXT_LUM_K or 0.5
        v.gTintEnvMip = r.RAIN_VISOR_OPTICS_TINT_EXT_ENV_MIP or 6
        v.gTintLumDebug = lum and r.RAIN_VISOR_OPTICS_TINT_EXT_LUM_DEBUG and 1 or 0
        v.gTintScreenInv = lum and t.lumScreenInv or vec2(0, 0)
        v.gTintBandSDF = dz.bandSDF and 1 or 0
        v.gTintBandLo = r.RAIN_VISOR_LAYER_BAND_ALPHA_MIN or 0.06
        v.gTintUseBand = r.RAIN_VISOR_OPTICS_TINT_EXT_USE_BAND == false and 0 or 1
        v.gTintDebug = r.RAIN_VISOR_OPTICS_TINT_EXT_DEBUG and 1 or 0
        v.gTintNormalSign = (r.RAIN_VISOR_OPTICS_TINT_EXT_NORMAL_SIGN or 1) < 0 and -1 or 1
        v.gTintAmount = (r.RAIN_VISOR_OPTICS_TINT_EXT_AMOUNT or 1) * (ex.amount or 1)   -- 277: clear presets x 0.9
        v.gTintGain = r.RAIN_VISOR_OPTICS_TINT_EXT_GAIN or 1
        v.gTintMip = r.RAIN_VISOR_OPTICS_TINT_EXT_MIP or 0.5
        v.gTintNativeSub = clearExt and (r.RAIN_VISOR_OPTICS_TINT_EXT_NATIVE_SUB_CLEAR or 0)
            or (r.RAIN_VISOR_OPTICS_TINT_EXT_NATIVE_SUB or 1)
        v.gTintClearT = clearExt and 1 or (r.RAIN_VISOR_OPTICS_TINT_EXT_CLEAR_T or 1)
        v.gTintPathK = r.RAIN_VISOR_OPTICS_TINT_EXT_PATH_K or 2
        v.gTintShade = r.RAIN_VISOR_OPTICS_TINT_EXT_SHADE or 0.55
        local sim = ac.getSim()
        local L = sim and sim.lightDirection or vec3(0, -1, 0)
        if r.RAIN_VISOR_LAYER_LIGHT_FLIP ~= false then L = -L end
        v.gTintSunDir = L:clone():normalize()
        local lc = sim and sim.lightColor or rgb(1, 1, 1)
        v.gTintSunColor = vec3(lc.r, lc.g, lc.b)
        v.gTintSunGain = r.RAIN_VISOR_OPTICS_TINT_EXT_SUN_GAIN or 1
        v.gTintSunExp = r.RAIN_VISOR_OPTICS_TINT_EXT_SUN_EXP or 600
        v.gTintSunGain2 = r.RAIN_VISOR_OPTICS_TINT_EXT_SUN_GAIN2 or 0.15   -- 266b
        v.gTintSunExp2 = r.RAIN_VISOR_OPTICS_TINT_EXT_SUN_EXP2 or 80
        v.gTintWave = r.RAIN_VISOR_OPTICS_TINT_EXT_WAVE or 0.02
        v.gTintWaveScale = r.RAIN_VISOR_OPTICS_TINT_EXT_WAVE_SCALE or 3
        v.gTintHlGain = r.RAIN_VISOR_OPTICS_TINT_EXT_HL_GAIN or 1
        v.gTintHlRel = r.RAIN_VISOR_OPTICS_TINT_EXT_HL_REL or 4
        v.gTintHlMip = r.RAIN_VISOR_OPTICS_TINT_EXT_HL_MIP or 0.8
        v.gTintHlMax = r.RAIN_VISOR_OPTICS_TINT_EXT_HL_MAX or 8   -- 266c
        v.gTintHlDebug = r.RAIN_VISOR_OPTICS_TINT_EXT_HL_DEBUG and 1 or 0
        v.gTintTChroma = r.RAIN_VISOR_OPTICS_TINT_EXT_T_CHROMA or 0
        v.gTintGradV = vec2(r.RAIN_VISOR_OPTICS_TINT_EXT_GRAD_TOP_V or -0.78, r.RAIN_VISOR_OPTICS_TINT_EXT_GRAD_BOTTOM_V or -0.05)
        v.gTintN = ex.n
        v.gTintBare = ex.bare
        v.gTintBody = vec3(ex.tint[1], ex.tint[2], ex.tint[3])
        v.gTintMirrorTop = vec3(ex.top[1], ex.top[2], ex.top[3])
        v.gTintMirrorBottom = vec3(ex.bottom[1], ex.bottom[2], ex.bottom[3])
    end
    -- 263a: the native glass writes depth; the same surface drawn again needs LessEqual (ReadOnly = Less failed in the
    -- main view and only showed inside captures). 'off' is a dev fallback (draws through occluders).
    render.setCullMode(render.CullMode.None)
    render.setDepthMode(r.RAIN_VISOR_OPTICS_TINT_EXT_DEPTH_OFF and render.DepthMode.Off or render.DepthMode.ReadOnlyLessEqual)
    render.setBlendMode(render.BlendMode.BlendMultiply)
    local ok, res = pcall(render.mesh, t.p[1])
    local ok2, res2 = true, nil
    if ok and res ~= false then
        render.setBlendMode(render.BlendMode.BlendAdd)
        ok2, res2 = pcall(render.mesh, t.p[2])
    end
    -- 266b / 266c: the tear-off film (the sheet over the visor, then the tabs) over the glass it sits on
    if st.mrrClean.coatFilm or st.mrrClean.film then
        render.setBlendMode(render.BlendMode.BlendPremultiplied)
        local D = appFolder .. '/texture/GLASS/MRR/'
        local okF, errF = true, nil
        if st.mrrClean.coatFilm then okF, errF = pcall(st.stickerFilmDraw, mirror, t.p[1].values, 'GLASS_COAT_MRR', D .. 'coat_film_mask.png') end
        if okF and st.mrrClean.film then okF, errF = pcall(st.stickerFilmDraw, mirror, t.p[1].values, 'GLASS_STICKER_MRR', D .. 'sticker_film_mask.png') end
        if not okF then t.filmStatus = 'error: ' .. tostring(errF) end
    end
    render.setBlendMode(render.BlendMode.BlendPremultiplied)
    render.setDepthMode(render.DepthMode.ReadOnly)
    local msg = not ok and ('draw error: ' .. tostring(res)) or not ok2 and ('draw error: ' .. tostring(res2))
        or (res == false or res2 == false) and 'compiling shader (or failed: see custom_shaders_patch.log)'
        or ('drawn on GLASS_EXT_MRR (' .. (dz.title or dz.name) .. ')')
    if mirror then t.mirrorStatus = msg else t.status = msg; t.mainDraws = (t.mainDraws or 0) + 1 end
end
-- 268i: in some cameras (F6 onboard) this car's body rain params are never the last b5 at the two hooks below, so the
-- latch also tries at every other main-view hook (which one takes it: FRAME_MAIN editor, debug)
for _, hk in ipairs({ { 'main.track.opaque', 'track.opaque' }, { 'main.track.transparent', 'track.transparent' },
    { 'main.smoke', 'smoke' } }) do
    render.on(hk[1], function()
        local ok, err = pcall(rainDynamicSceneCopyState.frameRainLatch, hk[2])
        if not ok then rainDynamicSceneCopyState.frameRain.latchStatus = 'latch error: ' .. tostring(err) end
    end)
end
render.on('main.root.opaque', function()   -- 268d: second chance to catch this car's rain params in b5
    local fr = rainDynamicSceneCopyState.frameRain
    fr.frame = (fr.frame or 0) + 1
    local ok, err = pcall(rainDynamicSceneCopyState.frameRainLatch, 'opaque')
    if not ok then fr.latchStatus = 'latch error: ' .. tostring(err) end
end)
render.on('main.root.transparent', function()
    local st = rainDynamicSceneCopyState
    if st.tintExt.viewKey and st.tintExt.viewKey == st.renderViewKey() then return end   -- 263d: drawn before the rain
    local ok, err = pcall(rainDynamicSceneCopyState.tintExtDraw, false)
    if not ok then rainDynamicSceneCopyState.tintExt.status = 'error: ' .. tostring(err) end
end)
render.on('mirror.root.transparent', function()
    local ok, err = pcall(rainDynamicSceneCopyState.tintExtDraw, true)
    if not ok then rainDynamicSceneCopyState.tintExt.mirrorStatus = 'error: ' .. tostring(err) end
end)
-- Section 266b: the clear tear-off tabs (GLASS_STICKER_MRR) as a thin film, drawn after the exterior tint (same views).
-- Shares the tint pass's sun / environment mip values (tv); premultiplied blend is set by the caller.
rainDynamicSceneCopyState.stickerFilmDraw = function(mirror, tv, meshName, maskFile)
    local st = rainDynamicSceneCopyState
    local t, r = st.tintExt, cfg.RUNTIME
    local e = st.visorLayerEditor(meshName)
    if not e or not e.targetMesh or #e.targetMesh == 0 then t.filmStatus = meshName .. ' not found'; return end
    if e.visible == false then t.filmStatus = meshName .. ' hidden'; return end
    t.films = t.films or {}
    if not t.filmSrc then
        local f = io.open(appFolder .. '/shaders/visorStickerFilm.hlsl', 'rb')
        if not f then t.filmStatus = 'shader file missing'; return end
        t.filmSrc = f:read('*a'); f:close()
    end
    local p = t.films[meshName]
    if not p then
        p = { transform = 'original', async = true, shader = t.filmSrc, values = {}, xf = mat4x4(),
            textures = { txFilmMask = maskFile, txFilmPattern = appFolder .. '/texture/GLASS/MRR/coat_adhesion.png',
                txFilmNormal = appFolder .. '/texture/GLASS/MRR/coat_film_normal.png' } }
        t.films[meshName] = p
    end
    local v = p.values
    p.mesh = e.targetMesh
    local push = r.RAIN_VISOR_OPTICS_TINT_EXT_PUSH or 0.002
    p.transform = 'original'
    if not mirror and push > 0 then
        p.xf:set(e.targetMesh:getWorldTransformationRaw())
        local dir = ac.getSim().cameraPosition - p.xf.position
        local len = dir:length()
        if len > 1e-4 then p.xf.position = p.xf.position + dir * (push * 1.5 / len) end   -- just over the tint copy
        p.transform = p.xf
    end
    v.gFilmT = r.RAIN_VISOR_OPTICS_STICKER_FILM_T or 0.92
    v.gFilmR0 = r.RAIN_VISOR_OPTICS_STICKER_FILM_R0 or 0.045
    v.gFilmMip = r.RAIN_VISOR_OPTICS_STICKER_FILM_MIP or 0.5
    v.gFilmWave = r.RAIN_VISOR_OPTICS_STICKER_FILM_WAVE or 0.06
    v.gFilmWaveScale = r.RAIN_VISOR_OPTICS_STICKER_FILM_WAVE_SCALE or 12
    v.gFilmEdge = r.RAIN_VISOR_OPTICS_STICKER_FILM_EDGE or 0.6
    v.gFilmEdgePx = r.RAIN_VISOR_OPTICS_STICKER_FILM_EDGE_PX or 1.5
    v.gFilmHaze = r.RAIN_VISOR_OPTICS_STICKER_FILM_HAZE or 0.15
    v.gFilmDebug = r.RAIN_VISOR_OPTICS_STICKER_FILM_DEBUG and 1 or 0
    v.gFilmInk = r.RAIN_VISOR_OPTICS_STICKER_FILM_INK or 1
    v.gFilmAdh = meshName == 'GLASS_COAT_MRR' and (r.RAIN_VISOR_OPTICS_COAT_FILM_ADHESION or 0) or 0   -- 266d
    v.gFilmNormal = meshName == 'GLASS_COAT_MRR' and (r.RAIN_VISOR_OPTICS_COAT_FILM_NORMAL or 1) or 0   -- 266h
    v.gFilmHlMip, v.gFilmHlRel, v.gFilmHlGain, v.gFilmEnvMip = tv.gTintHlMip, tv.gTintHlRel, tv.gTintHlGain, tv.gTintEnvMip
    v.gFilmHlMax = tv.gTintHlMax
    v.gFilmSunDir, v.gFilmSunColor = tv.gTintSunDir, tv.gTintSunColor
    v.gFilmSunExp, v.gFilmSunGain, v.gFilmSunExp2, v.gFilmSunGain2 = tv.gTintSunExp, tv.gTintSunGain, tv.gTintSunExp2, tv.gTintSunGain2
    local ok, res = pcall(render.mesh, p)
    t.filmStatus = not ok and ('draw error: ' .. tostring(res)) or res == false and 'compiling shader (or failed: see custom_shaders_patch.log)'
        or ('film drawn' .. (st.mrrClean.coatFilm and ' | COAT' or '') .. (st.mrrClean.film and ' | STICKER' or ''))
end
-- dev knobs (Visor layer -> EXT item)
-- 266f: the exterior passes are set on their own *_MRR mesh (KN5 tab -> Click to Edit), as band / fabric (section 175).
-- A mesh drawn by our shader hides its legacy KN5 parameters (section 176 rule): EXT (tint pass over the clear EXT
-- texture), COAT / STICKER (film pass; native light zeroed). INT keeps its KN5 material (3 keys overridden, below).
rainDynamicSceneCopyState.mrrLegacyReplaced = function(name)
    local st = rainDynamicSceneCopyState
    local m, r = st.mrrClean, cfg.RUNTIME
    if name == 'GLASS_EXT_MRR' and m.extClear and r.RAIN_VISOR_OPTICS_TINT_EXT ~= false then
        return 'the exterior tint pass draws this glass (shaders/visorTintExterior.hlsl; the native reflection is subtracted)'
    elseif name == 'GLASS_COAT_MRR' and m.coatFilm then
        return 'the film pass draws this sheet (shaders/visorStickerFilm.hlsl; native diffuse alpha and light set to 0)'
    elseif name == 'GLASS_STICKER_MRR' and m.film then
        return 'the film pass draws these tabs (shaders/visorStickerFilm.hlsl; native diffuse alpha and light set to 0)'
    end
end
do
    local function sl(...) return rainDynamicSceneCopyState.rainUISlider(...) end
    local function ck(...) return rainDynamicSceneCopyState.rainUICheck(...) end
    local function mrrCommon()
        local st = rainDynamicSceneCopyState
        ui.text('Exterior *_MRR surfaces (section 264; outside cameras + car mirrors)')
        ck('  clean *_MRR surfaces + clear EXT glass (texture/GLASS/MRR; off = KN5 originals)', 'RAIN_VISOR_OPTICS_MRR_CLEAN')
        ck('  also in the cockpit (car mirrors; off = outside cameras only)', 'RAIN_VISOR_OPTICS_MRR_CLEAN_COCKPIT')
        ui.text('  MRR surfaces: ' .. (st.mrrClean.status or 'idle'))
    end
    local function filmShared()
        local st = rainDynamicSceneCopyState
        ui.text('Film look (shared by GLASS_COAT_MRR and GLASS_STICKER_MRR; section 266b)')
        sl('  film transmittance', 'RAIN_VISOR_OPTICS_STICKER_FILM_T', 0.5, 1.0, '%.2f')
        sl('  film R0', 'RAIN_VISOR_OPTICS_STICKER_FILM_R0', 0.0, 0.2, '%.3f')
        sl('  film reflection mip', 'RAIN_VISOR_OPTICS_STICKER_FILM_MIP', 0.0, 6.0, '%.1f')
        sl('  film waviness', 'RAIN_VISOR_OPTICS_STICKER_FILM_WAVE', 0.0, 0.3, '%.3f')
        sl('  film waviness scale', 'RAIN_VISOR_OPTICS_STICKER_FILM_WAVE_SCALE', 1.0, 40.0, '%.1f')
        sl('  cut edge brightness', 'RAIN_VISOR_OPTICS_STICKER_FILM_EDGE', 0.0, 3.0, '%.2f')
        sl('  cut edge width (px)', 'RAIN_VISOR_OPTICS_STICKER_FILM_EDGE_PX', 0.2, 6.0, '%.1f')
        sl('  film haze', 'RAIN_VISOR_OPTICS_STICKER_FILM_HAZE', 0.0, 1.0, '%.2f')
        ui.text('  (highlights and sun lobes follow GLASS_EXT_MRR)')
        ck('  debug: cyan = film coverage', 'RAIN_VISOR_OPTICS_STICKER_FILM_DEBUG')
        ui.text('  film: ' .. (st.tintExt.filmStatus or ((st.mrrClean.film or st.mrrClean.coatFilm) and 'waiting'
            or 'off (MRR clean off or no mask)')))
    end
    -- 268y: rain axis map from the latched Q (texels 8..10), from the draw's 1 Hz latch readback (268x only updated it
    -- while the editor was open, so the flow ran backwards until then)
    rainDynamicSceneCopyState.frameRainQMap = function(fr, data, lf)
        local c = rgbm()
        -- 268w: Q (texels 8..10) = rain-space images of the car side / up / look. The reference axes
        -- (helmet mesh, or car) go through it to find which rain axis (and sign) each one becomes
        local Q = {}
        for qi = 1, 3 do data:colorTo(c, 7 + qi, 0); Q[qi] = vec3(c.rgb.r, c.rgb.g, c.rgb.b) end
        local simQ = ac.getSim()
        local carQ = ac.getCar(math.max(simQ.focusedCar or 0, 0))
        if carQ and Q[1]:length() > 0.5 and Q[2]:length() > 0.5 and Q[3]:length() > 0.5
            and lf > 0 then
            -- 268x: reference = car axes (as in 268q, the only state with the right direction): the map is
            -- Q snapped to its nearest signed permutation, so the head turn inside Q is left out
            local ref = { carQ.side, carQ.up, carQ.look }
            local img = {}
            for k = 1, 3 do
                local n = ref[k]
                img[k] = Q[1] * n:dot(carQ.side) + Q[2] * n:dot(carQ.up) + Q[3] * n:dot(carQ.look)
            end
            local map, txt = {}, {}
            for j = 1, 3 do
                local bk, bs, bv = 1, 1, -1
                for k = 1, 3 do
                    local v = j == 1 and img[k].x or j == 2 and img[k].y or img[k].z
                    if math.abs(v) > bv then bk, bs, bv = k, v < 0 and -1 or 1, math.abs(v) end
                end
                map[j] = { bk, bs }
                txt[j] = ({ 'x', 'y', 'z' })[j] .. '=' .. (bs < 0 and '-' or '+') .. ({ 'side', 'up', 'look' })[bk]
            end
            fr.rainMap = map
            fr.rainMapText = table.concat(txt, ' ') .. ' (car axes, Q snapped)'
        end
    end
    rainDynamicSceneCopyState.mrrEditorUI = {
        FRAME_MAIN = function()   -- 268c
            local st = rainDynamicSceneCopyState
            local r = cfg.RUNTIME
            ui.text('CSP car rain on the shell (section 268; outside cameras + car mirrors)')
            ck('  draw CSP car rain (drops, streaks, tiny drops; CSP maps and wind)', 'RAIN_VISOR_OPTICS_FRAME_RAIN')
            sl('  exposure (x car body wetness)', 'RAIN_VISOR_OPTICS_FRAME_RAIN_EXPOSURE', 0.0, 2.0, '%.2f')
            ck('  CSP rain shadow (no drops under cover)', 'RAIN_VISOR_OPTICS_FRAME_RAIN_SHADOW')
            sl('  hidden driver head: helmet / face scale (CSP rain needs >= ~0.38)', 'RAIN_VISOR_HEAD_SHRINK', 0.01, 1.0, '%.3f')
            ck('  debug: drop mask (green; red = latched rain params older than 30 frames)', 'RAIN_VISOR_OPTICS_FRAME_RAIN_DEBUG')
            local fr = st.frameRain
            ui.text('  outside: ' .. tostring(fr.status) .. ' | mirror: ' .. tostring(fr.mirrorStatus or '-'))
            if r.RAIN_VISOR_OPTICS_FRAME_RAIN_DEBUG then
                ui.textWrapped('  head hide: ' .. tostring(st.helmetHide.status))
                ui.text('  ' .. tostring(fr.latchStatus or 'latch: -'))
                ui.text('  rain axes (from latched Q): ' .. tostring(fr.rainMapText or 'not known yet'))
            end
        end,
        GLASS_EXT_MRR = function()
            local st = rainDynamicSceneCopyState
            mrrCommon()
            ui.separator()
            ui.text('Exterior tint pass (section 263)')
            ck('  draw the exterior tint pass', 'RAIN_VISOR_OPTICS_TINT_EXT')
            sl('  tint amount (0 = native clear glass)', 'RAIN_VISOR_OPTICS_TINT_EXT_AMOUNT', 0.0, 1.0, '%.2f')
            sl('  mirror gain', 'RAIN_VISOR_OPTICS_TINT_EXT_GAIN', 0.0, 4.0, '%.2f')
            sl('  mirror cubemap mip (gloss)', 'RAIN_VISOR_OPTICS_TINT_EXT_MIP', 0.0, 6.0, '%.1f')
            sl('  subtract the native clear reflection (x)', 'RAIN_VISOR_OPTICS_TINT_EXT_NATIVE_SUB', 0.0, 1.0, '%.2f')
            sl('  subtract native reflection under the clear EXT texture', 'RAIN_VISOR_OPTICS_TINT_EXT_NATIVE_SUB_CLEAR', 0.0, 1.0, '%.2f')
            sl('  native clear glass transmittance (T is divided by it)', 'RAIN_VISOR_OPTICS_TINT_EXT_CLEAR_T', 0.3, 1.0, '%.2f')
            sl('  through-view path (2 = in and back out; 1 = single pass)', 'RAIN_VISOR_OPTICS_TINT_EXT_PATH_K', 1.0, 3.0, '%.2f')
            sl('  helmet interior shade (lower = mirror hides the housing more)', 'RAIN_VISOR_OPTICS_TINT_EXT_SHADE', 0.05, 1.0, '%.2f')
            sl('  mirror transmission colour (0 grey, 1 complement)', 'RAIN_VISOR_OPTICS_TINT_EXT_T_CHROMA', 0.0, 1.0, '%.2f')
            sl('  gradient top colour at texture v (GLASS_EXT v: -0.975 top .. -0.017 bottom)', 'RAIN_VISOR_OPTICS_TINT_EXT_GRAD_TOP_V', -1.0, 0.0, '%.3f')
            sl('  gradient bottom colour at texture v', 'RAIN_VISOR_OPTICS_TINT_EXT_GRAD_BOTTOM_V', -1.0, 0.0, '%.3f')
            ui.separator()
            ui.text('Night / tunnel: interior luminance cap (section 266)')
            ck('  cap the through-view interior to K x the environment light', 'RAIN_VISOR_OPTICS_TINT_EXT_LUM_CAP')
            sl('  cap K (interior albedo)', 'RAIN_VISOR_OPTICS_TINT_EXT_LUM_K', 0.02, 2.0, '%.2f')
            sl('  environment cubemap mip', 'RAIN_VISOR_OPTICS_TINT_EXT_ENV_MIP', 2.0, 10.0, '%.1f')
            ck('  debug: red = capped (G / B = cap factor)', 'RAIN_VISOR_OPTICS_TINT_EXT_LUM_DEBUG')
            if cfg.RUNTIME.RAIN_VISOR_OPTICS_TINT_EXT_LUM_CAP ~= false then
                pcall(st.tintExtLumDiag)
                ui.text('  ' .. (st.tintExt.diagStatus or 'cap check: waiting for an outside view'))
            end
            ui.separator()
            ui.text('Highlights (section 266b / c; also used by the film)')
            sl('  sun glint gain', 'RAIN_VISOR_OPTICS_TINT_EXT_SUN_GAIN', 0.0, 100.0, '%.1f')
            sl('  sun glint exponent', 'RAIN_VISOR_OPTICS_TINT_EXT_SUN_EXP', 50.0, 3000.0, '%.0f')
            sl('  broad sun lobe gain', 'RAIN_VISOR_OPTICS_TINT_EXT_SUN_GAIN2', 0.0, 1.0, '%.2f')
            sl('  broad sun lobe exponent', 'RAIN_VISOR_OPTICS_TINT_EXT_SUN_EXP2', 5.0, 400.0, '%.0f')
            sl('  light-source highlight gain', 'RAIN_VISOR_OPTICS_TINT_EXT_HL_GAIN', 0.0, 4.0, '%.2f')
            sl('  highlight threshold (x surroundings)', 'RAIN_VISOR_OPTICS_TINT_EXT_HL_REL', 1.0, 20.0, '%.1f')
            sl('  highlight mip (broadness)', 'RAIN_VISOR_OPTICS_TINT_EXT_HL_MIP', 0.0, 6.0, '%.1f')
            sl('  highlight boost cap (night lamps)', 'RAIN_VISOR_OPTICS_TINT_EXT_HL_MAX', 0.0, 50.0, '%.1f')
            ck('  debug: green = highlight fires (no tint)', 'RAIN_VISOR_OPTICS_TINT_EXT_HL_DEBUG')
            sl('  visor waviness (normal tilt)', 'RAIN_VISOR_OPTICS_TINT_EXT_WAVE', 0.0, 0.1, '%.3f')
            sl('  waviness scale', 'RAIN_VISOR_OPTICS_TINT_EXT_WAVE_SCALE', 0.5, 20.0, '%.1f')
            ui.separator()
            ui.text('Placement / debug')
            sl('  normal sign (-1 flips; use if nothing draws from outside)', 'RAIN_VISOR_OPTICS_TINT_EXT_NORMAL_SIGN', -1.0, 1.0, '%.0f')
            ck('  band mask (off = whole glass)', 'RAIN_VISOR_OPTICS_TINT_EXT_USE_BAND')
            ck('  debug: magenta = glass part, also in first person', 'RAIN_VISOR_OPTICS_TINT_EXT_DEBUG')
            sl('  push toward the camera (main view; z-fighting with the native glass)', 'RAIN_VISOR_OPTICS_TINT_EXT_PUSH', 0.0, 0.01, '%.4f m')
            ck('  depth test off (fallback if nothing shows; draws through occluders)', 'RAIN_VISOR_OPTICS_TINT_EXT_DEPTH_OFF')
            ui.text(string.format('  main draws %d | skipped inside captures %d | mirror: %s', st.tintExt.mainDraws or 0,
                st.tintExt.skipCapture or 0, st.tintExt.mirrorStatus or 'not drawn'))
            ui.text('  ' .. (st.tintExt.status or ''))
        end,
        GLASS_COAT_MRR = function()
            mrrCommon()
            ui.separator()
            ui.text('Tear-off sheet film (section 266c / d)')
            ck('  draw the sheet as clear film (off = KN5 grey coating)', 'RAIN_VISOR_OPTICS_COAT_FILM')
            sl('  logo engraving (clearer letters)', 'RAIN_VISOR_OPTICS_STICKER_FILM_INK', 0.0, 2.0, '%.2f')
            sl('  centre adhesion pattern (0 = clean centre)', 'RAIN_VISOR_OPTICS_COAT_FILM_ADHESION', 0.0, 1.0, '%.2f')
            sl('  sheet normal map strength', 'RAIN_VISOR_OPTICS_COAT_FILM_NORMAL', 0.0, 3.0, '%.2f')
            ui.separator()
            filmShared()
        end,
        GLASS_STICKER_MRR = function()
            mrrCommon()
            ui.separator()
            ui.text('Tear-off tab film (section 266b)')
            ck('  draw the tabs as clear film (off = KN5 white tabs)', 'RAIN_VISOR_OPTICS_STICKER_FILM')
            ui.separator()
            filmShared()
        end,
        GLASS_INT_MRR = function()
            mrrCommon()
            ui.separator()
            ui.text('Under MRR clean these override ksSpecular / ksSpecularEXP / fresnelMaxLevel above (section 264a):')
            sl('  specular (riser)', 'RAIN_VISOR_OPTICS_MRR_INT_SPEC', 0.0, 2.0, '%.2f')
            sl('  specular exponent', 'RAIN_VISOR_OPTICS_MRR_INT_SPEC_EXP', 20.0, 1000.0, '%.0f')
            sl('  fresnel max', 'RAIN_VISOR_OPTICS_MRR_INT_FRESNEL_MAX', 0.0, 1.0, '%.2f')
        end,
    }
end
-- Visor layer -> EXT item: the first-person eye gate only (266f: the exterior passes are on the *_MRR meshes)
rainDynamicSceneCopyState.tintExtDevUI = function(sl, ck)
    ui.separator()
    ui.textWrapped('Exterior view (outside cameras / car mirrors): KN5 tab -> Click to Edit on GLASS_EXT_MRR (tint, cap, '
        .. 'highlights), GLASS_COAT_MRR / GLASS_STICKER_MRR (film), GLASS_INT_MRR.')
    ck('Eye stack only with the eye inside the visor (section 263c; off = old behaviour, flickers outside)', 'RAIN_VISOR_OPTICS_EYE_GATE')
    sl('  eye inside: camera within (m of the visor pivot)', 'RAIN_VISOR_OPTICS_EYE_INSIDE_M', 0.1, 1.0, '%.2f m')
    ui.text('  eye: ' .. (rainDynamicSceneCopyState.eyeOutside and 'outside -> native visor + exterior tint' or 'inside -> eye stack'))
end
-- Config tab (UX): tint on / off, preset swatches, user colours
rainDynamicSceneCopyState.tintStrength = function(r, p)   -- stored rgb = hue x strength
    local K = 'RAIN_VISOR_OPTICS_STACK_'
    local c = rgb(r[K .. p .. '_R'] or .2, r[K .. p .. '_G'] or .2, r[K .. p .. '_B'] or .2)
    local s = math.max(c.r, c.g, c.b, 1e-4)
    return rgb(c.r / s, c.g / s, c.b / s), s
end
rainDynamicSceneCopyState.tintConfigUI = function()
    local st = rainDynamicSceneCopyState
    local r = cfg.RUNTIME
    local stack = st.tintStack()
    ui.text('Visor tint')
    if not stack then ui.textWrapped('  the optics module is not loaded'); return end
    local K = 'RAIN_VISOR_OPTICS_STACK_'
    local changed = false
    local cur = stack.presetIndex()
    local on = cur > 1
    if ui.checkbox('Tinted visor##tinton', on) then
        if on then r[K .. 'LAST'] = cur; r[K .. 'PRESET'] = 1
        else local last = math.floor(r[K .. 'LAST'] or 3); r[K .. 'PRESET'] = last > 1 and last <= #stack.PRESETS and last or 3 end
        changed = true
    end
    if ui.itemHovered() then
        ui.setTooltip('Off = the clear visor (baseline). On = the chosen tint, in first person and seen from outside.')
    end
    if on then
        local n = 0
        for _, i in ipairs(stack.ORDER) do
            if i > 1 then
                local p = stack.PRESETS[i]
                if n % 3 ~= 0 then ui.sameLine(0, 14) end
                if ui.colorButton('##tsw' .. i, stack.swatch(i), ui.ColorPickerFlags.NoPicker + ui.ColorPickerFlags.NoTooltip
                    + ui.ColorPickerFlags.NoDragDrop + ui.ColorPickerFlags.NoAlpha, vec2(16, 16)) and cur ~= i then
                    r[K .. 'PRESET'] = i; changed = true
                end
                ui.sameLine(0, 4)
                if ui.radioButton(p.name .. '##tpr' .. i, cur == i) then r[K .. 'PRESET'] = i; changed = true end
                n = n + 1
            end
        end
        if stack.PRESETS[cur].user then
            -- 263d: persistent colour objects. A fresh rgb per frame (normalised to max 1) lost the picker's edits (stuck
            -- at white). Each picker edits the stored colour itself (value = strength); it re-syncs from the runtime only
            -- when the runtime changed elsewhere (slider, preset), and writes back whenever the object differs.
            local pick = ui.ColorPickerFlags.NoAlpha + ui.ColorPickerFlags.PickerHueBar + ui.ColorPickerFlags.DisplayRGB
            st.tintPick = st.tintPick or {}
            local function picker(id, p)
                local kr, kg, kb = K .. p .. '_R', K .. p .. '_G', K .. p .. '_B'
                local e = st.tintPick[p]
                if not e then e = { c = rgb(), last = rgb(-1, -1, -1) }; st.tintPick[p] = e end
                local rr, gg, bb = r[kr] or .2, r[kg] or .2, r[kb] or .2
                local function diff(c, x, y, z) return math.abs(c.r - x) + math.abs(c.g - y) + math.abs(c.b - z) > 1e-4 end   -- rgb is float32
                if diff(e.last, rr, gg, bb) then e.c:set(rr, gg, bb); e.last:set(rr, gg, bb) end
                ui.colorButton(id, e.c, pick, vec2(40, 18))
                if diff(e.last, e.c.r, e.c.g, e.c.b) then
                    local c = e.c
                    r[kr], r[kg], r[kb] = math.clamp(c.r, 0, 1), math.clamp(c.g, 0, 1), math.clamp(c.b, 0, 1)
                    e.last:set(r[kr], r[kg], r[kb])
                    return true
                end
                return false
            end
            local function scale(p, from, to)   -- keep the hue, change the strength (max channel)
                local f = to / math.max(from, 1e-4)
                for _, ch in ipairs({ '_R', '_G', '_B' }) do r[K .. p .. ch] = math.clamp((r[K .. p .. ch] or .2) * f, 0, 1) end
            end
            if picker('##ttint', 'TINT') then changed = true end
            ui.sameLine(0, 8)
            local _, s = st.tintStrength(r, 'TINT')
            ui.setNextItemWidth(200)
            local ns, e = ui.slider('tint: light through##tts', s * 100, 2, 100, '%.0f %%')
            if e then scale('TINT', s, ns / 100); changed = true end
            local mOn = (r[K .. 'MIRROR'] or 0) > 0
            if ui.checkbox('Mirror coating##tmir', mOn) then r[K .. 'MIRROR'] = mOn and 0 or 1; changed = true; mOn = not mOn end
            if mOn then
                if picker('##tmc', 'MIRROR') then changed = true end
                ui.sameLine(0, 8)
                local _, ms = st.tintStrength(r, 'MIRROR')
                ui.setNextItemWidth(200)
                local nm, em = ui.slider('mirror strength##tms', ms * 100, 2, 80, '%.0f %%')
                if em then
                    local _, m2 = st.tintStrength(r, 'MIRROR2')
                    scale('MIRROR', ms, nm / 100); scale('MIRROR2', m2, nm / 100 * m2 / math.max(ms, 1e-4))
                    changed = true
                end
                local gOn = (r[K .. 'MIRROR_GRAD'] or 0) > 0
                if ui.checkbox('Gradient to a second colour (bottom, seen from outside)##tgr', gOn) then
                    r[K .. 'MIRROR_GRAD'] = gOn and 0 or 1; changed = true; gOn = not gOn
                end
                if gOn then
                    if picker('##tmc2', 'MIRROR2') then changed = true end
                    ui.sameLine(0, 8)
                    ui.text('bottom colour')
                end
            end
        end
        local s, x = stack.normal(true), stack.exterior()
        local m = x and x.top or { 0, 0, 0 }
        ui.text(string.format('  light through %.0f / %.0f / %.0f %% | mirror outside %.0f / %.0f / %.0f %%',
            s.t[1] * 100, s.t[2] * 100, s.t[3] * 100, m[1] * 100, m[2] * 100, m[3] * 100))
    end
    ui.textWrapped('  outside view: ' .. (st.tintExt.status or ''))
    if changed then st.materialSettings:markDirty() end
end
rainDynamicSceneCopyState.configTabUI = function()
    local st = rainDynamicSceneCopyState
    local s = st.camStore
    local cur = st.vdCameraEntry()
    ui.text('Current camera: ' .. (cur and cur[2] or '?') .. ' | active profile ' .. tostring(activeProfile)
        .. (st.camHidden and ' | visor hidden for this camera' or ''))
    ui.textWrapped('Per camera: the profile it switches to when the camera becomes active (0 = keep the current one; '
        .. 'nothing is written to settings.ini), and where the visor mesh anchors.')
    ui.separator()
    for _, c in ipairs(st.vdCameras) do
        local key = c[1]
        local isCur = cur and cur[1] == key
        if isCur then ui.textColored('> ' .. c[2], rgbm(0.5, 1, 0.5, 1)) else ui.text('  ' .. c[2]) end
        ui.sameLine(260, 0)
        ui.setNextItemWidth(150)
        local pv = s['prof_' .. key] or 0
        local nv = ui.slider('##camprof_' .. key, pv, 0, 3, pv < 0.5 and 'profile: keep' or 'profile %.0f')
        nv = math.floor(nv + 0.5)
        if nv ~= pv then
            s['prof_' .. key] = nv
            if isCur then st.camKey = nil end   -- apply now
        end
        ui.sameLine(0, 12)
        ui.setNextItemWidth(190)
        local av = s['anchor_' .. key] or 1
        local na, changed = ui.combo('##camanc_' .. key, av, st.camAnchorNames)
        if changed and na and na ~= av then s['anchor_' .. key] = na end
    end
    ui.separator()
    rainDynamicSceneCopyState.tintConfigUI()   -- section 263
    ui.separator()
    ui.text('Driver neck anchor')
    ui.setNextItemWidth(220)
    local nb, bch = ui.combo('anchor bone##cambone', s.anchorBone or 1, { 'DRIVER:RIG_Nek (neck)', 'DRIVER:RIG_Head (head)' })
    if bch and nb and nb ~= (s.anchorBone or 1) then
        s.anchorBone = nb
        st.camNeckRef, st.camNeckCar, st.camNeckRetry, st.camNeckStatus = nil, nil, 0, nil
        if st.camNeckAttached then cameraAnchor:setParent(carsRoot); st.camNeckAttached = nil end
    end
    ui.textWrapped('  ' .. (st.camNeckStatus or 'visor pivot on the bone pivot, plus the offset / rotation below'))
    -- 260b: offset (bone axes, m) and rotation (deg) from the bone pivot; no calibration
    for _, it in ipairs({ { 'nOffX', 'offset side##nox', -0.3, 0.3, '%.3f m' }, { 'nOffY', 'offset up##noy', -0.3, 0.3, '%.3f m' },
        { 'nOffZ', 'offset look##noz', -0.3, 0.3, '%.3f m' }, { 'nPitch', 'pitch##npi', -30, 30, '%.1f deg' },
        { 'nYaw', 'yaw##nya', -30, 30, '%.1f deg' }, { 'nRoll', 'roll##nro', -30, 30, '%.1f deg' } }) do
        ui.setNextItemWidth(220)
        local v, ch = ui.slider(it[2], s[it[1]] or 0, it[3], it[4], it[5])
        if ch then
            s[it[1]] = v
            if st.v2cStore['on_' .. activeProfile] == 1 then applyActiveProfileToRuntime() end   -- 262a
        end
    end
    if ui.button('Reset offset / rotation##nreset') then
        s.nOffX, s.nOffY, s.nOffZ, s.nPitch, s.nYaw, s.nRoll = 0, 0.113, 0.015, 0, 0, 0
        if st.v2cStore['on_' .. activeProfile] == 1 then applyActiveProfileToRuntime() end
    end
    if st.camNeckAttached and st.camNeckEyeDev then
        ui.text(string.format('  real camera to the visor pivot: %.1f mm (optics re-bake when this changes)', st.camNeckEyeDev * 1000))
    end
    ui.separator()
    -- section 261: per-profile FOV (set in the NeckFX cockpit-camera settings, FOV per profile, 0 = game FOV)
    ui.textWrapped(rainDynamicSceneCopyState.fovOverride.status or '')
    ui.separator()
    if not st.neckDiag then   -- section 257: neck / camera diagnostics, loaded on first view of the tab
        local factory, err = st.loadRuntimeModule('neck_diag.lua')
        st.neckDiag = factory and factory(ac.getFolder(ac.FolderID.ScriptOrigin)) or false
        st.neckDiagErr = err
    end
    if st.neckDiag then st.neckDiag:ui() else ui.text('neck diagnostics: ' .. tostring(st.neckDiagErr)) end
end

------------------------------------------------------------
-- Update Visor transform
------------------------------------------------------------
local prevPos = nil
local prevForward = nil
local textDebugDeltaPos = nil
local textDebugPos = nil
local textDebugCamRotation = nil
local function updateVisorTransform()

    
    --------------------------------------------------------
    -- Get camera position
    --------------------------------------------------------

    local position =
        ac.getCameraPosition()


    --------------------------------------------------------
    -- Debug logger: Position delta 
    --------------------------------------------------------
    if cfg.RUNTIME.DEBUG_DELTAPOS then
        
        if prevPos ~= nil and prevPos ~= position then
            textDebugDeltaPos = 'X: ' .. string.format('%.4f',position.x - prevPos.x) 
                                .. ', Y: ' .. string.format('%.4f',position.y - prevPos.y) 
                                .. ', Z: ' .. string.format('%.4f',position.z - prevPos.z)
            textDebugPos = 'X: ' .. string.format('%.4f',position.x) 
                                .. ', Y: ' .. string.format('%.4f',position.y) 
                                .. ', Z: ' .. string.format('%.4f',position.z)
        ac.log(
            appNameDebug .. ' ' .. textDebugDeltaPos
        )
        end
    
        prevPos = position
    end


    --------------------------------------------------------
    -- Get camera forward direction
    --------------------------------------------------------

    local forward =
        ac.getCameraForward()
    

    local up = ac.getCameraUp()

    -- section 255b: neck anchor = the rig parented to the neck bone (local pose set there); else the game camera
    if rainDynamicSceneCopyState.camNeckApply(rainDynamicSceneCopyState.camAnchorNeck == true) then return end

    --------------------------------------------------------
    -- Debug logger: Orientation (Forward) delta
    --------------------------------------------------------
    if cfg.RUNTIME.DEBUG_ROTATION then
        if prevForward ~= nil and prevForward ~= forward then

            --------------------------------------------------------
            -- 1. Delta Rotation
            --------------------------------------------------------
            -- -- 1. 성분별 Vector 차이 (x, y, z)
            -- local dX = forward.x - prevForward.x
            -- local dY = forward.y - prevForward.y
            -- local dZ = forward.z - prevForward.z

            -- -- 2. 이전 방향과의 각도 차이 (Degree)
            -- -- Inner product(내적)를 이용한 사이각 계산
            -- local dot = math.max(-1.0, math.min(1.0, forward:dot(prevForward)))
            -- local angleRad = math.acos(dot)
            -- local angleDeg = math.deg(angleRad)

            -- textDebugRotation = appNameDebug .. ' world rotation: ' .. string.format('%.2f°', angleDeg)
            --                     .. ' | Forward Delta X: ' .. string.format('%.4f', dX)
            --                     .. ', Y: ' .. string.format('%.4f', dY)
            --                     .. ', Z: ' .. string.format('%.4f', dZ)


            --------------------------------------------------------
            -- 2. AC-cam vs Visor Rotation Comparison 
            --------------------------------------------------------
            -- Cam fwd vector normalized
            local fwd = forward:normalize()

            -- Pitch: -90° ~ 90°
            local pitchRad = math.asin(math.max(-1.0, math.min(1.0, fwd.y)))
            local pitchDeg = math.deg(pitchRad)

            -- Yaw: -180° ~ 180°
            local yawRad = math.atan2(fwd.x, fwd.z)
            local yawDeg = math.deg(yawRad)

            textDebugCamRotation = 'World-Cam (Pitch ' .. string.format('%.1f°', pitchDeg)
                                .. ', Yaw ' .. string.format('%.1f°', yawDeg)
                                .. ') \t\t Fwd Vec (' .. string.format('%.3f', fwd.x) 
                                .. ', ' .. string.format('%.3f', fwd.y) 
                                .. ', ' .. string.format('%.3f', fwd.z) .. ')'

            ac.log(
                appNameDebug .. ' ' .. textDebugCamRotation
            )
        end
        prevForward = forward
    end


    --------------------------------------------------------
    -- Position
    --------------------------------------------------------
    
    cameraAnchor:setPosition(
    -- cameraRoot:setPosition(
        position
    )

    --------------------------------------------------------
    -- Orientation
    --
    -- Camera Root receives camera rotation directly.
    --
    -- Axis correction is handled by child node.
    --------------------------------------------------------

    cameraRoot:setOrientation(

        forward,

        (up or worldUp)
    )
end


------------------------------------------------------------
-- Update local offset
------------------------------------------------------------

local function updateOffset()


    --------------------------------------------------------
    -- Currently no G-force motion.
    --
    -- Offset is local to cameraRoot.
    --------------------------------------------------------

    offsetNode:setPosition(
        activeOffset
    )
end


------------------------------------------------------------
-- Update local offset
------------------------------------------------------------

local function updateMotion(dt)
    
    if not motionNode then
        return
    end


    ------------------------------------------------------------
    -- Disabled
    ------------------------------------------------------------
    if activeEnableMotion ~= 1 then

        motionCurrent:set(
            0,
            0,
            0
        )

        previousVelocity = nil

        motionNode:setPosition(
            motionCurrent
        )

        return
    end


    ------------------------------------------------------------
    -- Invalid delta time
    ------------------------------------------------------------

    if not dt or dt <= 0.000001 then
        ac.log(
            appNameDebug .. ' MOTION: Invalid delta time!'
        )
        return
    end

    
    ------------------------------------------------------------
    -- Player car
    ------------------------------------------------------------

    local playerCar = 
        ac.getCar(0)


    if not playerCar then
        return
    end


    ------------------------------------------------------------
    -- Vehicle velocity
    ------------------------------------------------------------

    local velocity = 
        playerCar.velocity


    if not velocity then
        return
    end


    ------------------------------------------------------------
    -- First frame
    ------------------------------------------------------------

    if previousVelocity == nil then

        previousVelocity =
            vec3(
                velocity.x,
                velocity.y,
                velocity.z
            )

        return
    end
    

    ------------------------------------------------------------
    -- World acceleration
    ------------------------------------------------------------

    local acceleration =
        vec3(
                (velocity.x - previousVelocity.x) / dt,
                (velocity.y - previousVelocity.y) / dt,
                (velocity.z - previousVelocity.z) / dt
            )


    ------------------------------------------------------------
    -- Save velocity
    ------------------------------------------------------------

    previousVelocity:set(
        velocity
    )


    ------------------------------------------------------------
    -- Camera basis
    ------------------------------------------------------------
    
    local cameraForward =
        ac.getCameraForward()

    if cameraForward:lengthSquared() < 0.000001 then
        return
    end


    ------------------------------------------------------------
    -- Copy forward vector
    --
    -- Do not modify CSP camera vector directly
    ------------------------------------------------------------

    local forward =
        vec3(
            cameraForward.x,
            cameraForward.y,
            cameraForward.z
        )

    forward:normalize()


    ------------------------------------------------------------
    -- Create fresh world up vector every frame
    --
    -- Never use global worldUp as a temporary calculation vector
    ------------------------------------------------------------

    local localWorldUp =
        vec3(
            0,
            1,
            0
        )


    ------------------------------------------------------------
    -- Camera right axis
    ------------------------------------------------------------

    local right =
        localWorldUp:cross(
            forward
        )

    if right:lengthSquared() < 0.000001 then
        return
    end

    right:normalize()


    ------------------------------------------------------------
    -- Camera up axis
    ------------------------------------------------------------

    local up =
        forward:cross(
            right
        )

    if up:lengthSquared() < 0.000001 then
        return
    end

    up:normalize()


    ------------------------------------------------------------
    -- Convert acceleration
    -- into camera-local coordinates
    ------------------------------------------------------------

    local accelerationX =
        acceleration:dot(right)

    local accelerationY =
        acceleration:dot(up)

    local accelerationZ =
        acceleration:dot(forward)


    ------------------------------------------------------------
    -- Inertial target
    --
    -- Opposite direction to acceleration
    ------------------------------------------------------------

    motionTarget.x =
            -accelerationX
            * activeMotionGainX
            * activeMotionSharpness

    motionTarget.y =
            -accelerationY
            * activeMotionGainY
            * activeMotionSharpness

    motionTarget.z =
            -accelerationZ
            * activeMotionGainZ
            * activeMotionSharpness


    ------------------------------------------------------------
    -- Axis limits
    ------------------------------------------------------------

    motionTarget.x =
        clampValue(

            motionTarget.x,

            -activeMotionLimitX,

            activeMotionLimitX
        )


    motionTarget.y =
        clampValue(

            motionTarget.y,

            -activeMotionLimitY,

            activeMotionLimitY
        )


    motionTarget.z =
        clampValue(

            motionTarget.z,

            -activeMotionLimitZ,

            activeMotionLimitZ
        )


    ------------------------------------------------------------
    -- Exponential smoothing
    ------------------------------------------------------------
    local smoothingAlpha =
        1.0
        -
        math.exp(
            -activeMotionSmoothing
            * dt
        )

    motionCurrent.x =
        motionCurrent.x
        +
        (
            motionTarget.x
            -
            motionCurrent.x
        )
        * smoothingAlpha


    motionCurrent.y =
        motionCurrent.y
        +
        (
            motionTarget.y
            -
            motionCurrent.y
        )
        * smoothingAlpha


    motionCurrent.z =
        motionCurrent.z
        +
        (
            motionTarget.z
            -
            motionCurrent.z
        )
        * smoothingAlpha


    ------------------------------------------------------------
    -- Apply
    ------------------------------------------------------------

    motionNode:setPosition(
        motionCurrent
    )
    

    ------------------------------------------------------------
    -- Debug
    ------------------------------------------------------------

    if cfg.RUNTIME.DEBUG_MOTION then

        textDebugMotion =
            string.format(

                'Accel: %.2f %.2f %.2f | Motion: %.4f %.4f %.4f',

                accelerationX,
                accelerationY,
                accelerationZ,

                motionCurrent.x,
                motionCurrent.y,
                motionCurrent.z
            )
    end
end


------------------------------------------------------------
-- Initialize custom shaders
------------------------------------------------------------

local function initShaders()
    local allLoaded = true
    for _, shader in ipairs(shaders) do
        if not shader.LOADED or not shader.HLSL
            or #shader.HLSL == 0
        then
            local file, err = io.open(shader.PATH, 'r')
            local source = nil
            if file then
                source = file:read('*a')
                file:close()
                -- CSP appends this source after its shader template. A UTF-8
                -- BOM is only legal at the start of the complete HLSL file.
                if source and source:sub(1, 3) == string.char(239, 187, 191) then
                    source = source:sub(4)
                end
            end
            if source and #source > 0 then
                shader.HLSL = '#line 1 "RealVisor/'..shader.ID..'.hlsl"\n'..source
                shader.LOADED = true
                shader.RETRY_LOGGED = false
                ac.log(appNameDebug .. ' SHADER LOADED: ' .. shader.ID
                    .. ' HLSL bytes=' .. tostring(#source)
                    .. ' path=' .. shader.PATH)
            else
                shader.HLSL = nil
                shader.LOADED = false
                allLoaded = false
                if not shader.RETRY_LOGGED then
                    ac.warn(appNameDebug .. ' HLSL not ready, retrying: '
                        .. shader.PATH .. ' error=' .. tostring(err))
                    shader.RETRY_LOGGED = true
                end
            end
        end
    end
    shaderInitialized = allLoaded
end


------------------------------------------------------------
-- DLSS shimmer tests (docs/RAINFX_VISOR_GLASS.md §6)
------------------------------------------------------------

rainDynamicSceneCopyState.visorClearMotion = function()
    local chain = { cameraAnchor, cameraRoot, offsetNode, motionNode,
        scaleNode, axisPitchNode, axisYawNode, axisRollNode, visor }
    for i = 1, 9 do
        if chain[i] then chain[i]:clearMotion() end
    end
end

render.on('main.track.opaque', function()
    if (rainDynamicSceneCopyState.offscreenCaptureActive or 0)>0 then return end
    if not visor or activeEnableMode ~= 1 or not cameraAnchor then
        return
    end
    local r = cfg.RUNTIME
    if r.RAIN_VISOR_MOTION_TEST_LATE then
        updateVisorTransform()
        if r.RAIN_VISOR_MOTION_TEST_CLEAR then
            rainDynamicSceneCopyState.visorClearMotion()
        end
    end
    local st = rainDynamicSceneCopyState
    local name = r.RAIN_VISOR_REDRAW_TEST_MESH or ''
    if st.visorRedrawName ~= name then
        if st.visorRedrawRef then st.visorRedrawRef:setVisible(true) end
        st.visorRedrawName = name
        st.visorRedrawRef = name ~= '' and visor:findMeshes(name) or nil
        if st.visorRedrawRef and #st.visorRedrawRef == 0 then
            ac.warn(appNameDebug .. ' Redraw test: mesh not found: ' .. name)
            st.visorRedrawRef = nil
        end
    end
    if st.visorRedrawRef then
        -- 2026-10-03 fix: `sim` is not a chunk-level local here; the former
        -- `sim.lightDirection` raised every frame AFTER the mesh was made
        -- visible and the render state changed (cull None / opaque blend /
        -- depth write leaked into the rest of the stage).
        local simNow = ac.getSim()
        st.visorRedrawRef:setVisible(true, false)
        render.setBlendMode(render.BlendMode.Opaque)
        render.setDepthMode(render.DepthMode.Normal)
        render.setCullMode(render.CullMode.None)
        local ok, err = pcall(render.mesh, {
            mesh = st.visorRedrawRef,
            transform = 'original',
            textures = {},
            values = { gTestLight = simNow and simNow.lightDirection or vec3(0, 1, 0) },
            shader = [[
                float4 main(PS_IN pin) {
                    float3 n = normalize(pin.NormalW);
                    float l = 0.30 + 0.70 * saturate(dot(n, gTestLight));
                    return pin.ApplyFog(float4(
                        gWhiteRefPoint * float3(0.55, 0.50, 0.45) * l, 1.0));
                }
            ]]
        })
        st.visorRedrawRef:setVisible(false, false)
        -- Opaque-stage defaults back for whatever draws next here.
        render.setCullMode(render.CullMode.Back)
        if not ok and not st.visorRedrawWarned then
            ac.warn(appNameDebug .. ' Redraw test: ' .. tostring(err))
            st.visorRedrawWarned = true
        end
    end
end)

------------------------------------------------------------
-- Main update
------------------------------------------------------------

function script.update(dt)
    -- Close any previous/aborted frame before early returns or model reloads.
    rainDynamicSceneCopyState.nativeCaptureHide()
    rainDynamicSceneCopyState.materialSettings:flush()
    rainDynamicSceneCopyState.rainfx2Lifecycle()   -- LIFE-1
    pcall(rainDynamicSceneCopyState.shadowCasterAudit)   -- section 252

    --------------------------------------------------------
    -- Initialize
    --------------------------------------------------------

    if not initialized then

        initializeScene()

        return
    end


    --------------------------------------------------------
    -- Shaders (LEGACY-2: the v1 rain flow update is gone)
    --------------------------------------------------------

    if not shaderInitialized then
        initShaders()
    end


    --------------------------------------------------------
    -- Driver Head Observation
    --
    -- IMPORTANT:
    -- This only reads the neck.
    -- It does NOT modify camera or visor.
    --------------------------------------------------------

    observeDriverHead(dt)

    pcall(rainDynamicSceneCopyState.cameraConfigUpdate)   -- section 255: per-camera profile / anchor / hidden
    pcall(rainDynamicSceneCopyState.f6CamUpdate)   -- section 267: F6 car camera corrections
    local okFov, errFov = pcall(rainDynamicSceneCopyState.fovOverrideUpdate)   -- section 261: per-profile FOV
    if not okFov then rainDynamicSceneCopyState.fovOverride.status = 'profile FOV: error: ' .. tostring(errFov) end


    if not visor then  

        ac.overrideCameraClipPlanes(nil, nil)

        return
    end


    --------------------------------------------------------
    -- Visibility
    --------------------------------------------------------

    visor:setVisible(
        activeEnableMode == 1 and true or false
    )


    if activeEnableMode ~= 1 then
        -- ac.log(appNameDebug .. ' cfg.RUNTIME.ENABLED = false update terminated')
        return
    end


    updateHelmetVisibility()


    --------------------------------------------------------
    -- Visor transform
    --------------------------------------------------------

    updateVisorTransform()


    --------------------------------------------------------
    -- Local offset
    --------------------------------------------------------

    updateOffset()


    --------------------------------------------------------
    -- G-force Motion 
    --------------------------------------------------------

    updateMotion(dt)


    --------------------------------------------------------
    -- Calibration
    --------------------------------------------------------

    applyScale()

    applyAxisCorrection()

    if cfg.RUNTIME.RAIN_VISOR_MOTION_TEST_CLEAR then
        rainDynamicSceneCopyState.visorClearMotion()
    end

    -- Hide native DUMMY sheets before engine render-list/shadow preparation,
    -- independently of whether cached optics is enabled. Explicit draws scope
    -- visibility to their callback and restore this hidden state afterward.
    local customStack=cfg.RUNTIME.RAIN_VISOR_LAYER and cfg.RUNTIME.RAIN_VISOR_SCENE_STACK
    rainDynamicSceneCopyState.visorLayerSceneHide(customStack or false)
    local state=rainDynamicSceneCopyState
    state.nativeGlassState=state.nativeGlassState or dofile(appFolder..'/native_glass_state.lua')({
        editor=function(name) return state.visorLayerEditor(name) end,runtime=cfg.RUNTIME,
        dirty=function() state.materialSettings:markDirty() end})
    state.nativeGlassState:update() -- before engine sun-shadow list preparation

    -- After camera tracking, offset, motion and calibration. Engine world-matrix
    -- updates follow this callback; enabling only at onSceneReady is too late.
    rainDynamicSceneCopyState.nativeCapturePrepare()
end


------------------------------------------------------------
-- Material Parameter Prototype: UI draw helpers
--
-- These only read/write extDirtValues (UI state). Nothing here
-- touches the material -- that only happens in
-- applyMaterialParams(), on "Refresh".
------------------------------------------------------------


local function drawFloatParam(editor, label, paramName, fmt)
    
    local entry = 
        editor.values[paramName]
        

    if not entry then
        
        ui.text(
            label .. ': N/A'
        )

        return
    end


    if editor.inputBuffers[paramName] == nil then

        editor.inputBuffers[paramName] =
            string.format(
                fmt or '%.3f', 
                entry.value
            )
    end

    
    local newText, changed, enterPressed =
    ui.inputText(
            label 
            .. '##'
            .. editor.id
            .. '_'
            .. paramName,

            editor.inputBuffers[paramName]
        )


    if changed then

        editor.inputBuffers[paramName] = 
        newText

        local numberValue = 
        tonumber(newText)

        if numberValue ~= nil then        

            entry.value = 
            numberValue
            entry.edited = true
        end
    end


    if enterPressed then

        materialInputApplyRequested = 
        true
    end
    
end


local function drawBoolParam(editor, label, paramName)
    
    local entry = 
        editor.values[paramName]

        if not entry then
        return
    end


    local changed, _ =
        ui.checkbox(
            label
            .. '##'
            .. editor.id
            .. '_'
            .. paramName,
            
            entry.value
        )

    if changed then

        entry.value = 
        not entry.value
        entry.edited = true
    end
end


local function drawVec2Param(editor, labelX, labelY, paramName, minV, maxV, fmt)

    local entry = 
        editor.values[paramName]
        
    if not entry then
        return
    end


    local nx, changedX =
        ui.slider(
            labelX, 
            entry.value.x, 
            minV, 
            maxV, 
            fmt or '%.3f'
        )


    if changedX then
        entry.value.x = nx
        entry.edited = true
    end


    ui.sameLine(0, 20)

    
    local ny, changedY =
    ui.slider(
            labelY, 
            entry.value.y, 
            minV, 
            maxV, 
            fmt or '%.3f'
        )


    if changedY then
        entry.value.y = ny
        entry.edited = true
    end
end


local function drawVec3Param(editor, label, paramName, minV, maxV, fmt)

    local entry = editor.values[paramName]

    if not entry then
        return
    end
    
    ui.text(label)

    local nx, cx = ui.slider(label .. ' R', entry.value.x, minV, maxV, fmt or '%.3f')
    if cx then entry.value.x = nx;entry.edited = true end

    local ny, cy = ui.slider(label .. ' G', entry.value.y, minV, maxV, fmt or '%.3f')
    if cy then entry.value.y = ny;entry.edited = true end

    local nz, cz = ui.slider(label .. ' B', entry.value.z, minV, maxV, fmt or '%.3f')
    if cz then entry.value.z = nz;entry.edited = true end
end    


------------------------------------------------------------
-- v0.4.0
-- Draw UI Integrated 
------------------------------------------------------------

local function drawMaterialParameters(editor)

    local currentGroup = 
        nil

    for _, paramDef in ipairs(
        editor.parameters
    ) do
        
        ------------------------------------------------------------
        -- Change Group
        ------------------------------------------------------------
        
        if paramDef.group
            and paramDef.group ~= currentGroup then
            
            if currentGroup ~= nil then
                
                ui.separator()
            end

            ui.text(
                paramDef.group
            )

            currentGroup = 
                paramDef.group
        end


        ------------------------------------------------------------
        -- Separeted UI Design by value types
        ------------------------------------------------------------
        
        if paramDef.type == 'float' then
            
            drawFloatParam(
                editor,

                paramDef.label
                    or paramDef.name,

                paramDef.name,

                paramDef.format
            )


        elseif  paramDef.type == 'bool' then

            drawBoolParam(

                editor,

                paramDef.label
                    or paramDef.name,

                paramDef.name
            )

        elseif paramDef.type == 'vec2' then

            drawVec2Param(

                editor,

                paramDef.labelX
                    or 'X',
                
                paramDef.labelY
                    or 'Y',
                
                paramDef.name,

                paramDef.rangeMin,

                paramDef.rangeMax,

                paramDef.format
            )

        elseif paramDef.type == 'vec3' then

            drawVec3Param(

                editor,

                paramDef.label
                    or paramDef.name,

                paramDef.name,

                paramDef.rangeMin,

                paramDef.rangeMax,

                paramDef.format
            )
        end
    end
end


------------------------------------------------------------
-- Material Parameter Prototype: floating editor window
--
-- ui.beginWindow / ui.endWindow open an auxiliary floating window
-- independent of the app's main window (per CSP's own ui.beginWindow
-- API) -- verify signature against your local CSP Lua docs if it
-- doesn't compile on your CSP build; ui.openPopup / ui.beginPopup
-- is the documented fallback.
-- NOTE: Use openPopup/beginPopup instead
------------------------------------------------------------


-- section 253: a popup body of a fixed, user-resizable size. Popups auto-size to their content (the INT editor grew to
-- almost the whole screen); the content now scrolls inside a child window and text wraps at its edge. The size is
-- kept per popup in ac.storage; drag the grip under the body to change it.
rainDynamicSceneCopyState.popupSizeStore = ac.storage({ materialEditorW = 620, materialEditorH = 560 }, 'popup_')
rainDynamicSceneCopyState.sizedPopupBody = function(key, content)
    local display = ac.getUI().windowSize
    local w = math.min(math.max(rainDynamicSceneCopyState.popupSizeStore[key .. 'W'] or 620, 320), math.max(320, display.x - 60))
    local h = math.min(math.max(rainDynamicSceneCopyState.popupSizeStore[key .. 'H'] or 560, 200), math.max(200, display.y - 120))
    local ok, err = pcall(ui.childWindow, '##sizedPopup_' .. key, vec2(w, h), false, function()
        -- section 254: fixed slider width (the label gets the rest, so widening the window shows more text) and the
        -- full label as a tooltip on every slider / checkbox while this body draws.
        ui.pushTextWrapPosition(0)
        ui.pushItemWidth(rainDynamicSceneCopyState.popupSliderWidth or 200)
        local slider0, checkbox0 = ui.slider, ui.checkbox
        local function tip(label)
            if type(label) == 'string' and ui.itemHovered() then
                local text = label:gsub('##.*$', '')
                if #text > 0 then ui.setTooltip(text) end
            end
        end
        ui.slider = function(label, ...) local a, b2 = slider0(label, ...); tip(label); return a, b2 end
        ui.checkbox = function(label, ...) local a, b2 = checkbox0(label, ...); tip(label); return a, b2 end
        local okC, errC = pcall(content)
        ui.slider, ui.checkbox = slider0, checkbox0
        ui.popItemWidth()
        ui.popTextWrapPosition()
        if not okC then ui.text('Panel error: ' .. tostring(errC)) end
    end)
    if not ok then ui.text('Panel error: ' .. tostring(err)) end
    ui.invisibleButton('##sizedPopupGrip_' .. key, vec2(w, 10))
    if ui.itemHovered() or ui.itemActive() then ui.setMouseCursor(ui.MouseCursor.ResizeNWSE) end
    if ui.itemActive() then
        local d = ui.mouseDelta()
        rainDynamicSceneCopyState.popupSizeStore[key .. 'W'] = math.min(math.max(w + d.x, 320), math.max(320, display.x - 60))
        rainDynamicSceneCopyState.popupSizeStore[key .. 'H'] = math.min(math.max(h + d.y, 200), math.max(200, display.y - 120))
    end
    ui.textDisabled(string.format('%.0f x %.0f  (drag the line above to resize)', w, h))
end

local function drawMaterialEditorWindow(editor)

    if not materialEditWindowOpen 
        or not editor then

        return
    end

    if ui.beginPopup(strMaterialEditorPopup) then
      -- section 253: fixed-size, scrolling body with wrapped text; the size is the user's (drag the corner grip)
      rainDynamicSceneCopyState.sizedPopupBody('materialEditor', function()

        ui.text(
            editor.materialName
            .. ' - Material'
        )

        ui.separator()


        local overlayItem = rainDynamicSceneCopyState.visorLayerItemFor
            and rainDynamicSceneCopyState.visorLayerItemFor(editor.meshName)
        if overlayItem then

            -- s56: custom-shader (*_OVERLAY) meshes: our shader parameters
            -- instead of the DUMMY KN5 material.
            rainDynamicSceneCopyState.visorLayerParamUI(editor, overlayItem)

        elseif not editor.materialQueryRef
            or #editor.materialQueryRef == 0 then

            ui.text(
                'Material not found: ' 
                .. editor.materialName
            )

        elseif not editor.loaded then

            ui.text(
                'Parameters not loaded yet.'
            )

        else
            -- section 176: a mesh whose material was replaced by our runtime shader (E-1 CSP cloth) no longer uses the
            -- legacy KN5 parameters: hide them and say so, instead of sliders that change nothing
            local co0 = rainDynamicSceneCopyState.cachedOptics
            local replaced = co0 and co0.legacyReplaced and co0:legacyReplaced(editor.meshName)
                or rainDynamicSceneCopyState.mrrLegacyReplaced(editor.meshName)   -- 266f: exterior *_MRR passes
            if replaced then
                ui.textWrapped('Legacy KN5 material parameters hidden: ' .. replaced
                    .. '. They have no effect while it is active; edit the material block below.')
            else
                drawMaterialParameters(
                    editor
                )
            end
        end

        -- section 175: housing meshes (band / fabric / balaclava) show the common housing lighting and their own
        -- material keys here instead of in the INT_FX glass editor
        local co = rainDynamicSceneCopyState.cachedOptics
        if not overlayItem and co and co.isHousingMesh and co:isHousingMesh(editor.meshName) then
            ui.separator()
            local okH, errH = pcall(co.housingUI, co, editor.meshName)
            if not okH then ui.textWrapped('Housing UI error: ' .. tostring(errH)) end
        end
        -- 266f: the exterior *_MRR meshes show their own pass settings here (section 175 rule, as band / fabric)
        if not overlayItem and rainDynamicSceneCopyState.mrrEditorUI[editor.meshName] then
            ui.separator()
            local okX, errX = pcall(rainDynamicSceneCopyState.mrrEditorUI[editor.meshName])
            if not okX then ui.textWrapped('Exterior UI error: ' .. tostring(errX)) end
        end


        ui.separator()


        -- section 176: with the legacy parameters replaced, Refresh only saves (pushing the legacy KN5 values would write
        -- e.g. ksDiffuse = the E-1 brightness) and "Reload from material" is not offered
        local coL = rainDynamicSceneCopyState.cachedOptics
        local legacyOff = not overlayItem and (coL and coL.legacyReplaced and coL:legacyReplaced(editor.meshName)
            or rainDynamicSceneCopyState.mrrLegacyReplaced(editor.meshName))
        if ui.button('Refresh') 
            or materialInputApplyRequested then

                materialInputApplyRequested = false
                if legacyOff then
                    rainDynamicSceneCopyState.materialSettings:save(false)
                elseif rainDynamicSceneCopyState.materialSettings:applyEditor(editor) then
                    rainDynamicSceneCopyState.materialSettings:save(false)
                end
        end


        if not legacyOff then
            ui.sameLine(0, 15)

            if ui.button('Reload from material') then

                loadMaterialParams(editor)
            end
        end


        ui.sameLine(0, 15)


        if ui.button('Close') then

            materialEditWindowOpen = false

            activeMaterialEditor = nil

            ui.closePopup()
        end


        if editor.lastError then
            ui.text('Last error: ' .. editor.lastError)
        end
        ui.separator()
        if ui.button('Apply & save all materials') then
            rainDynamicSceneCopyState.materialSettings:save(true)
            rainDynamicSceneCopyState.mrrClean.key = nil   -- 266f: re-apply the *_MRR swaps over the pushed legacy values
        end
        if rainDynamicSceneCopyState.materialSettings.status then
            ui.textWrapped(rainDynamicSceneCopyState.materialSettings.status)
        end
      end)

        -- s56 fix: every successful beginPopup needs endPopup (it was
        -- missing, which broke the popup and the window after it opened).
        ui.endPopup()
    end
end


------------------------------------------------------------
-- Main window
------------------------------------------------------------


-- RainFX UI: callbacks keep local variables isolated and only draw open panels.
rainDynamicSceneCopyState.rainUIPanels = {}
rainDynamicSceneCopyState.rainUISlider = function(label, key, lo, hi, fmt)
    local value, changed = ui.slider(label, cfg.RUNTIME[key], lo, hi, fmt)
    if changed then
        cfg.RUNTIME[key] = value
        local settings=rainDynamicSceneCopyState.materialSettings
        if settings and settings.isRuntimeKey(key) then settings:markDirty() end
    end
    local help = rainDynamicSceneCopyState.uiHelp
    if help[key] and ui.itemHovered() then ui.setTooltip(help[key]) end
end
rainDynamicSceneCopyState.rainUICheck = function(label, key)
    if ui.checkbox(label, cfg.RUNTIME[key]) then
        cfg.RUNTIME[key] = not cfg.RUNTIME[key]
        local settings=rainDynamicSceneCopyState.materialSettings
        if settings and settings.isRuntimeKey(key) then settings:markDirty() end
    end
    local help = rainDynamicSceneCopyState.uiHelp
    if help[key] and ui.itemHovered() then ui.setTooltip(help[key]) end
end
rainDynamicSceneCopyState.rainUIGroup = function(label, key)
    local id = '##RainFX_' .. key
    if ui.button(label .. id, vec2(math.max(160, ui.availableSpaceX()), 0)) then ui.openPopup(id) end
    if ui.beginPopup(id) then
        ui.text(label)
        ui.sameLine()
        if ui.button('Close##RainFXClose') then ui.closePopup() end
        ui.separator()
        -- Clamp popup height to the current display; long panels scroll.
        local display = ac.getUI().windowSize
        local ok, err = pcall(ui.childWindow, '##RainFXContent',
            vec2(math.min(780, math.max(330, display.x - 80)),
                math.min(600, math.max(180, display.y - 140))), false,
            rainDynamicSceneCopyState.rainUIPanels[key])
        if not ok then ui.text('Panel error: ' .. tostring(err)) end
        ui.endPopup()
    end
end

rainDynamicSceneCopyState.rainUIPanels['depth'] = function()
    local tfSlider = rainDynamicSceneCopyState.rainUISlider
    local tfCheck = rainDynamicSceneCopyState.rainUICheck
        ui.text('DLSS shimmer tests (RAINFX_VISOR_GLASS.md §6)')
        tfCheck('T1: clear visor motion every frame', 'RAIN_VISOR_MOTION_TEST_CLEAR')
        tfCheck('T2: re-apply visor transform at render', 'RAIN_VISOR_MOTION_TEST_LATE')
        do
            local v = cfg.RUNTIME.RAIN_VISOR_REDRAW_TEST_MESH or ''
            if ui.checkbox('T3: redraw GLASS_COAT_FX via render.mesh', v == 'GLASS_COAT_FX') then
                cfg.RUNTIME.RAIN_VISOR_REDRAW_TEST_MESH = v == 'GLASS_COAT_FX' and '' or 'GLASS_COAT_FX'
            end
            if ui.itemHovered() then
                ui.setTooltip('Hides GLASS_COAT_FX in the normal pass and draws it with a flat lit test shader in our pass. If it stops shimmering, the KN5 render path is the cause.')
            end
        end
end

rainDynamicSceneCopyState.rainUIPanels['visor_stack'] = function()
    local tfCheck = rainDynamicSceneCopyState.rainUICheck
        ui.text('Visor scene stack (RAINFX_VISOR_LAYER.md §17)')
        tfCheck('Visor stack drawn in the scene (custom shaders)', 'RAIN_VISOR_SCENE_STACK')
        tfCheck('Frame depth reversed (V-D)', 'RAIN_GLASS_DEPTH_REVERSED')   -- LEGACY-3: was the tone panel's
        if cfg.RUNTIME.RAIN_VISOR_SCENE_STACK then
            local vl = rainDynamicSceneCopyState.visorLayer
            ui.text('stack: ' .. tostring(vl.status) .. (vl.err and ('  err ' .. vl.err) or ''))
            ui.text('Per-mesh parameters: KN5 tab -> "Click to Edit" on a *_OVERLAY mesh.')
        end
        ui.separator()
end

function windowMain(dt)

    local p = getActiveProfile()

    local changed = nil     -- state boolean


    ui.text(
        strDisplayName .. ' v' .. strVersion
    )

    if not initialized then
        ui.textWrapped(rainDynamicSceneCopyState.sceneLoadStatus or 'Preparing visor scene')
    end
    if rainDynamicSceneCopyState.gpuHeadsPending then
        ui.textWrapped('Rain shaders preparing: '..tostring(rainDynamicSceneCopyState.gpuHeadsErr or 'pending'))
    end

    ui.separator()

    --------------------------------------------------------
    -- Main UI Tabs
    --------------------------------------------------------
    ui.tabBar('RealVisorMainTabs', function()

        ui.tabItem('Config', 0, rainDynamicSceneCopyState.configTabUI)   -- section 255

        ui.tabItem('Transform', 0, function()

    --------------------------------------------------------
    -- Profile Selector
    --------------------------------------------------------

    local profileChanged

    local selectedProfile = activeProfile

    selectedProfile, profileChanged =
        ui.combo(
            'Profile',
            selectedProfile,
            {
                'Profile 1',
                'Profile 2',
                'Profile 3'
            }
        )

    if profileChanged then
        setActiveProfile(selectedProfile)
    end


    --------------------------------------------------------
    -- Enable
    --------------------------------------------------------

    local changedEnableMode, _ =
    ui.checkbox(

        'Enable Real Visor',

        cfg.GENERAL.ENABLE == 1
    )

    if changedEnableMode then

        setProfileValue(
            'ENABLE_MODE',
            1 - cfg.GENERAL.ENABLE
        )

        ac.log(
            appNameDebug
            .. ' Visor '
            .. (cfg.GENERAL.ENABLE == 1 and 'Enabled' or 'Disabled')
        )

    end


    ui.sameLine(0, 20)

    local changedHideHelmet, _= ui.checkbox(

            'Hide driver head&helmet (to avoid light render conflicts)',

            p.HIDE_DRIVER_HELMET == 1
        )


    if changedHideHelmet then

        setProfileValue(
            'HIDE_DRIVER_HELMET',
            1- p.HIDE_DRIVER_HELMET
        )


    end
    if rainDynamicSceneCopyState.helmetHide and rainDynamicSceneCopyState.helmetHide.status then
        ui.textWrapped('  ' .. rainDynamicSceneCopyState.helmetHide.status)   -- section 260
    end


    --------------------------------------------------------
    -- Scale
    --------------------------------------------------------

    ui.separator()

    ui.text('Model Scale')


    local newScale, changedScale =
    ui.slider(
        'Scale',
        p.SCALE,
        0.10,
        3.00,
        '%.4f'
    )


    if changedScale then
        -- p.SCALE = newScale
        setProfileValue('SCALE', newScale)
    end

    profileContextMenu('Scale', 'SCALE')


    --------------------------------------------------------
    -- Axis
    --------------------------------------------------------

    ui.separator()

    ui.text('Axis Correction')


    local newPitch, changedPitch =
    ui.slider(
        'Pitch',
        p.PITCH,
        -90.0,
        90.0,
        '%.2f°'
    )

    if changedPitch then
        -- p.PITCH = newPitch
        setProfileValue('PITCH', newPitch)
    end

    profileContextMenu('Pitch', 'PITCH')


    local newYaw, changedYaw =
        ui.slider(
            'Yaw',
            p.YAW,
            -180.0,
            180.0,
            '%.2f°'
        )

    if changedYaw then
        -- p.YAW = newYaw
        setProfileValue('YAW', newYaw)
    end

    profileContextMenu('Yaw', 'YAW')


    local newRoll, changedRoll =
        ui.slider(
            'Roll',
            p.ROLL,
            -180.0,
            180.0,
            '%.2f°'
        )

    if changedRoll then
        -- p.ROLL = newRoll
        setProfileValue('ROLL', newRoll)
    end

    profileContextMenu('Roll', 'ROLL')


    --------------------------------------------------------
    -- Offset
    --------------------------------------------------------

    ui.separator()

    ui.text('Camera Local Offset')

    do   -- section 262a: neck-anchored transform -> camera anchor, as a runtime override (profile values untouched)
        local st = rainDynamicSceneCopyState
        local d, r, i = st.v2cStore, st.v2c, activeProfile
        local on = d['on_' .. i] == 1
        if ui.checkbox('Camera anchor from the neck transform##v2con', on) then
            d['on_' .. i] = on and 0 or 1
            applyActiveProfileToRuntime()
        end
        if ui.itemHovered() then
            ui.setTooltip('The values below stay the driver-neck transform. On the camera anchor they are converted with the '
                .. 'captured head-rig camera pose (cockpit, NeckFX HEADRIG on) and used instead, without being saved over.')
        end
        ui.sameLine()
        if ui.button(d['ok_' .. i] == 1 and 'Recapture camera##v2ccap' or 'Capture camera##v2ccap') then
            if st.v2cCapture() then applyActiveProfileToRuntime() end
        end
        if r.err then ui.textWrapped('  ' .. r.err) end
        if on then
            if d['ok_' .. i] ~= 1 then
                ui.textWrapped('  no camera pose captured for this profile yet')
            elseif r.out then
                local o = r.out
                ui.textWrapped(string.format('  %s | %s: offset (%.4f, %.4f, %.4f) pitch %.2f yaw %.2f roll %.2f',
                    r.active and 'in use (camera anchor)' or 'idle (neck anchor: original values)',
                    r.cam or '', o.OFFSET_X, o.OFFSET_Y, o.OFFSET_Z, o.PITCH, o.YAW, o.ROLL))
            end
        end
    end


    local newX, changedX =
        ui.slider(
            'Offset X',
            p.OFFSET_X,
            -1.20,
            1.20,
            '%.4f'
        )

    if changedX then
        -- p.OFFSET_X = newX
        setProfileValue('OFFSET_X', newX)
    end

    profileContextMenu('Offset_X', 'OFFSET_X')


    local newY, changedY =
    ui.slider(
        'Offset Y',
        p.OFFSET_Y,
            -1.20,
            1.20,
            '%.4f'
        )

        if changedY then
            -- p.OFFSET_Y = newY
            setProfileValue('OFFSET_Y', newY)
        end

        profileContextMenu('Offset Y', 'OFFSET_Y')


        local newZ, changedZ =
        ui.slider(
            'Offset Z',
            p.OFFSET_Z,
            -1.20,
            1.20,
            '%.4f'
        )

        if changedZ then
            -- p.OFFSET_Z = newZ
            setProfileValue('OFFSET_Z', newZ)
        end

        profileContextMenu('Offset Z', 'OFFSET_Z')


    --------------------------------------------------------
    -- Near Clip Distance
    --------------------------------------------------------
    ui.separator()

    ui.text(
        'Near Clip Distance'
    )

    local newNearclip, changedNearclip =

    ui.slider(
        'Near Clip',
        p.NEARCLIP,
        0.000,
        0.100,
        '%.4f'
    )

    if changedNearclip then

        -- p.NEARCLIP= newNearclip

        setProfileValue(
            'NEARCLIP',
            newNearclip
        )

    end

    profileContextMenu('Near Clip', 'NEARCLIP')


    --------------------------------------------------------
    -- G-Force Motion
    --------------------------------------------------------

    ui.separator()

    ui.text(
        'G-Force Motion'
    )


        --------------------------------------------------------
        -- G-Force Motion: Enable / Disable
        --------------------------------------------------------
        local changedEnableMotion, newEnableMotion =
            ui.checkbox(

                'Enable Motion',

                p.ENABLE_MOTION == 1
            )

        if changedEnableMotion then

            setProfileValue(
                'ENABLE_MOTION',
                1 - p.ENABLE_MOTION
            )

        end

        profileContextMenu('Enable Motion', 'ENABLE_MOTION')


        --------------------------------------------------------
        -- G-Force Motion: X
        --------------------------------------------------------

        local newMotionGainX, changed =
            ui.slider(

                'Motion X',

                p.MOTION_GAIN_X,

                0.0,

                0.01,

                '%.5f'
            )


        if changed then

            -- p.MOTION_GAIN_X = newMotionGainX


            setProfileValue(
                'MOTION_GAIN_X',
                newMotionGainX
            )

        end

        profileContextMenu('Motion X', 'MOTION_GAIN_X')


        --------------------------------------------------------
        -- G-Force Motion: Y
        --------------------------------------------------------

        local newMotionGainY, changed =
        ui.slider(

            'Motion Y',

            p.MOTION_GAIN_Y,

            0.0,

            0.01,

            '%.5f'
        )


        if changed then

            -- p.MOTION_GAIN_Y = newMotionGainY


            setProfileValue(
                'MOTION_GAIN_Y',
                newMotionGainY
            )

        end

        profileContextMenu('Motion Y', 'MOTION_GAIN_Y')


        --------------------------------------------------------
        -- G-Force Motion: Z
        --------------------------------------------------------

        local newMotionGainZ, changed =
        ui.slider(

            'Motion Z',

            p.MOTION_GAIN_Z,

            0.0,

            0.01,

            '%.5f'
        )


        if changed then

            -- p.MOTION_GAIN_Z = newMotionGainZ

            setProfileValue(
                'MOTION_GAIN_Z',
                newMotionGainZ
            )

        end

        profileContextMenu('Motion Z', 'MOTION_GAIN_Z')


        --------------------------------------------------------
        -- G-Force Motion: Sharpness
        --------------------------------------------------------

        local newMotionSharpness, changed =
            ui.slider(

                'Motion Strength',

                p.MOTION_SHARPNESS,

                0.0,

                5.0,

                '%.2f'
            )


        if changed then

            -- p.MOTION_SHARPNESS = newMotionSharpness


            setProfileValue(
                'MOTION_SHARPNESS',
                newMotionSharpness
            )

        end

        profileContextMenu('Motion Strength', 'MOTION_SHARPNESS')


        --------------------------------------------------------
        -- G-Force Motion: Smoothing
        --------------------------------------------------------

        local newMotionSmoothing, changed =
        ui.slider(

            'Motion Response',

            p.MOTION_SMOOTHING,

            0.1,

            50.0,

            '%.2f'
        )


        if changed then

            -- p.MOTION_SMOOTHING = newMotionSmoothing


            setProfileValue(
                'MOTION_SMOOTHING',
                newMotionSmoothing
            )


        end

    profileContextMenu('Motion Response', 'MOTION_SMOOTHING')


        end)

        ui.tabItem('Camera', 0, rainDynamicSceneCopyState.f6CameraTabUI)   -- section 267

        ui.tabItem('KN5', 0, function()

    --------------------------------------------------------
    -- Glass debug: MESH & Material Configuration
    --------------------------------------------------------

    ui.separator()

    ui.text('Model Config & Debug')
    if rainDynamicSceneCopyState.nativeGlassState then rainDynamicSceneCopyState.nativeGlassState:ui() end
    do
        local st=rainDynamicSceneCopyState;local vl=st.visorLayer;local n=st.nativeGlass
        ui.textWrapped('FX view '..tostring(st.mainViewKey)..' | pre '..tostring(vl.preViewKey)..' | post '..tostring(vl.postViewKey))
        if st.viewSkipReason then ui.textWrapped(st.viewSkipReason) end
        if n then ui.textWrapped('Native mask: '..(n.ready and 'ready' or 'pending')..' / updates '..n.updates..' / prepared frame '..tostring(st.nativeGlassPreparedFrame)..' / '..tostring(n.error or vl.status)) end
        if vl.err then ui.textWrapped('Glass: '..tostring(vl.err)) end
    end
    if ui.button('Apply & save all materials##KN5') then
        rainDynamicSceneCopyState.materialSettings:save(true)
    end
    if rainDynamicSceneCopyState.materialSettings.status then
        ui.textWrapped(rainDynamicSceneCopyState.materialSettings.status)
    end

    ui.text('\tVisible')
    ui.text('\t')


    for i, foundEditor in ipairs(MATERIAL_EDITORS) do


        --------------------------------------------------------
        -- Util: Show / Hide Meshes
        --------------------------------------------------------
        ui.sameLine(0, 5)

        changed, _ = ui.checkbox(
                string.format(i, '[%d]'),
                foundEditor.visible
            )


        if changed then

            foundEditor.visible =
                not foundEditor.visible

            if foundEditor.targetMesh
                and #foundEditor.targetMesh > 0 then

                foundEditor.targetMesh:setVisible(foundEditor.visible, false)
            end

            saveProfiles()

            ac.log(
                appNameDebug .. ' ' .. foundEditor.meshName .. (foundEditor.visible and ': Show' or ': Hide')
            )
        end


        --------------------------------------------------------
        -- Debug: Found Meshes
        --------------------------------------------------------
        ui.sameLine(0, 5)

        ui.text(
            '\t' .. foundEditor.meshName .. ': '
            .. ((foundEditor.targetMesh and #foundEditor.targetMesh > 0 )
            and 'FOUND' or 'NOTFOUND' )
        )


        --------------------------------------------------------
        -- Debug: Found Material
        --------------------------------------------------------
        ui.sameLine(320, 0)

        ui.text(
            foundEditor.materialName .. ': '
            .. ((foundEditor.materialQueryRef and #foundEditor.materialQueryRef > 0)
            and 'FOUND' or 'NOTFOUND')
        )


        --------------------------------------------------------
        -- Button: Open Material Parameter editor
        --------------------------------------------------------

        local isOverlayMesh = rainDynamicSceneCopyState.visorLayerItemFor
            and rainDynamicSceneCopyState.visorLayerItemFor(foundEditor.meshName)
        if foundEditor.materialQueryRef or isOverlayMesh then
            ui.text('')
            ui.sameLine(320, 15)

            if ui.button(
                '>> Click to Edit [' .. foundEditor.id .. '] <<'
                ) then

                activeMaterialEditor =
                    foundEditor

                materialEditWindowOpen =
                    true

                if not activeMaterialEditor.loaded
                    and not isOverlayMesh then

                    loadMaterialParams(
                        activeMaterialEditor
                    )
                end

                ui.openPopup(
                    strMaterialEditorPopup
                )
            end
        end
        ui.text('\t')
    end

    -- s56: the popup must be drawn in the same ID scope as ui.openPopup()
    -- (inside this tab), not at window level.
    drawMaterialEditorWindow(activeMaterialEditor)


    --------------------------------------------------------
    -- Runtime info
    --------------------------------------------------------

    ui.text(

        string.format(

            '\tScale: %.4f',

            activeScale
        )
    )


    --------------------------------------------------------
    -- Debug Log
    --------------------------------------------------------

    ui.text('')
    ui.sameLine(0, 15)

    changed, _ = ui.checkbox(

        '[Log] Show position delta',

        cfg.RUNTIME.DEBUG_DELTAPOS
    )

    if changed then
        cfg.RUNTIME.DEBUG_DELTAPOS = not cfg.RUNTIME.DEBUG_DELTAPOS
    end
    if textDebugDeltaPos then
        ui.text(
            '\t\t*Delta: ' .. textDebugDeltaPos
            .. '\n\t\t*World: ' .. textDebugPos
        )
    end

    ui.text('')
    ui.sameLine(0, 15)

    changed, _ = ui.checkbox(

        '[Log] world rotation',

        cfg.RUNTIME.DEBUG_ROTATION
    )

    if changed then
        cfg.RUNTIME.DEBUG_ROTATION = not cfg.RUNTIME.DEBUG_ROTATION
    end

    if textDebugCamRotation then
        ui.text('\t\t*' .. textDebugCamRotation)
    end


        end)

        ui.tabItem('RainFX', 0, function()

    local rfx2=rainDynamicSceneCopyState.rainfx2Get()
    if rfx2 then rfx2:ui() else ui.text('RainFX v2 failed to load: '..tostring(rainDynamicSceneCopyState.rainfx2Error)) end
    rainDynamicSceneCopyState.rvProfileUI()
    ui.separator()
    -- LEGACY-2: the v1 tuning groups (simulation, water layers, large-drop / water tone, GPU performance, debug,
    -- overlay) went with the v1 code. What is left is shared with the glass stack / V-D (stage 3 decides the rest).
    ui.text('Legacy shared settings')
    ui.columns(2, false, '##RainFXMenu_Shared')
    rainDynamicSceneCopyState.rainUIGroup('DLSS shimmer tests', 'depth')
    ui.nextColumn()
    rainDynamicSceneCopyState.rainUIGroup('Visor scene stack', 'visor_stack')
    ui.nextColumn()
    ui.columns(1)

        end)

    end)

    -- (s56: the material editor popup is drawn inside the KN5 tab.)


end

------------------------------------------------------------
-- PERF-1: script.update / windowMain timing and the profile table (RainFX tab)
------------------------------------------------------------
-- (no new locals in the main chunk: it is at Lua's 200-local limit)
RV_PROF.upd = script.update
script.update = function(dt)
    RV_PROF.on = cfg.RUNTIME.RAIN_PERFORMANCE_PROFILING == true
    RV_PROF.frame()
    if not RV_PROF.on then return RV_PROF.upd(dt) end
    local t0 = os.preciseClock()
    RV_PROF.upd(dt)
    RV_PROF.add('RV script.update (CPU)', (os.preciseClock() - t0) * 1000)
end
RV_PROF.win = windowMain
windowMain = function(dt)
    if not RV_PROF.on then return RV_PROF.win(dt) end
    local t0 = os.preciseClock()
    RV_PROF.win(dt)
    RV_PROF.add('RV windowMain UI (CPU)', (os.preciseClock() - t0) * 1000)
end
rainDynamicSceneCopyState.rvProfileUI = function()
    -- LEGACY-0: execution trace controls (see RV_TRACE at the top of the file)
    ui.text('Legacy trace (removal plan stage 0; dev only, costs CPU while recording)')
    local armed = io.fileExists(RV_TRACE.flag)
    if ui.checkbox('  record from app load (flag file tmp/legacy_trace.on; reload the app after ticking)', armed) then
        if armed then os.remove(RV_TRACE.flag)
        else local f = io.open(RV_TRACE.flag, 'wb'); if f then f:write('1'); f:close() end end
    end
    if ui.button(RV_TRACE.on and '  stop##rvtrace' or '  start now##rvtrace') then
        if RV_TRACE.on then RV_TRACE.stop() else RV_TRACE.start() end
    end
    ui.sameLine()
    if ui.button('reset counts##rvtrace') then for k in pairs(RV_TRACE.counts) do RV_TRACE.counts[k] = nil end end
    RV_TRACE.labels = RV_TRACE.labels or { 'cockpit_dry', 'cockpit_light_rain', 'cockpit_heavy_rain', 'night_heavy_rain',
        'outside_cameras', 'mirrors', 'all_ui_tabs', 'replay', 'session' }
    RV_TRACE.label = RV_TRACE.label or 1
    ui.text('  scenario:'); ui.sameLine()
    for i, l in ipairs(RV_TRACE.labels) do
        if ui.radioButton(l .. '##rvtrace', RV_TRACE.label == i) then RV_TRACE.label = i end
        if i % 5 ~= 0 and i < #RV_TRACE.labels then ui.sameLine() end
    end
    if ui.button('  save trace file##rvtrace') then RV_TRACE.save(RV_TRACE.labels[RV_TRACE.label]) end
    local n = 0
    for _ in pairs(RV_TRACE.counts) do n = n + 1 end
    ui.text(string.format('  %s | %d functions entered so far', RV_TRACE.status or (RV_TRACE.on and 'recording' or 'off'), n))
    ui.separator()
    if ui.checkbox('Performance profile (every callback of the app: Render Stats "RV ..." CPU+GPU, CPU table below)',
        cfg.RUNTIME.RAIN_PERFORMANCE_PROFILING) then
        cfg.RUNTIME.RAIN_PERFORMANCE_PROFILING = not cfg.RUNTIME.RAIN_PERFORMANCE_PROFILING
    end
    if not cfg.RUNTIME.RAIN_PERFORMANCE_PROFILING then return end
    local list, total = {}, 0
    for _, tag in ipairs(RV_PROF.order) do
        local e = RV_PROF.cpu[tag]
        if e.ms > 0.001 then list[#list + 1] = tag; total = total + e.ms end
    end
    table.sort(list, function(a, b) return RV_PROF.cpu[a].ms > RV_PROF.cpu[b].ms end)
    ui.text(string.format('CPU per frame (EMA): total %.2f ms over %d callbacks (GPU: Render Stats)', total, #list))
    for i = 1, math.min(#list, 30) do
        local e = RV_PROF.cpu[list[i]]
        ui.text(string.format('  %6.3f ms  (peak %6.2f)  %s', e.ms, e.peak, list[i]))
    end
end
