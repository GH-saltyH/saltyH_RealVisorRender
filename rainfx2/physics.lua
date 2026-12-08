-- RainFX v2 physics (rev7): drop dynamics inputs, parameters and diagnostics, kept
-- separate from optics/appearance so the physics can be reviewed and tested on its own.
-- The GPU side is r2DropVelocity / r2Predict in shaders/common.hlsl; every formula
-- here mirrors it 1:1 (keep in sync). Units: SI unless the name says MM.
-- (C-clean 2026-11-04: the rev40 random stagnation gusts are removed from the GPU and here.)
-- Review and sources: docs/RAINFX_V2_CORE.md section 14.

local P = {}

-- Defaults (merged into the core parameter table by init.lua).
P.DEFAULTS = {
  shapeK = 2.0944,          -- V / r^3 (mm^3/mm^3): hemispherical cap, contact angle ~90 deg
  -- contact-angle hysteresis: Fpin = gamma * 2r * dcos * noise (Furmidge)
  surfaceTension = 0.072,   -- N/m, water
  pinCoat = 0.18,           -- dcos on the hydrophobic coat (visor exterior)
  pinGlass = 0.35,          -- dcos on bare polycarbonate
  pinNoiseMin = 0.9, pinNoiseMax = 1.1,   -- per-cell heterogeneity (F5: 0.6-1.4 x defects 0.65-1.35 spread the onset speed x1.4 -> whole regions froze)
  pinKinetic = 0.9,         -- hysteresis of a moving drop / static (rev8 0.6; F4b 0.9: a just-depinned drop crawls (reference 3 cm/s), no 0.07 m/s jump)
  -- motion: quasi-steady sliding, v = (F - Fpin) / (friction * r)
  -- rev19 (rev18 Debug 4: the right third ran into the solver limit at 1x): 0.06 slid a 2.2 mm
  -- drop at 1.4 m/s under gravity alone, i.e. capillary number Ca = mu v / gamma = 0.019, above
  -- the pearling/rivulet transition of sliding drops (Ca ~ 0.005-0.01, Podgorski, Flesselles &
  -- Limat 2001; Le Grand, Daerr & Limat 2005). Contact-line dissipation for a ~90 deg cap is
  -- F ~ (3 mu ln(L/a) / theta) * 4r * v ~ 0.1..0.15 * r * v (ln ~ 10..15).
  friction = 0.3,           -- N s/m^2 (F4b 0.15 -> 0.3: reference small drop 25 mm in 0.83 s at 5th gear; gravity: 2.2 mm ~0.25 m/s)
  rhoAir = 1.2,   -- F4: dragCd removed (air load = size law P.airLoad)
  -- rev13: 0.35 streamed every drop >= 0.2 mm off the visor at 250 km/h (drop cover 1.5 %
  -- in all T3/T4 runs); reference B shows mostly static soft drops at speed (helmet behind
  -- screen/halo). 0.15: <= 0.3 mm stay, 0.5 mm creep, >= 1 mm stream/shed.
  airSurface = 0.15,        -- tangential air speed at the visor / free-stream relative air
  -- rev41 (rev40 review: drops crossed the visor in 'lightning' paths at 100-300 km/h;
  -- docs/tools/rainfx2_airflow_sim.py): 0.5 / 1.2 let 0.4-1.5 mm drops slide 0.2-0.7 m over 2 s.
  -- With 0.30 / 0.45 they creep or are blown off within 0.01-0.3 s after 1-30 mm (short trails).
  -- rev42 (rev41 recording): 1 mm on the visor is ~30 px, 0.3 m/s ~150 px per frame -> jumps. Moving
  -- drops now creep (speed saturates smoothly at vMax); drops whose AIR drag exceeds shedK x pinning are
  -- blown off at once (no visible run across the visor).
  vMax = 0.08,              -- m/s, R6: only the visor's motion-stretch reference speed (physics uncapped)
  -- rev47 helmet aerodynamics (P.aeroForces): effective free stream at the helmet (cockpit / screen
  -- shielding), helmet radius, stagnation point elevation above the visor centre (deg, + = above ->
  -- flow over the visor runs down and out), buffeting wander of the stagnation point (deg at 250 km/h)
  aeroKU = 0.8, helmetR = 0.13,   -- rev47c 0.35 compensated the 18x drag (Cd 1); F1 0.5; F1b 0.8 (F1 review: at 0.5 the air-only critical radius was 0.6-1.2 mm at 200-250 km/h (sin theta, BL, pin spread), few drops ran) -> 1.15 mm @100, 0.44 @200, 0.34 @250 km/h (theta 45) = reference S1 / S2
  stagElevDeg = 28.0, buffetDeg = 4.0, buffetHz = 1.5,   -- 2026-11-30 user retune 28 deg (several weathers vs reference scenes, TRAIL_REVIEW3 section 85); 2026-11-07 user fix 24 deg (reference diagonal flow, SPRAY_RAIN_REF s23); rev48-M1 35; rev47b buffet 4/1.5
  turbI = 0.15, turbHz = 4.0, turbMM = 15.0,   -- T1 (2026-11-06): cockpit turbulence u' = turbI kU U, frozen eddies turbMM drifting at turbHz (SPRAY_RAIN_REF s15)
  -- rev47b runback: drops blown loose slide with the air (speed runbackK x air at the drop top, between
  -- vMax and runbackMax), lift off only above liftMM; sliding inertia slideTau; impact splash share
  -- rev47c (REV47B_REVIEW: 0.5 m/s = ~250 px per frame at the visor scale; references show visible flow of a
  -- few cm/s): runbackK 0.03 -> 0.003, runbackMax 0.5 -> 0.06, slideTau 0.1 -> 0.15, impactLoss 0.3 -> 0.15
  impactLoss = 0.15,   -- R6 (B5b 2026-11-30: runbackMax -- the retired trail water's flow top speed -- removed)
  -- rev47 drop inertia (s): a drop's speed relaxes to the force-driven target over dropTau (contact-line
  -- relaxation); acceleration low-pass of the helmet (neck), cut-off Hz and damping
  dropTau = 0.04, neckHz = 3.0, neckZeta = 0.7, headAccK = 1.0, headAccMaxG = 2.0,
  -- shed test uses the UNCAPPED quasi-steady speed: 3.0 at friction 0.06 = 1.2 at 0.15 (same force,
  -- airflow shedding at speed unchanged)
  -- losses
  -- rev9: 0.02 removed ~2%/mm from a 0.5 mm drop (half its volume across the visor),
  -- drops shrank below the kinetic threshold and stopped mid-way. Hydrophobic coat: ~0.25.
  minRadiusMM = 0.04, maxRadiusMM = 3.0,   -- SZ2 (2026-11-06): back to 3.0 -- SZ1's 0.5 cap made one uniform size and blocked merges / sheet joins (sheetConnA)
    -- rev48-R7a: 3.0 (R3b 1.9 clipped merged pairs: 'a drop that ate another kept its size'); the big-drop window draws it;   -- rev41: 0.08 / 2.2 (rev40 review: many more small drops, max much smaller)
  pinMM = 4.0,              -- rev41: pinning heterogeneity feature size (smooth field, was white noise per cell)
  coalesceK = 1.0,
  windK = 1.0,              -- ambient wind reaching the visor (CSP wind ignores pits/cockpit shelter)
  rainWindK = 0.6,          -- rev48-W1h: rain drift by the wind -- CSP wind is a reference (~10 m) speed; log law at the
                            -- helmet (~1 m) ~0.6, less with shelter. Drops relax to the wind in vt/g ~0.6 s, so they do drift.
  -- water film W (rev11): lubrication-theory film, see P.filmVelocity
  filmCf = 0.005,           -- skin-friction coefficient of the air over the film
  filmFlowK = 1.0,          -- gain on the film velocity
  filmMaxMM = 0.5,          -- W = 1 thickness
  sprayDiamMM = 0.09,       -- rev48-P2: fine tyre spray, number mean 70-90 um (Shearman; Borg & Vevang)
  splashShare = 0.05,       -- rev48-P2: ballistic tread drops (1-4 mm) as a share of the near-field spray water
  -- rev14 (rev13 review): 0.35 left Heavy Rain at 250 km/h with no film (eq 0.068 mm < 0.05-0.15 window)
  -- rev21: 0.8 x 0.59 / 0.88 -- the R-size rule leaves more rain unresolved at speed (Heavy Rain
  -- T3: 0.88 vs 0.59 of the volume), so the share is rescaled to keep the rev15 film calibration.
  filmRainK = 0.54,         -- rev15: 0.8 (0.7 left Heavy Rain/Hurricane T3 at 43-48 %, target > 50 %)
                            -- share of non-sticking rain that joins the film (rest: micro haze)
  -- solver
  maxSubsteps = 4,          -- automatic substeps never exceed this
  gatherCells = 1.95,       -- max displacement per substep (5x5 gather window)
}

