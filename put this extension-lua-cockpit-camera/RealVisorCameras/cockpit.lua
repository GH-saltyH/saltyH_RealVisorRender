local scriptSettings = ac.INIConfig.scriptSettings()

local cfg = scriptSettings:mapConfig({
  SETTINGS = {
    VIEW_LOCK = 0,                 -- 0 = Car, 1 = Filter, 2 = Horizon
    HORIZON_LOCK_STRENGTH = 0.5,
    --VIEW_FILTER_TIME = 0.20,

    -- Master output multipliers
    POSITION_MULT = 1.0,
    ROTATION_MULT = 1.0,
  },

  PROFILE = {
    PRF_POSITION = 0,       -- 0 Basic  /  1 Alternatively (PROFILE2)  
  },

  POSITION = {
    PITCH_VIEW = 2.00,
    ROLL_VIEW  = 0.00,
    YAW_VIEW   = 0.00,

    X_OFFSET = 0.000,
    Y_OFFSET = 0.0951,
    Z_OFFSET = 0.02100,
    FOV = 46,                -- 261: vertical FOV for this profile, deg; 0 = keep the engine's value
  },

  POSITION_PROFILE2 = {
    PITCH_VIEW = 5,         -- legacy -6.00,
    ROLL_VIEW  = -7,        -- legacy -2.10,
    YAW_VIEW   = -3.2,      -- legacy -11.50,

    X_OFFSET = 0.084090,      -- legacy 0.121,
    Y_OFFSET = 0.1158,        -- legacy 0.00,
    Z_OFFSET = 0.0150,        -- legacy -0.005,
    FOV = 45.6,               -- 261: vertical FOV for this profile, deg; 0 = keep the engine's value
  },

  HIDE = {
    HIDDEN = 0,
  },

  -- Section 257 prototype: every camera change as a rotation about a neck pivot (what the driver-model sync can copy)
  PIVOT = {
    ENABLED = 1,
    DOWN = 0.113,           -- 257c: measured eye 0.113 m above RIG_Nek; pivot below the eye along the car's up axis, m
    BACK = 0.015,           -- 257c: measured eye 0.015 m in front of RIG_Nek; pivot behind the eye along the car's look axis, m
    LOOK_INPUT = 1,         -- 1: the whole view orientation (incl. look input) pivots; 0: only this script's rotations
    TRANSLATE_TO_ROTATE = 1,-- gain: bob / G shifts become pivot rotations (angle = gain x shift / DOWN); 0: kept as shifts
    HEAVE_NOD = 1.0,        -- vertical bob / G -> nod gain (sign flips the direction)
    DISABLE_SYNC = 1,       -- A/B for the diagnostics: 1 = CSP stops matching the driver model to the camera
    LOOK_AFTER = 1,         -- 257b: CSP turns the view by the look input AFTER this script; 1 = put that turn on the pivot arc too
    LOOK_CANCEL = 1,        -- 257c: take CSP's post-script look SHIFT off the eye (measured last frame)
    DRIVE_HEAD = 0,         -- 257c: sync off, this script places DRIVER:RIG_Nek at the predicted final camera
    EYE_UP = 0.113,         -- 257c: eye in the neck bone frame (recordings: 0.113 up, 0.015 forward), m
    EYE_FWD = 0.015,
  },

  -- Section 259: head rig (cockpit camera only). The head is the master: this script builds the head pose on a
  -- pivot fixed to the body, writes it to DRIVER:RIG_Nek (CSP's driver-model sync off), and the camera is the head
  -- plus the profile offsets / rotations. Look around (joystick) therefore turns about the neck, and a camera
  -- offset (alternative profile, side view) no longer drags the model's neck sideways.
  HEADRIG = {
    ENABLED = 1,
    EYE_UP = 0.113,         -- eye above RIG_Nek, m (measured, section 257c)
    EYE_FWD = 0.015,        -- eye in front of RIG_Nek, m
    KEEP_SHAKE = 1,         -- this script's head shifts (bob / inertia) move the neck pivot too; 0 = pivot fixed
    FIX_DRIFT = 0,          -- 259a: shift the written joint against the measured rendered-vs-written error
  },

  LOCK = {
    LOCK_FUNCTION = 2,             -- 0 Joystick / 1 Axis / 2 Steer / 3 Mouse X / 4 Mouse XY
    LOOK_SENSITIVITY = 1.0,
    LOOK_CENTRE_REDUCTION = 0.0,
    BUTTON_LOOK = 0,
  },

  SHIFT = {

    -- ============================================================
    -- HEAD ROTATION
    -- ============================================================

    -- Steering → head yaw
    STEER_YAW = 0.50,

    -- Steering-rate compensation
    -- Unit: normalized steer / second
    STEER_RATE_START = 1.5,
    STEER_RATE_FULL  = 5.0,

    -- Equal or above this rate:
    -- treat steering change as a transient spike
    STEER_SPIKE_RATE = 6.0,

    -- Final steering head-yaw response
    STEER_YAW_HALFLIFE = 0.10,

    MAX_STEER_YAW = 12.0,          -- degrees

    -- Lateral G → head roll
    LATERAL_ROLL = 1.00,
    MAX_HEAD_ROLL = 3.0,            -- degrees
    HEAD_ROLL_HALFLIFE = 0.080,

    -- Longitudinal G → head pitch
    LONGITUDINAL_PITCH = 0.50,
    MAX_HEAD_PITCH = 2.0,           -- degrees
    HEAD_PITCH_HALFLIFE = 0.080,


    -- ============================================================
    -- HEAD POSITION
    -- ============================================================

    -- Suspension movement → vertical head bob
    SUSPENSION_BOB = 1.00,
    SUSPENSION_BOB_SCALE = 0.05,
    MAX_SUSPENSION_BOB = 0.015,     -- meters
    SUSPENSION_BOB_HALFLIFE = 0.020,

    -- Lateral G → side displacement
    LATERAL_SHIFT = 0.010,          -- meters / G
    MAX_LATERAL_SHIFT = 0.035,      -- meters
    LATERAL_SHIFT_BLEND = 0.120,

    -- Longitudinal G → forward/back displacement
    FORWARD_SHIFT = 0.015,          -- meters / G
    MAX_FORWARD_SHIFT = 0.040,      -- meters
    FORWARD_SHIFT_BLEND = 0.120,
    
    BRAKE_FORWARD_MULT = 0.35,
    BRAKE_FORWARD_MAX = 0.015,

    ACCEL_FORWARD_MULT = 1.00,
    ACCEL_FORWARD_MAX = 0.005,


    -- Vertical G → vertical displacement
    VERTICAL_SHIFT = 0.008,         -- meters / G
    MAX_VERTICAL_SHIFT = 0.025,     -- meters
    VERTICAL_SHIFT_BLEND = 0.120,




    -- ============================================================
    -- OPTIONAL PHYSICS RESPONSE
    -- ============================================================

    -- Small amount of lateral head movement caused by steering.
    -- This is separate from lateral G.
    STEER_SHIFT = 0.002,

    -- Additional head pitch generated by braking/acceleration.
    LONGITUDINAL_PITCH_MULT = 1.0,
  }
})


-- ========================================================================
-- Steer-Look adjustments
-- ========================================================================

local prevSteerNorm = 0.0


-- ========================================================================
-- Exact exponential damper
-- ========================================================================

local LN2 = 0.69314718056

local function damper_exact(x, goal, halflife, dt)
  halflife = math.max(halflife, 0.0001)

  return goal
    + (x - goal)
    * math.exp(-(LN2 * dt) / halflife)
end


-- ========================================================================
-- Inertial easing
-- ========================================================================

local function ie_new()
  return {
    et = 1.0,
    es = 0.0,
    eo = 0.0,
    prev = nil,
    vel = 0.0
  }
end


local function ie_eval(et, es)

  if et >= 1.0 then
    return es
  end

  return es * (3 * et * et - 2 * et * et * et)
end


local function ie_eval_vel(et, es, blendtime)

  if et >= 1.0 then
    return 0.0
  end

  return es * (6 * et - 6 * et * et) / blendtime
end


local function ie_solve(x, v, overshoot, eps)

  overshoot = overshoot or 0.05
  eps = eps or 1e-8

  if math.abs(v) < eps then
    return 0.0, x
  end

  if x < 0.0 then

    local t, s = ie_solve(
      -x,
      -v,
      overshoot,
      eps
    )

    return t, -s
  end

  local disc =
    math.max(
      (6 * x - v) * (6 * x - v)
      + 8 * v * v,
      eps
    )

  local sq = math.sqrt(disc)

  local t0 =
    (v - 6 * x + sq)
    / (4 * v)

  local t1 =
    (v - 6 * x - sq)
    / (4 * v)

  local t =
    (-0.5 > t1 and t1 > -(0.5 + overshoot))
    and t1
    or t0

  local vt =
    (t < 1.0)
    and (6 * t - 6 * t * t)
    or 0.0

  local s =
    math.abs(vt) < eps
    and 0.0
    or v / vt

  return t, s
end


local function ie_update(
  state,
  current,
  target,
  blendtime,
  dt
)

  blendtime = math.max(blendtime, 1e-4)

  if state.prev ~= target then

    local dist = target - current

    state.et, state.es =
      ie_solve(
        dist,
        state.vel * blendtime
      )

    state.eo =
      current - ie_eval(
        state.et,
        state.es
      )

    state.prev = target
  end

  state.et =
    state.et + dt / blendtime

  local value =
    state.eo
    + ie_eval(
      state.et,
      state.es
    )

  state.vel =
    ie_eval_vel(
      state.et,
      state.es,
      blendtime
    )

  return value
end


-- ========================================================================
-- Persistent state
-- ========================================================================

local dtAvg = 1 / 60

local filteredPitch = 0.0
local filteredRoll  = 0.0

local prevSusp = nil
local prevSuspSrc = nil   -- 273: bob source of prevSusp (physics travel / wheel-height proxy)
local suspHeldT = 0       -- 273: time since the bob source last changed
local lastHeaveVel = 0

-- Suspension bob
local suspensionBob = 0.0

-- Head rotation
local headYaw   = 0.0
local headRoll  = 0.0
local headPitch = 0.0

-- Position inertia
local ieLateral  = ie_new()
local ieForward  = ie_new()
local ieVertical = ie_new()

local curLateral  = 0.0
local curForward  = 0.0
local curVertical = 0.0


-- ========================================================================
-- Video configuration
-- ========================================================================

local vidCfg =
  ac.INIConfig.load(
    ac.getFolder(ac.FolderID.Cfg)
    .. "/video.ini"
  )

local lastHidden = -1


-- ========================================================================
-- Section 257 prototype helpers
-- ========================================================================

local pv = {}

-- Section 261: per-profile FOV. The cockpit-camera API has no FOV setter, so this script only publishes the active
-- profile and its FOV; the RealVisor app applies it with ac.setFirstPersonCameraFOV() while this camera runs and puts
-- the engine's value back afterwards. The beat counter tells the app this script is alive (cockpit camera active).
-- Section 262: the same link carries the camera pose in the neck-bone frame as the head rig builds it (eye position,
-- look, up; bone axes x side / y up / z look), so the app can convert a neck-anchored visor to a camera-anchored one.
local rvFovLink = ac.connect({
  ac.StructItem.key('RealVisorCockpitLink_v2'),
  rvFovProfile = ac.StructItem.int32(),
  rvFovDeg = ac.StructItem.float(),
  rvFovBeat = ac.StructItem.int32(),
  rvCamValid = ac.StructItem.int32(),
  rvCamPos = ac.StructItem.vec3(),
  rvCamLook = ac.StructItem.vec3(),
  rvCamUp = ac.StructItem.vec3(),
}, false, ac.SharedNamespace.Shared)
-- 273: NeckFX probe for neck_diag (replay vs live). Written neck joint and its readback in the car-root frame, plus
-- the two ways the bone can leave the written place: the bone's LOCAL matrix changed by someone after our write
-- (overwritten), or the parent chain rendered somewhere else than the parent pose the write was built on (parent lag).
-- Also both bob sources: physics suspension travel and the wheel-height proxy used in replays.
local rvNeckProbe = ac.connect({
  ac.StructItem.key('RealVisorNeckProbe_v2'),
  beat = ac.StructItem.int32(),
  valid = ac.StructItem.int32(),
  written = ac.StructItem.vec3(),
  rendered = ac.StructItem.vec3(),
  localOver = ac.StructItem.vec3(),
  localOverRot = ac.StructItem.float(),
  parentLag = ac.StructItem.vec3(),
  parentLagRot = ac.StructItem.float(),
  suspPhys = ac.StructItem.float(),
  suspWheel = ac.StructItem.float(),
  bobSrc = ac.StructItem.int32(),
  heaveVel = ac.StructItem.float(),
  -- 273b: the camera-phase readback above is a cache (it always equals the write); the app compares these with the
  -- pose it reads later in the frame: written look, written LOCAL matrix (pos / look), parent pose the write used
  writtenLook = ac.StructItem.vec3(),
  localPos = ac.StructItem.vec3(),
  localLook = ac.StructItem.vec3(),
  parentPos = ac.StructItem.vec3(),
  parentLook = ac.StructItem.vec3(),
}, false, ac.SharedNamespace.Shared)
-- 273b: A/B position correction measured by the app (neck_diag): the app reads the neck where it ends up later in the
-- frame, integrates (app - written) and sends it here; the joint is written that much the other way.
local rvNeckFix = ac.connect({
  ac.StructItem.key('RealVisorNeckFix_v1'),
  beat = ac.StructItem.int32(),
  enabled = ac.StructItem.int32(),
  corr = ac.StructItem.vec3(),
}, false, ac.SharedNamespace.Shared)
local rvNeckFixSeen = { beat = -1, t = -1 }
-- 258a: hand the driver model back to CSP's sync when this script unloads (camera script switched, AC closed)
if ac.onRelease and ac.disableDriverModelSync then
  ac.onRelease(function () ac.disableDriverModelSync(false) end)
end

-- rotate the view down by a (rad, + = down) about its side axis, and roll it toward +side by b
local function pvPitchDown(a)
  if a == 0 then return end
  local l = vec3Rotate(neck.look, neck.side, a)
  if l:dot(neck.up) > neck.look:dot(neck.up) then l = vec3Rotate(neck.look, neck.side, -a) end
  neck.look = l
end
local function pvRollSide(b)
  if b == 0 then return end
  local u = vec3Rotate(neck.up, neck.look, b)
  if (u:dot(neck.side) - neck.up:dot(neck.side)) * b < 0 then u = vec3Rotate(neck.up, neck.look, -b) end
  neck.up = u
end

-- 257c: put DRIVER:RIG_Nek (world) so the head carries the eye at `eyeC` with the final view basis (car frame).
-- In the recordings RIG_Head read back the same matrix as RIG_Nek at runtime: the neck carries the whole head.
local function hrWriteNek(nekC, lC, uC)
  local idx = car.index or 0
  if pv.nekCar ~= idx then
    pv.nekCar, pv.nek = idx, nil
    local ok, root, l = pcall(function ()
      local r = ac.findNodes('carRoot:' .. idx)
      return r, r:findNodes('DRIVER:RIG_Nek')
    end)
    if ok and l and #l > 0 then pv.nek, pv.nekRoot = l, root end
  end
  local nek = pv.nek
  if not nek then return end
  local parent = nek:getParent()
  local W0 = nek:getWorldTransformationRaw()
  local R0 = pv.nekRoot and pv.nekRoot:getWorldTransformationRaw()
  if not parent or not W0 or not R0 then return end
  -- 259a: readback. W0 / R0 here are the pose the engine ended up with last frame; compare with what was written then
  -- (car-root frame). The sweeps showed the bone 5-19 cm away from the written joint and slowly drifting.
  local got = W0:clone():mul(R0:clone():inverse()).position
  if pv.nekPos then pv.nekErr = got - pv.nekPos end
  -- 273: split the error. (a) our local matrix overwritten after the write; (b) parent rendered elsewhere than used.
  do
    local Lnow = nek:getTransformationRaw()
    if pv.nekLocal and Lnow then
      pv.localOver = Lnow.position - pv.nekLocal.position
      pv.localOverRot = math.max((Lnow.look - pv.nekLocal.look):length(), (Lnow.up - pv.nekLocal.up):length())
    end
    local Pnow = parent:getWorldTransformationRaw():clone():mul(R0:clone():inverse())
    if pv.parentUsed then
      pv.parentLag = Pnow.position - pv.parentUsed.position
      pv.parentLagRot = math.max((Pnow.look - pv.parentUsed.look):length(), (Pnow.up - pv.parentUsed.up):length())
    end
    rvNeckProbe.rendered = got
  end
  local pIn = parent:getWorldTransformationRaw():clone():mul(R0:clone():inverse()).position
  pv.parentMove = pv.parentPos and (pIn - pv.parentPos):length() or 0
  pv.parentPos = pv.parentPos or pIn
  -- optional closed loop: shift the written joint against the measured steady error
  if rvNeckFix.beat ~= rvNeckFixSeen.beat then rvNeckFixSeen.beat, rvNeckFixSeen.t = rvNeckFix.beat, os.preciseClock() end
  if rvNeckFix.enabled == 1 and os.preciseClock() - rvNeckFixSeen.t < 0.5 then
    pv.nekCorr = rvNeckFix.corr:clone()   -- 273b: app-measured (the camera-phase readback below can't see the error)
  elseif (cfg.HEADRIG.FIX_DRIFT or 0) >= 0.5 and pv.nekErr then
    pv.nekCorr = (pv.nekCorr or vec3()) + pv.nekErr * 0.3
    if pv.nekCorr:length() > 0.3 then pv.nekCorr = pv.nekCorr:normalize() * 0.3 end
  else
    pv.nekCorr = nil
  end
  local target = nekC
  if pv.nekCorr then nekC = nekC - pv.nekCorr end
  lC = lC:clone():normalize()
  uC = (uC - lC * uC:dot(lC)):normalize()
  local sC = uC:clone():cross(lC):normalize()
  -- keep the bone's own handedness and scale
  pv.nekMirror = W0.side:dot(W0.up:clone():cross(W0.look)) < 0
  if pv.nekMirror then sC = sC * -1 end
  local ks, ku, kl = W0.side:length(), W0.up:length(), W0.look:length()
  -- 257d: built in the car frame and made local through the parent's pose RELATIVE TO THE CAR ROOT NODE. Going
  -- through world space (car.bodyTransform vs the parent's world matrix, which is still last frame's here) put
  -- the bone one frame of travel ahead: at speed the neck skin stretched forward.
  local W = W0:clone()
  W.side:set(sC * ks)
  W.up:set(uC * ku)
  W.look:set(lC * kl)
  W.position:set(nekC)
  local parentInCar = parent:getWorldTransformationRaw():clone():mul(R0:clone():inverse())
  pv.parentUsed = parentInCar:clone()
  local Lw = W:mul(parentInCar:inverse())
  nek:getTransformationRaw():set(Lw)
  pv.nekLocal = Lw:clone()
  pv.nekPos = target
  rvNeckProbe.written = target
  rvNeckProbe.writtenLook = lC
  rvNeckProbe.localPos = Lw.position
  rvNeckProbe.localLook = Lw.look
  rvNeckProbe.parentPos = parentInCar.position
  rvNeckProbe.parentLook = parentInCar.look
  rvNeckProbe.localOver = pv.localOver or vec3()
  rvNeckProbe.localOverRot = pv.localOverRot or 0
  rvNeckProbe.parentLag = pv.parentLag or vec3()
  rvNeckProbe.parentLagRot = pv.parentLagRot or 0
  return true
end

local function pvDriveHead(eyeC, lC, uC, body)
  lC = lC:clone():normalize()
  uC = (uC - lC * uC:dot(lC)):normalize()
  hrWriteNek(eyeC - uC * (cfg.PIVOT.EYE_UP or 0.113) - lC * (cfg.PIVOT.EYE_FWD or 0.015), lC, uC)
end

-- 259: head rig. Runs at the end of the update, with `neck` = incoming CSP view (look around included) + this
-- script's head motions; the profile offsets / rotations were skipped and come in here, after the head.
local hr = {}
local function hrApply(pPitch, pRoll, pYaw)
  local w2l, body = car.worldToLocal, car.bodyTransform
  local lH = w2l:transformVector(neck.look):normalize()
  local uH = w2l:transformVector(neck.up)
  uH = (uH - lH * uH:dot(lH)):normalize()
  -- side axis with the same handedness as the car's own axes (car frame: x side, y up, z look)
  -- at rest look x up = (0,0,1) x (0,1,0); flip if the car's side axis points the other way
  -- 259a: CSP's own side axis (the profile offsets / rotations were written against it; a cross product came out
  -- mirrored: X offset and yaw / pitch / roll ran the other way)
  local sH = w2l:transformVector(neck.side)
  sH = (sH - lH * sH:dot(lH) - uH * sH:dot(uH)):normalize()
  local eyeUp, eyeFwd = cfg.HEADRIG.EYE_UP or 0.113, cfg.HEADRIG.EYE_FWD or 0.015
  -- pivot on the body: the driver's eyes (no look, no profile offset) minus the eye-in-neck offset, car axes
  local E0 = car.driverEyesPosition
  local N = vec3(E0.x, E0.y - eyeUp, E0.z - eyeFwd)
  local inC = w2l:transformPoint(hr.inPos or neck.position)
  local shake = w2l:transformPoint(neck.position) - inC   -- this script's head shifts (profile offsets skipped)
  if (cfg.HEADRIG.KEEP_SHAKE or 1) >= 0.5 then N = N + shake end
  hr.written = hrWriteNek(N, lH, uH)
  -- camera = head x (eye in the head + profile offset), then the profile rotations
  local ox, oy, oz = 0, 0, 0
  local P = cfg.PROFILE.PRF_POSITION == 1 and cfg.POSITION_PROFILE2 or (cfg.PROFILE.PRF_POSITION == 0 and cfg.POSITION or nil)
  if P then
    local m = cfg.SETTINGS.POSITION_MULT
    ox, oy, oz = (P.X_OFFSET or 0) * m, (P.Y_OFFSET or 0) * m, (P.Z_OFFSET or 0) * m
  end
  local eyeC = N + sH * ox + uH * (eyeUp + oz) + lH * (eyeFwd + oy)
  neck.position = body:transformPoint(eyeC)
  neck.look = body:transformVector(lH)
  neck.up = body:transformVector(uH)
  neck.side = body:transformVector(sH)
  neck.look = vec3Rotate(neck.look, neck.side, pPitch)
  neck.up:addScaled(neck.side, pRoll)
  neck.look:addScaled(neck.side, pYaw)
  -- 262: the final camera in the bone frame (the bone was written with look lH, up uH, side uH x lH). It depends only
  -- on the profile offsets / rotations, the eye-in-neck values and the bone handedness (look-around and shake move
  -- camera and bone together), so it is rebuilt only when one of those changes (262a).
  local ck = hr.camKey   -- no per-frame table: compare against the stored inputs field by field
  local mir = pv.nekMirror and 1 or 0
  if not ck or ck[1] ~= ox or ck[2] ~= oy or ck[3] ~= oz or ck[4] ~= pPitch or ck[5] ~= pRoll or ck[6] ~= pYaw
      or ck[7] ~= eyeUp or ck[8] ~= eyeFwd or ck[9] ~= mir then
    hr.camKey = { ox, oy, oz, pPitch, pRoll, pYaw, eyeUp, eyeFwd, mir }
    local sB = uH:clone():cross(lH):normalize()
    if pv.nekMirror then sB = sB * -1 end
    local lF = vec3Rotate(lH, sH, pPitch)
    local uF = uH + sH * pRoll
    lF = (lF + sH * pYaw):normalize()
    uF = (uF - lF * uF:dot(lF)):normalize()
    local d = eyeC - N
    rvFovLink.rvCamPos = vec3(d:dot(sB), d:dot(uH), d:dot(lH))
    rvFovLink.rvCamLook = vec3(lF:dot(sB), lF:dot(uH), lF:dot(lH))
    rvFovLink.rvCamUp = vec3(uF:dot(sB), uF:dot(uH), uF:dot(lH))
  end
  rvFovLink.rvCamValid = hr.written and 1 or 0
  if sim.frame % 30 == 0 then
    ac.debug('HEADRIG', string.format('driverEyes (%.3f %.3f %.3f) | incoming eye (%.3f %.3f %.3f) | look turned %.1f deg | neck %s | shake %.1f mm',
      E0.x, E0.y, E0.z, inC.x, inC.y, inC.z, math.deg(math.acos(math.clamp(lH.z, -1, 1))),
      hr.written and 'written' or 'NOT FOUND', shake:length() * 1000))
    local e, c = pv.nekErr or vec3(), pv.nekCorr or vec3()
    ac.debug('HEADRIG neck', string.format('%d node(s) | rendered - written (%.1f %.1f %.1f) mm | parent moved %.1f mm since enable | correction (%.1f %.1f %.1f) mm',
      pv.nek and #pv.nek or 0, e.x * 1000, e.y * 1000, e.z * 1000, (pv.parentMove or 0) * 1000, c.x * 1000, c.y * 1000, c.z * 1000))
  end
end


-- ========================================================================
-- Main update
-- ========================================================================

function script.update(dt, mode, turnMix)

  do   -- 261
    local P = cfg.PROFILE.PRF_POSITION == 1 and cfg.POSITION_PROFILE2 or cfg.POSITION
    rvFovLink.rvFovProfile = cfg.PROFILE.PRF_POSITION or 0
    rvFovLink.rvFovDeg = tonumber(P.FOV) or 0
    rvFovLink.rvFovBeat = (rvFovLink.rvFovBeat + 1) % 1000000
    rvFovLink.rvCamValid = 0   -- 262: set again by hrApply this frame when the head rig runs
  end


  -- ------------------------------------------------------------
  -- Delta time stabilization
  -- ------------------------------------------------------------

  if dt > 0.25 then
    dt = 0.25
  end

  dtAvg =
    dtAvg
    + (dt - dtAvg) * 0.1

  local rdt = dtAvg

  local pvOn = (cfg.PIVOT.ENABLED or 0) >= 0.5
  -- 259: head rig, first-person cockpit camera only (not VR / TrackIR, not other camera modes)
  local hrOn = (cfg.HEADRIG.ENABLED or 0) >= 0.5 and sim.cameraMode == ac.CameraMode.Cockpit
    and (mode == nil or mode == ac.CockpitCameraMode.Base)
  if hrOn then pvOn = false else
    pv.nekPos, pv.nekErr, pv.nekCorr, pv.parentPos = nil, nil, nil, nil
    pv.nekLocal, pv.parentUsed, pv.localOver, pv.parentLag = nil, nil, nil, nil
  end
  rvNeckProbe.beat = (rvNeckProbe.beat + 1) % 1000000
  rvNeckProbe.valid = hrOn and 1 or 0
  hr.inPos = neck.position:clone()
  pv.inLook, pv.inUp = neck.look:clone(), neck.up:clone()
  if ac.disableDriverModelSync then
    -- 258a: the PIVOT prototype is hidden. Its DISABLE_SYNC / DRIVE_HEAD keys stayed in the per-user state file
    -- (cfg/extension/state/lua/cockpit_camera/RealVisorCameras__settings.ini) and kept the sync off after restarts.
    -- The sync is now turned off only while the prototype itself is enabled; otherwise it is forced back on.
    -- 259: the head rig owns the neck bone while it runs; anything else gives the model back to the sync
    ac.disableDriverModelSync(hrOn or (pvOn and ((cfg.PIVOT.DISABLE_SYNC or 0) >= 0.5 or (cfg.PIVOT.DRIVE_HEAD or 0) >= 0.5)))
  end


  -- ============================================================
  -- BASIC CAR BASIS
  -- ============================================================

  local flatForward =
    vec3(
      car.look.x,
      0,
      car.look.z
    ):normalize()


  local carPitch =
    math.asin(
      math.clamp(
        car.look.y,
        -1.0,
        1.0
      )
    )

  local carRoll =
    math.atan2(
      car.side.y,
      car.up.y
    )


  -- ============================================================
  -- SUSPENSION → HEAD BOB
  -- ============================================================

  local suspPhys =
    (
      car.wheels[0].suspensionTravel
      + car.wheels[1].suspensionTravel
      + car.wheels[2].suspensionTravel
      + car.wheels[3].suspensionTravel
    ) * 0.25

  -- 273: replays do not record suspensionTravel (constant for the whole replay: no bob). The wheels' world positions
  -- are recorded; their mean height in the car frame moves with the suspension (wheel up = compressed). Replays also
  -- repeat a sample on ~1/3 of the frames, so the rate is taken between CHANGED samples over the time in between.
  local w2l = car.worldToLocal
  local suspWheel = (w2l:transformPoint(car.wheels[0].position).y + w2l:transformPoint(car.wheels[1].position).y
    + w2l:transformPoint(car.wheels[2].position).y + w2l:transformPoint(car.wheels[3].position).y) * 0.25
  local useWheel = sim.isReplayActive
  local suspNow = useWheel and suspWheel or suspPhys
  rvNeckProbe.suspPhys, rvNeckProbe.suspWheel, rvNeckProbe.bobSrc = suspPhys, suspWheel, useWheel and 1 or 0

  local heaveVel = 0.0

  if prevSusp ~= nil and prevSuspSrc == useWheel then
    suspHeldT = suspHeldT + rdt
    if suspNow ~= prevSusp then
      heaveVel = (suspNow - prevSusp) / (suspHeldT + 1e-8)
      suspHeldT = 0
      prevSusp = suspNow
      lastHeaveVel = heaveVel
    elseif suspHeldT < 0.1 then
      heaveVel = lastHeaveVel   -- repeated sample: keep the last rate (no 0 / 2x alternation)
    end
  else
    prevSusp, suspHeldT, lastHeaveVel = suspNow, 0, 0
  end
  prevSuspSrc = useWheel
  rvNeckProbe.heaveVel = heaveVel


  local rawBob =
    heaveVel
    * cfg.SHIFT.SUSPENSION_BOB
    * cfg.SHIFT.SUSPENSION_BOB_SCALE


  rawBob =
    math.clamp(
      rawBob,
      -cfg.SHIFT.MAX_SUSPENSION_BOB,
       cfg.SHIFT.MAX_SUSPENSION_BOB
    )


  suspensionBob =
    damper_exact(
      suspensionBob,
      rawBob,
      cfg.SHIFT.SUSPENSION_BOB_HALFLIFE,
      rdt
    )


    -- ============================================================
  -- STEERING → HEAD YAW
  -- ============================================================

  local steerNorm =
    math.clamp(
      -car.steer
      / math.max(car.steerLock, 1.0),
      -1.0,
      1.0
    )


  local dz =
    math.clamp(
      cfg.LOCK.LOOK_CENTRE_REDUCTION,
      0.0,
      0.99
    )


  local absSteer =
    math.abs(steerNorm)


  local finalSteer = 0.0

  if absSteer >= dz then

    finalSteer =
      (
        (absSteer - dz)
        / (1.0 - dz)
      )
      * math.sign(steerNorm)

  end


  -- ------------------------------------------------------------
  -- Steering-rate detection
  -- ------------------------------------------------------------

  local steerRate = 0.0

  if rdt > 0.0001 then
    steerRate =
      (steerNorm - prevSteerNorm)
      / rdt
  end

  local steerRateAbs =
    math.abs(steerRate)


  -- ------------------------------------------------------------
  -- Steering response compensation
  --
  -- Slow steering:
  --     full head-follow response
  --
  -- Fast steering:
  --     progressively reduce head-follow response
  --
  -- Very fast steering:
  --     keep previous target and ignore the spike
  -- ------------------------------------------------------------

  local steerResponse =
    1.0 - math.saturate(
      (
        steerRateAbs
        - cfg.SHIFT.STEER_RATE_START
      )
      / math.max(
        cfg.SHIFT.STEER_RATE_FULL
        - cfg.SHIFT.STEER_RATE_START,
        0.001
      )
    )


  local filteredSteer =
    steerNorm * steerResponse
    + prevSteerNorm * (1.0 - steerResponse)


  local targetYaw =
    filteredSteer
    * cfg.SHIFT.STEER_YAW
    * math.rad(
      cfg.SHIFT.MAX_STEER_YAW
    )


  -- ------------------------------------------------------------
  -- Spike rejection
  --
  -- Do not create a new yaw target from an abrupt steering event.
  -- The existing headYaw continues naturally toward its previous
  -- target instead.
  -- ------------------------------------------------------------

  if steerRateAbs >= cfg.SHIFT.STEER_SPIKE_RATE then

    targetYaw =
      headYaw

  end


  prevSteerNorm =
    steerNorm


  -- ------------------------------------------------------------
  -- Smooth final head yaw
  -- ------------------------------------------------------------

  headYaw =
    damper_exact(
      headYaw,
      targetYaw,
      cfg.SHIFT.STEER_YAW_HALFLIFE,
      rdt
    )



  -- ============================================================
  -- LATERAL G → HEAD ROLL
  -- ============================================================

  local targetRoll =
    car.acceleration.y
    * cfg.SHIFT.LATERAL_ROLL
    * math.rad(
      cfg.SHIFT.MAX_HEAD_ROLL
    )


  targetRoll =
    math.clamp(
      targetRoll,
      -math.rad(cfg.SHIFT.MAX_HEAD_ROLL),
       math.rad(cfg.SHIFT.MAX_HEAD_ROLL)
    )


  headRoll =
    damper_exact(
      headRoll,
      targetRoll,
      cfg.SHIFT.HEAD_ROLL_HALFLIFE,
      rdt
    )


  -- ============================================================
  -- LONGITUDINAL G → HEAD PITCH
  -- ============================================================

  local targetPitch =
    -car.acceleration.x
    * cfg.SHIFT.LONGITUDINAL_PITCH
    * math.rad(
      cfg.SHIFT.MAX_HEAD_PITCH
    )
    * cfg.SHIFT.LONGITUDINAL_PITCH_MULT


  targetPitch =
    math.clamp(
      targetPitch,
      -math.rad(cfg.SHIFT.MAX_HEAD_PITCH),
       math.rad(cfg.SHIFT.MAX_HEAD_PITCH)
    )


  headPitch =
    damper_exact(
      headPitch,
      targetPitch,
      cfg.SHIFT.HEAD_PITCH_HALFLIFE,
      rdt
    )


  -- ============================================================
  -- G-FORCE → POSITION
  -- ============================================================

  local targetLateral =
    -car.acceleration.y
    * cfg.SHIFT.LATERAL_SHIFT


  local targetForward = 0.0
    -- -car.acceleration.x
    -- * cfg.SHIFT.FORWARD_SHIFT


  local targetVertical = 0.0
    -- car.acceleration.z
    -- * cfg.SHIFT.VERTICAL_SHIFT

  
  targetLateral =
  math.clamp(
    targetLateral,
    -cfg.SHIFT.MAX_LATERAL_SHIFT,
    cfg.SHIFT.MAX_LATERAL_SHIFT
  )
  
  
  -- targetForward =
  -- math.clamp(
  --   targetForward,
  --   -cfg.SHIFT.MAX_FORWARD_SHIFT,
  --   cfg.SHIFT.MAX_FORWARD_SHIFT
  -- )
  
  
  if car.acceleration.z > 0 then
    
    local accelG = math.max(car.acceleration.z, 0)

    targetForward =
    math.min(
      accelG
        * cfg.SHIFT.VERTICAL_SHIFT 
        * cfg.SHIFT.ACCEL_FORWARD_MULT,
        cfg.SHIFT.ACCEL_FORWARD_MAX
    )
    
  elseif car.acceleration.z < 0 then
    
    local brakeG = math.max(-car.acceleration.z, 0)

    targetForward =
      math.min(
        brakeG
        * cfg.SHIFT.VERTICAL_SHIFT 
        * cfg.SHIFT.BRAKE_FORWARD_MULT,
        cfg.SHIFT.BRAKE_FORWARD_MAX
    )
  end


  targetVertical =
    math.clamp(
      targetVertical,
      -cfg.SHIFT.MAX_VERTICAL_SHIFT,
       cfg.SHIFT.MAX_VERTICAL_SHIFT
    )


  curLateral =
    ie_update(
      ieLateral,
      curLateral,
      targetLateral,
      cfg.SHIFT.LATERAL_SHIFT_BLEND,
      rdt
    )


  curForward =
    ie_update(
      ieForward,
      curForward,
      targetForward,
      cfg.SHIFT.FORWARD_SHIFT_BLEND,
      rdt
    )


  curVertical =
    ie_update(
      ieVertical,
      curVertical,
      targetVertical,
      cfg.SHIFT.VERTICAL_SHIFT_BLEND,
      rdt
    )


  -- ============================================================
  -- RESET WHEN SLOW / AIRBORNE
  -- ============================================================

  if car.justJumped or car.speedMs < 1.0 then

    suspensionBob = 0.0

    curLateral  = 0.0
    curForward  = 0.0
    curVertical = 0.0

    headRoll  = 0.0
    headPitch = 0.0
    headYaw   = 0.0

  end


  -- ============================================================
  -- VIEW LOCK
  -- ============================================================

  if cfg.SETTINGS.VIEW_LOCK == 0 then

    -- Car locked.
    -- Do not interfere with NeckFX base orientation.

  elseif cfg.SETTINGS.VIEW_LOCK == 1 then

    neck.look:setLerp(
      neck.look,
      flatForward,
      turnMix
    )

    local pitchAxis =
      vec3Normalize(
        vec3Cross(
          flatForward,
          vec3(0, 1, 0)
        )
      )

    neck.look =
      vec3Rotate(
        neck.look,
        pitchAxis,
        filteredPitch
      )

    neck.up =
      vec3Rotate(
        vec3(0, 1, 0),
        flatForward,
        filteredRoll
      )

  elseif cfg.SETTINGS.VIEW_LOCK == 2 then

    local horizonPitch =
      carPitch
      * (
        1.0
        - cfg.SETTINGS.HORIZON_LOCK_STRENGTH
      )

    local horizonRoll =
      carRoll
      * (
        1.0
        - cfg.SETTINGS.HORIZON_LOCK_STRENGTH
      )

    neck.look:setLerp(
      neck.look,
      flatForward,
      turnMix
    )

    local pitchAxis =
      vec3Normalize(
        vec3Cross(
          flatForward,
          vec3(0, 1, 0)
        )
      )

    neck.look =
      vec3Rotate(
        neck.look,
        pitchAxis,
        horizonPitch
      )

    neck.up =
      vec3Rotate(
        vec3(0, 1, 0),
        flatForward,
        horizonRoll
      )

  end


  -- ============================================================
  -- DRIVER / WHEEL VISIBILITY
  -- ============================================================

  if vidCfg.sections.ASSETTOCORSA
      and cfg.HIDE.HIDDEN ~= lastHidden then

    lastHidden =
      cfg.HIDE.HIDDEN

    if cfg.HIDE.HIDDEN == 0 then

      vidCfg:setAndSave(
        "ASSETTOCORSA",
        "HIDE_STEER",
        "0"
      )

      vidCfg:setAndSave(
        "ASSETTOCORSA",
        "HIDE_ARMS",
        "0"
      )

    elseif cfg.HIDE.HIDDEN == 1 then

      vidCfg:setAndSave(
        "ASSETTOCORSA",
        "HIDE_STEER",
        "0"
      )

      vidCfg:setAndSave(
        "ASSETTOCORSA",
        "HIDE_ARMS",
        "1"
      )

    elseif cfg.HIDE.HIDDEN == 2 then

      vidCfg:setAndSave(
        "ASSETTOCORSA",
        "HIDE_STEER",
        "1"
      )

      vidCfg:setAndSave(
        "ASSETTOCORSA",
        "HIDE_ARMS",
        "0"
      )

    end
  end


  -- ============================================================
  -- MANUAL LOOK / STEERING
  -- ============================================================

  if cfg.LOCK.LOCK_FUNCTION == 2 then

    -- neck.look:addScaled(
    --   car.side,
    --   finalSteer
    --   * cfg.LOCK.LOOK_SENSITIVITY
    --   * 0.5
    -- )

  end


  -- ============================================================
  -- POSITION OFFSETS
  -- ============================================================

  if hrOn then
    -- 259: the head rig adds the profile offsets in the head frame, after the head pose
  elseif cfg.PROFILE.PRF_POSITION == 0 then

    neck.position:addScaled(
      neck.side,
      cfg.POSITION.X_OFFSET
      * cfg.SETTINGS.POSITION_MULT
    )

    neck.position:addScaled(
      neck.look,
      cfg.POSITION.Y_OFFSET
      * cfg.SETTINGS.POSITION_MULT
    )

    neck.position:addScaled(
      neck.up,
      cfg.POSITION.Z_OFFSET
      * cfg.SETTINGS.POSITION_MULT
    )
    
  elseif cfg.PROFILE.PRF_POSITION == 1 then

    neck.position:addScaled(
      neck.side,
      cfg.POSITION_PROFILE2.X_OFFSET
      * cfg.SETTINGS.POSITION_MULT
    )

    neck.position:addScaled(
      neck.look,
      cfg.POSITION_PROFILE2.Y_OFFSET
      * cfg.SETTINGS.POSITION_MULT
    )

    neck.position:addScaled(
      neck.up,
      cfg.POSITION_PROFILE2.Z_OFFSET
      * cfg.SETTINGS.POSITION_MULT
    )
  end


  -- ============================================================
  -- PHYSICAL HEAD POSITION
  -- ============================================================

  local posMult =
    cfg.SETTINGS.POSITION_MULT


  local pvGain = cfg.PIVOT.TRANSLATE_TO_ROTATE or 1
  local pvShift = pvOn and pvGain > 0
  if pvShift then
    -- the same displacements as pivot rotations: forward -> nod, sideways -> roll, heave -> nod (HEAVE_NOD)
    local L = math.max(cfg.PIVOT.DOWN or 0.11, 0.03) / pvGain
    pv.nod = (curForward + (suspensionBob + curVertical) * (cfg.PIVOT.HEAVE_NOD or 1)) * posMult / L
    pv.roll = (curLateral + finalSteer * cfg.SHIFT.STEER_SHIFT) * posMult / L
  else
    pv.nod, pv.roll = 0, 0
    -- Suspension bob
    neck.position:addScaled(
      neck.up,
      suspensionBob * posMult
    )


    -- Lateral inertia
    neck.position:addScaled(
      neck.side,
      curLateral * posMult
    )


    -- Longitudinal inertia
    neck.position:addScaled(
      neck.look,
      curForward * posMult
    )


    -- Vertical inertia
    neck.position:addScaled(
      neck.up,
      curVertical * posMult
    )


    -- Small steering-related body shift
    neck.position:addScaled(
      neck.side,
      finalSteer
      * cfg.SHIFT.STEER_SHIFT
      * posMult
    )
  end

if ac.getSim().frame % 30 == 0 then
  ac.debug(
    'HEAD POS',
    string.format(
      'lat %.4f  fwd %.4f  vert %.4f  bob %.4f',
      curLateral * posMult,
      curForward * posMult,
      curVertical * posMult,
      suspensionBob * posMult
    )
  )
end
  -- ============================================================
  -- PHYSICAL HEAD ROTATION
  -- ============================================================

  local rotMult =
    cfg.SETTINGS.ROTATION_MULT


  -- ------------------------------------------------------------
  -- Head yaw
  -- ------------------------------------------------------------

  neck.look =
    vec3Rotate(
      neck.look,
      neck.up,
      headYaw * rotMult
    )


  -- ------------------------------------------------------------
  -- Head pitch
  -- ------------------------------------------------------------

  neck.look =
    vec3Rotate(
      neck.look,
      neck.side,
      headPitch * rotMult
    )


  -- ------------------------------------------------------------
  -- Head roll
  -- ------------------------------------------------------------

  neck.up =
    vec3Rotate(
      neck.up,
      neck.look,
      headRoll * rotMult
    )


  -- ============================================================
  -- USER CAMERA OFFSETS
  -- ============================================================

  local pitch = 0.0
  
  local roll = 0.0
  
  local yaw = 0.0
  
  
  if cfg.PROFILE.PRF_POSITION == 0 then

    pitch = 
      math.rad(
      cfg.POSITION.PITCH_VIEW
      )

    roll = 
      math.rad(
        cfg.POSITION.ROLL_VIEW
      )

    yaw = 
      math.rad(
        cfg.POSITION.YAW_VIEW
      )


  elseif cfg.PROFILE.PRF_POSITION == 1 then

    pitch = 
      math.rad(
      cfg.POSITION_PROFILE2.PITCH_VIEW
      )

    roll = 
      math.rad(
        cfg.POSITION_PROFILE2.ROLL_VIEW
      )

    yaw = 
      math.rad(
        cfg.POSITION_PROFILE2.YAW_VIEW
      )      

  end


  if not hrOn then
  neck.look =
    vec3Rotate(
      neck.look,
      neck.side,
      pitch
    )

  neck.up:addScaled(
    neck.side,
    roll
  )

  neck.look:addScaled(
    neck.side,
    yaw
  )
  end

  if pvOn then
    pvPitchDown(pv.nod or 0)
    pvRollSide(pv.roll or 0)
    -- Pivot: the eye moves on the arc of the joint below it. Neutral = car axes (LOOK_INPUT 1) or the incoming CSP view.
    local l0 = ((cfg.PIVOT.LOOK_INPUT or 1) >= 0.5 and car.look or pv.inLook):clone():normalize()
    local u0 = ((cfg.PIVOT.LOOK_INPUT or 1) >= 0.5 and car.up or pv.inUp):clone()
    u0 = (u0 - l0 * u0:dot(l0)):normalize()
    local s0 = l0:clone():cross(u0):normalize()
    local lf = neck.look:clone():normalize()
    local uf = neck.up:clone()
    uf = (uf - lf * uf:dot(lf)):normalize()
    local sf = lf:clone():cross(uf):normalize()
    -- 257d: the eye position coming in here already moves with the view (DRIVE_HEAD recordings: looking up 50 deg the
    -- incoming eye sits ~83 mm forward, a 127 deg glance moves it ~0.24 m sideways / 0.15 m back, plus the profile
    -- side offset swinging with the view). A pivot taken from it moves with it, and the arc only undid that shift:
    -- the view turned in place. Base the arc on the eye as it was while looking straight (car frame), held while
    -- the view is turned and blended in over 1.5-4 deg.
    do
      local w2lP = car.worldToLocal
      local cur = w2lP:transformPoint(neck.position)
      local turned = math.deg(math.acos(math.clamp(lf:dot(l0), -1, 1)))
      if not pv.restC or turned < 1.5 then pv.restC = cur end
      local w = math.saturate((turned - 1.5) / 2.5)
      if w > 0 then neck.position = car.bodyTransform:transformPoint(cur + (pv.restC - cur) * w) end
    end
    local pivot = neck.position - u0 * (cfg.PIVOT.DOWN or 0.11) - l0 * (cfg.PIVOT.BACK or 0)
    local v = neck.position - pivot
    neck.position = pivot + sf * v:dot(s0) + uf * v:dot(u0) + lf * v:dot(l0)
    neck.look, neck.up = lf, uf

    -- 257b: the look input (joystick / mouse / keys) is not in the incoming `neck` here: CSP applies it after this
    -- script as a turn in place at the eye (the recordings: model turn = camera turn 1.000, eye residual 2.2 mm per deg
    -- = a 0.12 m arm, unchanged with the pivot on). Measure that turn from last frame -- the final camera (sim.camera*)
    -- against what this script output -- in the car's frame, and move the eye along the arc it needs. CSP then turns
    -- the view in place, so in total the view turns about the pivot (one frame late while the look input moves).
    -- 257c: last frame's final camera is read in last frame's car frame (pv.w2l): with this frame's car frame it
    -- came out shifted by the car's travel per frame (0.0036 m per km/h in the recordings).
    local w2l = car.worldToLocal
    local body = car.bodyTransform
    local pw2l = pv.w2l or w2l
    pv.look, pv.lookDeg, pv.T = nil, 0, nil
    local rotC = nil   -- last frame's CSP turn (script output -> final camera), car frame
    if (cfg.PIVOT.LOOK_AFTER or 1) >= 0.5 and pv.outL then
      local cl = pw2l:transformVector(sim.cameraLook):normalize()
      local cu = pw2l:transformVector(sim.cameraUp)
      cu = (cu - cl * cu:dot(cl)):normalize()
      local cs = cl:clone():cross(cu):normalize()
      local ol, ou, os_ = pv.outL, pv.outU, pv.outS
      rotC = function(a) return cs * a:dot(os_) + cu * a:dot(ou) + cl * a:dot(ol) end
      pv.lookDeg = math.deg(math.acos(math.clamp(cl:dot(ol), -1, 1)))
      if pv.lookDeg > 0.05 and pv.lookDeg < 175 then
        -- rotation taking last frame's script output to last frame's final camera, applied to the eye arm (car frame)
        local pivotC, eyeC = w2l:transformPoint(pivot), w2l:transformPoint(neck.position)
        neck.position = body:transformPoint(pivotC + rotC(eyeC - pivotC))
      end
    end
    -- 257c: CSP's look turn also MOVES the eye (recordings, basic profile: pitch turns about a point ~8 cm above the
    -- eye, a 126 deg glance shifts it ~0.24 m sideways / 0.15 m back). Measure that shift -- last frame's final eye
    -- minus last frame's script output -- and take it off this frame's output, so the final eye stays on the arc.
    local eyeOut = w2l:transformPoint(neck.position)   -- where the eye should end up (car frame)
    if (cfg.PIVOT.LOOK_CANCEL or 1) >= 0.5 and pv.outE then
      local T = pw2l:transformPoint(sim.cameraPosition) - pv.outE
      if T:length() < 0.6 then
        pv.T = T
        neck.position = body:transformPoint(eyeOut - T)
      end
    end
    -- this frame's output, car frame, for the next frame's comparison
    local ol = w2l:transformVector(neck.look):normalize()
    local ou = w2l:transformVector(neck.up)
    ou = (ou - ol * ou:dot(ol)):normalize()
    pv.outL, pv.outU, pv.outS = ol, ou, ol:clone():cross(ou):normalize()
    pv.outE = w2l:transformPoint(neck.position)
    pv.w2l = w2l:clone()

    -- 257c: the driver-model sync copies the camera's ORIENTATION but moves the neck by this script's output shift
    -- only (not by CSP's post-script look shift), so camera vs model eye can't be closed through the sync. DRIVE_HEAD
    -- turns the sync off and puts RIG_Nek itself where the predicted final camera needs it: final orientation = last
    -- frame's CSP turn applied to this output, final eye = eyeOut, neck = eye - final basis x (eye in neck frame).
    if (cfg.PIVOT.DRIVE_HEAD or 0) >= 0.5 then pvDriveHead(eyeOut, rotC and rotC(ol) or ol, rotC and rotC(ou) or ou, body) end

    if ac.getSim().frame % 30 == 0 then
      ac.debug('PIVOT', string.format('look input after the script %.1f deg | CSP look shift %.1f mm (cancelled) | nod %.2f deg, roll %.2f deg | head driven %s',
        pv.lookDeg or 0, pv.T and pv.T:length() * 1000 or 0, math.deg(pv.nod or 0), math.deg(pv.roll or 0), tostring(pv.nek ~= nil and (cfg.PIVOT.DRIVE_HEAD or 0) >= 0.5)))
    end
  end


  if hrOn then hrApply(pitch, roll, yaw) end

end


-- ========================================================================
-- Vector helpers
-- ========================================================================

function vec3Rotate(
  vector,
  axis,
  angle
)

  local c = math.cos(angle)
  local s = math.sin(angle)

  local d =
    vec3Dot(
      axis,
      vector
    )

  return
    vector * c
    + vec3Cross(axis, vector) * s
    + axis * (
      d * (1 - c)
    )
end


function vec3Normalize(v)

  local len =
    math.sqrt(
      v.x * v.x
      + v.y * v.y
      + v.z * v.z
    )

  if len < 1e-8 then
    return vec3(0, 1, 0)
  end

  return vec3(
    v.x / len,
    v.y / len,
    v.z / len
  )
end


function vec3Cross(v1, v2)

  return vec3(
    v1.y * v2.z
      - v1.z * v2.y,

    v1.z * v2.x
      - v1.x * v2.z,

    v1.x * v2.y
      - v1.y * v2.x
  )
end


function vec3Dot(v1, v2)

  return
    v1.x * v2.x
    + v1.y * v2.y
    + v1.z * v2.z
end


function math.lerp(a, b, t)
  return a + (b - a) * t
end