-- World-space inputs from the sim. car.acceleration is car-local G (x side, y up,
-- z look); a drop on the car feels gravity minus the car acceleration.
function P.inputs(sim, p, out)
  out = out or {}
  local car = ac.getCar(sim.focusedCar >= 0 and sim.focusedCar or 0) or ac.getCar(0)
  local carVel = car and car.velocity or vec3()
  -- rev47: the car part of the acceleration (m/s^2, world) is returned separately; init.lua adds the
  -- head (visor) motion, low-pass filters it like the neck does and forms accelW = gravity - filtered.
  local carAcc = vec3()
  if car and car.acceleration and car.side then
    local a = car.acceleration
    carAcc = (car.side * a.x + car.up * a.y + car.look * a.z) * 9.81
  end
  local accel = vec3(0, -9.81, 0) - carAcc
  out.carAccW = carAcc
  -- rev48 wind source (rev47l / S1 reviews: in a REPLAY whose weather a controller overrides, the visor
  -- exposure ignored the wind direction). sim.windVelocityKmh (game-space vector) is the live source; in
  -- replays it keeps the recorded wind, while the controller override reaches the conditions set
  -- (ac.overrideReplayConditions -> sim.weatherConditions.wind: real-world compass direction, km/h).
  -- Compass -> game space: ac.getCompassAngle gives the track orientation; the convention offset (from /
  -- to, handedness of the track) is CALIBRATED live from windDirectionDeg vs the game-space vector and kept
  -- in p.windDirOffsetDeg (init.lua stores it), default 180 (meteorological 'from').
  local wk = sim.windVelocityKmh or vec2()
  local wind = vec3(wk.x, 0, wk.y) / 3.6
  local wkLen = math.sqrt(wk.x * wk.x + wk.y * wk.y)
  local wsKmh = sim.windSpeedKmh or 0
  out.windSource = 'windVelocityKmh'
  out.windCalibrated = nil
  local compass = ac and ac.getCompassAngle
  local function fromCompass(deg)
    local cz = compass(vec3(0, 0, 1)) or 0
    local cx = compass(vec3(1, 0, 0)) or 90
    local hand = ((cx - cz) % 360) < 180 and 1 or -1
    local d = math.rad(deg - cz)
    return vec3(hand * math.sin(d), 0, math.cos(d))
  end
  local live = not sim.isReplayActive
  if compass and live and wkLen > 2 and sim.windDirectionDeg then
    -- calibrate: compass angle of the actual game-space wind minus the reported direction
    local off = ((compass(vec3(wk.x, 0, wk.y)) or 0) - sim.windDirectionDeg) % 360
    local prev = p.windDirOffsetDeg or off
    local dd = ((off - prev + 540) % 360) - 180
    p.windDirOffsetDeg = (prev + 0.1 * dd) % 360
    out.windCalibrated = p.windDirOffsetDeg
  end
  local cond = sim.weatherConditions
  local cw = cond and cond.wind
  if compass and not live and cw then
    local kmh = 0.5 * ((cw.speedFrom or 0) + (cw.speedTo or cw.speedFrom or 0))
    wind = fromCompass((cw.direction or 0) + (p.windDirOffsetDeg or 180)) * (kmh / 3.6)
    out.windSource = string.format('replay conditions %.0f deg %.0f km/h', cw.direction or 0, kmh)
  elseif compass and wsKmh > 1 and wkLen < 0.2 * wsKmh then
    wind = fromCompass((sim.windDirectionDeg or 0) + (p.windDirOffsetDeg or 180)) * (wsKmh / 3.6)
    out.windSource = string.format('windDirectionDeg %.0f (fallback)', sim.windDirectionDeg or 0)
  end
  local air = wind * (p.windK or 1) - carVel
  local rainVel = vec3(0, -p.terminalSpeed, 0) + wind * (p.rainWindK or 0.6) - carVel   -- W1h: own wind factor
  out.accelW, out.airW = accel, air
  out.rainVel = rainVel
  out.rainVelWorld = vec3(0, -p.terminalSpeed, 0) + wind * (p.rainWindK or 0.6)   -- section 255: fall path over the ground (cover rays)
  out.speedRel = rainVel:length()
  -- breakdown for the review UI
  out.carSpeed = carVel:length()
  out.windSpeed = wind:length()
  out.windSpeedSim = (sim.windSpeedKmh or 0) / 3.6
  out.airSpeed = air:length()
  out.accelG = accel:length() / 9.81
  return out
end

-- rev47 helmet aerodynamics (docs/RAINFX_V2_REV46_REVIEW.md section 3, docs/tools/rainfx2_helmet_aero.py):
-- helmet ~ sphere R_h; outer flow u_e = 1.5 kU U sin(theta) away from the stagnation point; laminar
-- stagnation boundary layer delta = 2.4 sqrt(nu / a), a = 1.5 kU U / R_h; the drop top (0.6 r) sees
-- u_e f(0.6 r / delta), f = x (2 - x) below 1; pressure gradient V rho u_e du_e/ds pushes outward (F3).
-- Mirrored by common.hlsl r2DropVelocity (PHYS-UI below).
P.NU_AIR = 1.5e-5
function P.aeroScales(p, U)
  local ue = 1.5 * p.aeroKU * U
  local a = ue / math.max(p.helmetR, 0.02)
  local delta = a > 1e-3 and 2.4 * math.sqrt(P.NU_AIR / a) * 1000 or 50
  return ue, a, math.min(delta, 50)
end
-- rev48-F4: air load on a sessile drop = the coat pinning x (u / U_c(V))^2, U_c = shedU10 (V / 10 uL)^-shedBeta
function P.criticalU(p, rMM)
  local V = p.shapeK * rMM * rMM * rMM
  return (p.shedU10 or 20) * math.max(V / 10, 1e-7) ^ (-(p.shedBeta or 0.1))
end
function P.airLoad(p, rMM, u)
  local Uc = P.criticalU(p, rMM)
  return p.surfaceTension * 2 * rMM * 1e-3 * p.pinCoat * (u / Uc) ^ 2
end
-- PHYS-UI (2026-11-07, SPRAY_RAIN_REF s24): the UI / substep diagnostics follow the shader law (common.hlsl r2DropVelocity):
-- air load = coat pinning x (u / U_c(V))^2 with u^2 = u_e^2 + u'^2 (T1 RMS), x the boundary-layer growth factor (F2a,
-- R2_BLT, calibrated at 45 deg), + the stagnation pressure gradient (F3); the sliding speed solves the dynamic retention
-- (F2b). Before, P.forces used the legacy surface air (relative air x airSurface 0.15) and no F2 / F3 / T1.
local BLT = { 1.0, 0.733, 0.766, 0.826, 0.928, 1.10, 1.42, 2.49 }   -- = common.hlsl R2_BLT
local function blDeltaRatio(thetaRad)
  local x = math.min(math.max(math.deg(thetaRad) / 15, 0), 6.999)
  local i = math.floor(x)
  return BLT[i + 1] + (BLT[i + 2] - BLT[i + 1]) * (x - i)
end
local function blProfile(x) return x < 1 and x * (2 - x) or 1 end
function P.blLoad(p, rMM, U, thetaRad)
  if p.blGrowth == false then return 1 end
  local _, _, delta = P.aeroScales(p, U)
  local q = blProfile(0.6 * rMM / math.max(delta * blDeltaRatio(thetaRad), 1e-3)) / math.max(blProfile(0.6 * rMM / math.max(delta * 0.826, 1e-3)), 1e-4)
  return q * q
end
-- air force on a drop at theta from the stagnation point (N): drag (BL, T1 RMS) + pressure gradient
function P.aeroForces(p, rMM, U, thetaRad, pinCos)
  local r = rMM * 1e-3
  local ue0, a = P.aeroScales(p, U)
  local s, c = math.sin(thetaRad), math.cos(thetaRad)
  local w = math.min(math.max((c + 0.1) / 0.3, 0), 1); w = w * w * (3 - 2 * w)      -- windward weight (smoothstep -0.1..0.2)
  local ue = ue0 * s * w
  local ut = (p.turbI or 0.15) * ue0 / 1.5 * 1.0 * w                                  -- T1 RMS (unit-RMS noise)
  local Fd = P.airLoad(p, rMM, math.sqrt(ue * ue + ut * ut)) * P.blLoad(p, rMM, U, thetaRad)
  local Fp = 0
  if (p.pgradK or 1) > 0 and c > 0 then
    Fp = (p.pgradK or 1) * p.shapeK * rMM ^ 3 * 1e-9 * (p.rhoAir or 1.2) * ue0 * a * s * c * w   -- F3
  end
  return Fd + Fp, p.surfaceTension * 2 * r * pinCos
end
-- the largest air force over the windward face (the worst case of P.forces / substeps)
function P.airMax(p, rMM, U)
  local best = 0
  for deg = 0, 90, 5 do
    local F = P.aeroForces(p, rMM, U, math.rad(deg), 0)
    if F > best then best = F end
  end
  return best
end
-- Smallest radius (mm) swept by the air alone at angle theta from the stagnation point.
function P.aeroCritical(p, U, thetaRad, pinCos)
  local lo, hi = 0.01, 5.0
  local function moves(rr) local F, Fp = P.aeroForces(p, rr, U, thetaRad, pinCos); return F > Fp end   -- R6: depins (shedK removed)
  if not moves(hi) then return math.huge end
  if moves(lo) then return lo end
  for _ = 1, 40 do
    local m = 0.5 * (lo + hi)
    if moves(m) then hi = m else lo = m end
  end
  return hi
end
-- Car speed (km/h) at which a drop of radius rMM depins on the air alone at theta (pin factor 1)
function P.depinKmh(p, rMM, thetaRad)
  local function moves(U) local F, Fp = P.aeroForces(p, rMM, U, thetaRad, p.pinCoat); return F > Fp end
  local lo, hi = 0.5, 150
  if not moves(hi) then return math.huge end
  for _ = 1, 40 do
    local m = 0.5 * (lo + hi)
    if moves(m) then hi = m else lo = m end
  end
  return hi * 3.6
end

-- Forces for one drop radius (mm): full tangential gravity gTan and the worst windward air of the helmet at relative
-- air speed U (m/s) -- the upper bound used by the substep count and the UI.
function P.forces(p, rMM, gTan, U, pinCos, noise)
  local r = rMM * 1e-3
  local mass = 1e-6 * p.shapeK * rMM * rMM * rMM
  local Fg = mass * gTan
  local Fa = (U and U > 0) and P.airMax(p, rMM, U) or 0
  local Fpin = p.surfaceTension * 2 * r * pinCos * (noise or 1)
  return Fg, Fa, Fpin
end

-- F2b dynamic retention / (2 gamma r) at speed v (= common.hlsl r2DynRetUnit)
local function dynRetUnit(p, v, rMM)
  local K = 9 * math.log(math.max(rMM * 1e6, 10))
  local ca = v / 72
  local thr = math.rad(p.trailThetaRDeg or 28)
  local tha = math.acos(math.min(math.max(math.cos(thr) - p.pinCoat, -1), 1))
  local tr3 = thr ^ 3 - K * ca
  local thrD = tr3 > 0 and tr3 ^ (1 / 3) or 0
  local thaD = math.min((tha ^ 3 + K * ca) ^ (1 / 3), 3)
  return (math.cos(thrD) - math.cos(thr)) + (math.cos(tha) - math.cos(thaD))
end
-- Quasi-steady speed (m/s) with the forces aligned (upper bound); friction law + dynamic retention (bisection)
function P.speed(p, rMM, gTan, U, pinCos)
  local Fg, Fa, Fpin = P.forces(p, rMM, gTan, U, pinCos)
  local F = Fg + Fa
  if F <= Fpin then return 0 end
  local fr = p.friction * rMM * 1e-3
  local v = (F - Fpin) / fr
  if p.dynRet ~= false then
    local lo, hi, kR = 0, v, p.surfaceTension * 2 * rMM * 1e-3
    for _ = 1, 20 do
      local m = 0.5 * (lo + hi)
      if (F - Fpin - kR * dynRetUnit(p, m, rMM)) / fr > m then lo = m else hi = m end
    end
    v = lo
  end
  return v
end

-- Legacy estimate kept ONLY for the auto substep count (init.lua): the surface air = relative air x airSurface. The shader
-- law (P.speed) would raise the auto substeps at speed (2-4x cells cost) -- a performance change to decide on its own.
function P.speedLegacySubsteps(p, rMM, gTan, airTan, pinCos)
  local Fa = P.airLoad(p, rMM, airTan * p.airSurface)
  local F = 1e-6 * p.shapeK * rMM ^ 3 * gTan + Fa
  local Fpin = p.surfaceTension * 2 * rMM * 1e-3 * pinCos
  if F <= Fpin then return 0 end
  return (F - Fpin) / (p.friction * rMM * 1e-3)
end

-- Smallest radius (mm) that moves, by bisection on F(r) - Fpin(r) (monotone in r).
function P.criticalRadius(p, gTan, U, pinCos)
  local lo, hi = 0.02, 6.0
  local function moves(r) local Fg, Fa, Fpin = P.forces(p, r, gTan, U, pinCos); return Fg + Fa > Fpin end
  if not moves(hi) then return math.huge end
  if moves(lo) then return lo end
  for _ = 1, 40 do
    local m = 0.5 * (lo + hi)
    if moves(m) then hi = m else lo = m end
  end
  return hi
end

-- Film mean velocity (m/s) for thickness hMM on a surface with full tangential g / air.
function P.filmVelocity(p, hMM, gTan, airTan)
  local h = hMM * 1e-3
  local u = airTan * p.airSurface
  local tau = 0.5 * p.rhoAir * p.filmCf * u * u
  return math.min((tau * h / 2e-3 + 1000 * gTan * h * h / 3e-3) * p.filmFlowK, 1.0)
end

-- Substeps so the fastest expected drop stays inside the gather window.
function P.substeps(p, dt, cellMM, userMin, vExpected)
  local need = math.ceil(vExpected * dt * 1000 / (p.gatherCells * cellMM))   -- R6 (maxSubsteps bounds it)
  return math.max(userMin, math.min(p.maxSubsteps, math.max(1, need)))
end

-- Diagnostics for the UI and the doc (no GPU readback; analytic for the current inputs).
function P.diagnose(p, inp, h, cellMM, out)
  out = out or {}
  local g = inp.accelG * 9.81
  local a = inp.airSpeed
  out.rcGravCoat = P.criticalRadius(p, g, 0, p.pinCoat)
  out.rcGravGlass = P.criticalRadius(p, g, 0, p.pinGlass)
  out.rcAllCoat = P.criticalRadius(p, g, a, p.pinCoat)
  out.rcGravCoatKin = P.criticalRadius(p, g, 0, p.pinCoat * p.pinKinetic)
  out.v05 = P.speed(p, 0.5, g, a, p.pinCoat)
  out.v10 = P.speed(p, 1.0, g, a, p.pinCoat)
  out.v20 = P.speed(p, 2.0, g, a, p.pinCoat)
  out.vGather = (h and h > 0) and p.gatherCells * cellMM * 1e-3 / h or 0
  -- film equilibrium at full exposure over a visor run of L = 0.1 m:
  -- supply * L = h * v(h) + drain * h * L   (outflow at the edge + drainage), bisection in h.
  local q = (p.filmRateMMs or 0) * 1e-3 * 0.1
  local lo, hi = 0, p.filmMaxMM
  for _ = 1, 30 do
    local m = 0.5 * (lo + hi)
    local out_ = m * 1e-3 * P.filmVelocity(p, m, g, a) + (p.filmDrain or 0.5) * m * 1e-3 * 0.1
    if out_ > q then hi = m else lo = m end
  end
  out.filmEqMM = hi
  out.filmVel = P.filmVelocity(p, hi, g, a)
  return out
end

return P
