-- Section 257: neck / camera diagnostics (read only; changes nothing on screen).
-- Each frame, in the focused car's frame (car root node, read in the same scene state as the bones):
--   camera eye / look / up, DRIVER:RIG_Nek and DRIVER:RIG_Head origin / axes.
-- Reference (taken on 'Reset reference', looking straight at rest): the camera eye pose expressed in the
-- Head and Nek bone frames. Afterwards "model eye" = bone frame x reference; the residual between the camera and
-- the model eye says how exactly CSP's driver-model sync reproduces the camera (position mm, angle deg).
-- Lag: cross-correlation of frame-to-frame changes (camera vs head) over the last N frames.
-- Recording: CSV rows to <app>/tmp/neck_diag_<time>.csv for offline analysis (docs/tools/neck_diag_analyze.py).
return function(appFolder)
    local M = { on = false, rec = false, rows = {}, hist = {}, N = 180, lag = {}, peak = {} }

    local function basis(toCar, m)
        local p = toCar:transformPoint(m.position)
        local l = toCar:transformVector(m.look):normalize()
        local u = toCar:transformVector(m.up)
        u = (u - l * u:dot(l)):normalize()
        return p, l, u, l:clone():cross(u):normalize()
    end
    local function toBasis(v, s, u, l) return vec3(v:dot(s), v:dot(u), v:dot(l)) end
    local function fromBasis(c, s, u, l) return s * c.x + u * c.y + l * c.z end
    local function ang(a, b) return math.deg(math.acos(math.clamp(a:dot(b), -1, 1))) end

    function M:refs()
        local sim = ac.getSim()
        local idx = sim and sim.focusedCar or 0
        if self.car == idx and self.root then return true end
        if os.clock() < (self.retry or 0) then return false end
        self.retry = os.clock() + 2
        local ok = pcall(function()
            local root = ac.findNodes('carRoot:' .. idx)
            -- 257b: the first run read RIG_Head and RIG_Nek as the same matrix; take each explicitly with :at(1),
            -- search Head under the neck first, and show the names that were found
            local nekL = root:findNodes('DRIVER:RIG_Nek')
            if #nekL == 0 then error('DRIVER:RIG_Nek not found') end
            local nek = nekL:at(1)
            local headL = nek:findNodes('DRIVER:RIG_Head')
            if #headL == 0 then headL = root:findNodes('DRIVER:RIG_Head') end
            if #headL == 0 then error('DRIVER:RIG_Head not found') end
            local head = headL:at(1)
            self.root, self.nek, self.head, self.car = root, nek, head, idx
            self.names = string.format('neck node "%s" (%d found), head node "%s" (%d found)', nek:name(), #nekL, head:name(), #headL)
        end)
        if not ok then self.status = 'driver bones not found for car ' .. tostring(idx) end
        self.ref = nil
        return ok
    end

    function M:update()
        if not self.on then return end
        if not self:refs() then return end
        local toCar = self.root:getWorldTransformationRaw():clone():inverse()
        -- 257b: at speed the camera came out ~one frame ahead of the root node (0.0036 m per km/h). The camera is
        -- taken through the car's own worldToLocal (its state for this frame) and the bones through their root node.
        local car = ac.getCar(self.car)
        local camTo = (car and car.worldToLocal) or toCar
        local cE = camTo:transformPoint(ac.getCameraPosition())
        local cL = camTo:transformVector(ac.getCameraForward()):normalize()
        local cU = camTo:transformVector(ac.getCameraUp()):normalize()
        local nP, nL, nU, nS = basis(toCar, self.nek:getWorldTransformationRaw():clone())
        local hP, hL, hU, hS = basis(toCar, self.head:getWorldTransformationRaw():clone())
        if not self.ref then
            self.ref = {
                hE = toBasis(cE - hP, hS, hU, hL), hL = toBasis(cL, hS, hU, hL), hU = toBasis(cU, hS, hU, hL),
                nE = toBasis(cE - nP, nS, nU, nL), nL = toBasis(cL, nS, nU, nL),
                cE = cE:clone(), cL = cL:clone(),
            }
            self.peak = {}
        end
        local r = self.ref
        local mE = hP + fromBasis(r.hE, hS, hU, hL)          -- model eye by the head bone
        local mL = fromBasis(r.hL, hS, hU, hL):normalize()
        local kE = nP + fromBasis(r.nE, nS, nU, nL)          -- model eye by the neck bone alone
        local kL = fromBasis(r.nL, nS, nU, nL):normalize()
        local s = {
            posHead = (cE - mE):length() * 1000, angHead = ang(cL, mL),
            posNek = (cE - kE):length() * 1000, angNek = ang(cL, kL),
            camTurn = ang(cL, r.cL), camMove = (cE - r.cE):length() * 1000,
            modelMove = (mE - r.cE):length() * 1000,
            dNek = (cE - nP):length() * 1000, dHead = (cE - hP):length() * 1000,
        }
        self.cur = s
        for k, v in pairs(s) do self.peak[k] = math.max((self.peak[k] or 0) * 0.995, v) end
        -- lag: per-frame changes of the camera vs the head-implied eye / look
        local h = self.hist
        h[#h + 1] = { cy = math.atan2(cL.x, cL.z), cp = math.asin(math.clamp(cL.y, -1, 1)),
                      my = math.atan2(mL.x, mL.z), mp = math.asin(math.clamp(mL.y, -1, 1)),
                      cx = cE.x, cyy = cE.y, mx = mE.x, myy = mE.y }
        if #h > self.N then table.remove(h, 1) end
        self.frame = (self.frame or 0) + 1
        if self.frame % 30 == 0 and #h > 40 then
            for _, pair in ipairs({ { 'yaw', 'cy', 'my' }, { 'pitch', 'cp', 'mp' }, { 'side', 'cx', 'mx' }, { 'up', 'cyy', 'myy' } }) do
                local best, bestL, energy = -1e9, 0, 0
                for L = -4, 8 do
                    local acc = 0
                    for i = 10, #h do
                        local j = i - L
                        if j > 1 and j <= #h then
                            local a = h[i][pair[2]] - h[i - 1][pair[2]]
                            local b = h[j][pair[3]] - h[j - 1][pair[3]]
                            acc = acc + a * b
                        end
                    end
                    if acc > best then best, bestL = acc, L end
                end
                for i = 2, #h do local a = h[i][pair[2]] - h[i - 1][pair[2]]; energy = energy + a * a end
                self.lag[pair[1]] = { lag = bestL, energy = energy }
            end
        end
        -- 269: NeckFX inputs (what the cockpit-camera script reads: car.acceleration, wheel suspensionTravel, steer,
        -- speed), 1 s windows. Compare live vs replay: an input that holds the same value over several frames arrives
        -- at replay rate (stair steps), a small RMS means the drive is weak at the source.
        do
            local sim = ac.getSim()
            local w = self.inW or { n = 0, held = 0, sHeld = 0, ax = 0, ay = 0, az = 0, sv = 0, st = 0, dt = 0, t0 = os.preciseClock() }
            self.inW = w
            if car then
                local a = car.acceleration
                local su = (car.wheels[0].suspensionTravel + car.wheels[1].suspensionTravel
                    + car.wheels[2].suspensionTravel + car.wheels[3].suspensionTravel) * 0.25
                local d = sim.dt or 0
                w.n = w.n + 1
                if w.pa and a.x == w.pa.x and a.y == w.pa.y and a.z == w.pa.z then w.held = w.held + 1 end
                if w.ps and su == w.ps then w.sHeld = w.sHeld + 1 end
                w.ax, w.ay, w.az = w.ax + a.x * a.x, w.ay + a.y * a.y, w.az + a.z * a.z
                if w.ps and d > 0 then w.sv = w.sv + math.abs(su - w.ps) / d end
                w.st, w.dt = w.st + math.abs(car.steer or 0), w.dt + d
                w.pa, w.ps = a:clone(), su
                self.inRow = string.format('%.5f,%.5f,%.5f,%.6f,%.3f,%.5f,%s,%s', a.x, a.y, a.z, su, car.steer or 0, d,
                    tostring(car.physicsAvailable), tostring(sim.isReplayActive))
            end
            if os.preciseClock() - w.t0 >= 1 and w.n > 0 then
                local n = w.n
                self.inStat = string.format('frames %d | accel RMS x %.3f y %.3f z %.3f g (held %d%%) | susp speed %.4f m/s (held %d%%) | '
                    .. '|steer| %.1f deg | sim dt %.4f s', n, math.sqrt(w.ax / n), math.sqrt(w.ay / n), math.sqrt(w.az / n),
                    math.floor(100 * w.held / n), w.sv / n, math.floor(100 * w.sHeld / n), w.st / n, w.dt / n)
                self.inSrc = string.format('physicsAvailable %s | replay %s | replay frame %s ms | playback x%s',
                    tostring(car and car.physicsAvailable), tostring(sim.isReplayActive), tostring(sim.replayFrameMs),
                    tostring(sim.replayPlaybackRate))
                self.inW = nil
            end
        end
        -- 273: NeckFX probe from the cockpit-camera script (written neck joint, its readback, overwrite / parent lag,
        -- both bob sources). Same layout as cockpit.lua's rvNeckProbe.
        do
            if not self.probe then
                local ok, link = pcall(ac.connect, {
                    ac.StructItem.key('RealVisorNeckProbe_v2'),
                    beat = ac.StructItem.int32(), valid = ac.StructItem.int32(),
                    written = ac.StructItem.vec3(), rendered = ac.StructItem.vec3(),
                    localOver = ac.StructItem.vec3(), localOverRot = ac.StructItem.float(),
                    parentLag = ac.StructItem.vec3(), parentLagRot = ac.StructItem.float(),
                    suspPhys = ac.StructItem.float(), suspWheel = ac.StructItem.float(),
                    bobSrc = ac.StructItem.int32(), heaveVel = ac.StructItem.float(),
                    writtenLook = ac.StructItem.vec3(), localPos = ac.StructItem.vec3(), localLook = ac.StructItem.vec3(),
                    parentPos = ac.StructItem.vec3(), parentLook = ac.StructItem.vec3(),
                }, false, ac.SharedNamespace.Shared)
                self.probe = ok and link or false
                local ok2, fix = pcall(ac.connect, {
                    ac.StructItem.key('RealVisorNeckFix_v1'),
                    beat = ac.StructItem.int32(), enabled = ac.StructItem.int32(), corr = ac.StructItem.vec3(),
                }, false, ac.SharedNamespace.Shared)
                self.fix = ok2 and fix or false
            end
            local q = self.probe
            if q and q.beat ~= self.probeBeat then self.probeBeat, self.probeT = q.beat, os.preciseClock() end
            local alive = q and os.preciseClock() - (self.probeT or -1) < 0.5
            if q and alive and q.valid == 1 then
                local function f3(v) return string.format('%.5f,%.5f,%.5f', v.x, v.y, v.z) end
                self.probeRow = table.concat({ f3(q.written), f3(q.rendered), f3(q.localOver), string.format('%.5f', q.localOverRot),
                    f3(q.parentLag), string.format('%.5f', q.parentLagRot), string.format('%.6f,%.6f,%d,%.5f', q.suspPhys,
                    q.suspWheel, q.bobSrc, q.heaveVel) }, ',')
                -- 273b: the app-phase pose against what the camera script wrote this frame. a = neck (car frame),
                -- lo = neck LOCAL matrix vs the written local (overwritten later), pa = parent vs the parent the write used
                local P = self.nek:getParent()
                local Lm = self.nek:getTransformationRaw()
                local Pm = P and P:getWorldTransformationRaw():clone():mul(toCar)
                local aE = nP - q.written
                local aA = ang(nL, q.writtenLook:clone():normalize())
                local loE = Lm and (Lm.position - q.localPos) or vec3()
                local loA = Lm and ang(Lm.look:clone():normalize(), q.localLook:clone():normalize()) or 0
                local paE = Pm and (Pm.position - q.parentPos) or vec3()
                local paA = Pm and ang(Pm.look:clone():normalize(), q.parentLook:clone():normalize()) or 0
                self.appRow = string.format('%.5f,%.5f,%.5f,%.3f,%.5f,%.5f,%.5f,%.3f,%.5f,%.5f,%.5f,%.3f', aE.x, aE.y, aE.z, aA,
                    loE.x, loE.y, loE.z, loA, paE.x, paE.y, paE.z, paA)
                self.appStat = string.format('app-phase neck - written (%.1f %.1f %.1f) mm %.2f deg | local changed after write (%.1f %.1f %.1f) mm %.2f deg | '
                    .. 'parent moved after write (%.1f %.1f %.1f) mm %.2f deg', aE.x * 1000, aE.y * 1000, aE.z * 1000, aA,
                    loE.x * 1000, loE.y * 1000, loE.z * 1000, loA, paE.x * 1000, paE.y * 1000, paE.z * 1000, paA)
                -- A/B: integrate the app-phase position error into the joint correction the camera script applies
                local fx = self.fix
                if fx then
                    fx.beat = (fx.beat + 1) % 1000000
                    if self.fixOn then
                        -- 276: the 1-lap A/B (191044) showed the raw offset reaching 0.61 m; the old 0.2 m cap left up to
                        -- 0.4 m of it (the forward neck seen when looking down). Same gain, 1 m cap.
                        local c = fx.corr + aE * 0.2
                        if c:length() > 1.0 then c = c:normalize() * 1.0 end
                        fx.corr, fx.enabled = c, 1
                    else
                        fx.corr, fx.enabled = vec3(), 0
                    end
                end
                local e = q.rendered - q.written
                self.probeStat = string.format('rendered - written (%.1f %.1f %.1f) mm | local overwritten (%.1f %.1f %.1f) mm %.4f | '
                    .. 'parent lag (%.1f %.1f %.1f) mm %.4f | bob %s, heave %.4f m/s', e.x * 1000, e.y * 1000, e.z * 1000,
                    q.localOver.x * 1000, q.localOver.y * 1000, q.localOver.z * 1000, q.localOverRot,
                    q.parentLag.x * 1000, q.parentLag.y * 1000, q.parentLag.z * 1000, q.parentLagRot,
                    q.bobSrc == 1 and 'wheel height (replay)' or 'suspension travel', q.heaveVel)
            else
                self.probeRow = string.rep('nil,', 17) .. 'nil'
                self.appRow, self.appStat = string.rep('nil,', 11) .. 'nil', nil
                if self.fix then self.fix.enabled = 0 end
                self.probeStat = q and (q.valid == 1 and 'cockpit script not running' or 'head rig off') or 'no link'
            end
        end
        if self.rec then
            local sim = ac.getSim()
            local car = ac.getCar(self.car)
            local function v3(v) return string.format('%.5f,%.5f,%.5f', v.x, v.y, v.z) end
            self.rows[#self.rows + 1] = table.concat({ tostring(sim.frame), string.format('%.4f', os.preciseClock() - self.t0),
                string.format('%.2f', car and car.speedKmh or 0), tostring(sim.cameraMode),
                v3(cE), v3(cL), v3(cU), v3(nP), v3(nL), v3(nU), v3(hP), v3(hL), v3(hU), self.inRow or '0,0,0,0,0,0,nil,nil', self.probeRow,
                self.appRow or (string.rep('nil,', 11) .. 'nil'), self.fixOn and '1' or '0' }, ',')
            if #self.rows >= 30000 then self:stopRec() end
        end
    end

    function M:startRec()
        self.rows, self.rec, self.t0 = {}, true, os.preciseClock()
        self.file = string.format('%s/tmp/neck_diag_%s.csv', appFolder, os.date('%Y%m%d_%H%M%S'))
    end
    function M:stopRec()
        if not self.rec then return end
        self.rec = false
        local head = 'frame,t,speedKmh,cameraMode,cEx,cEy,cEz,cLx,cLy,cLz,cUx,cUy,cUz,nPx,nPy,nPz,nLx,nLy,nLz,nUx,nUy,nUz,hPx,hPy,hPz,hLx,hLy,hLz,hUx,hUy,hUz,accX,accY,accZ,susp,steer,simDt,physicsAvailable,replay'
            .. ',wX,wY,wZ,rX,rY,rZ,loX,loY,loZ,loRot,plX,plY,plZ,plRot,suspPhys,suspWheel,bobSrc,heaveVel'
            .. ',aX,aY,aZ,aDeg,lcX,lcY,lcZ,lcDeg,pmX,pmY,pmZ,pmDeg,fixOn'
        local ok, err = pcall(io.save, self.file, head .. '\n' .. table.concat(self.rows, '\n') .. '\n')
        self.status = ok and string.format('saved %d rows: %s', #self.rows, self.file) or ('save failed: ' .. tostring(err))
        self.rows = {}
    end

    function M:ui()
        if ui.checkbox('Neck / camera diagnostics (read only)', self.on) then
            self.on = not self.on
            if not self.on then self:stopRec() end
        end
        if not self.on then return end
        ui.sameLine(0, 12)
        if ui.button('Reset reference (look straight, at rest)') then self.ref = nil end
        ui.sameLine(0, 12)
        -- 257b: a constant ID -- the row count in the label changed the button's ID every frame and swallowed the click
        if ui.button((self.rec and string.format('Stop recording (%d rows)', #self.rows) or 'Record CSV') .. '###neckdiagrec') then
            if self.rec then self:stopRec() else self:startRec() end
        end
        if self.status then ui.textWrapped('  ' .. self.status) end
        if self.names then ui.textWrapped('  ' .. self.names) end
        -- 269: NeckFX inputs, raw car.acceleration x / y / z (SDK: x sideways, z forward; the cockpit script reads
        -- y for head roll and lateral shift, x for head pitch, z for the forward shift)
        ui.textWrapped('  NeckFX inputs: ' .. tostring(self.inStat or 'measuring'))
        ui.textWrapped('  input source: ' .. tostring(self.inSrc or '-'))
        ui.textWrapped('  neck probe: ' .. tostring(self.probeStat or '-'))   -- 273
        ui.textWrapped('  neck (app phase): ' .. tostring(self.appStat or '-'))   -- 273b
        if ui.checkbox('A/B: correct the neck joint by the app-phase error (section 273b)', self.fixOn == true) then
            self.fixOn = not self.fixOn
        end
        local s, p = self.cur, self.peak
        if not s then ui.text('  waiting for driver bones'); return end
        ui.text(string.format('  camera vs model eye (head bone): %.1f mm, %.2f deg   (peak %.1f mm, %.2f deg)', s.posHead, s.angHead, p.posHead or 0, p.angHead or 0))
        ui.text(string.format('  camera vs model eye (neck bone): %.1f mm, %.2f deg   (peak %.1f mm, %.2f deg)', s.posNek, s.angNek, p.posNek or 0, p.angNek or 0))
        ui.text(string.format('  camera from reference: turned %.1f deg, moved %.1f mm | model eye moved %.1f mm', s.camTurn, s.camMove, s.modelMove))
        ui.text(string.format('  eye to joint: neck %.1f mm, head %.1f mm (constant = sync keeps the eye on the joint arm)', s.dNek, s.dHead))
        local function lg(k) local v = self.lag[k]; return v and string.format('%+d fr', v.lag) or '-' end
        ui.text(string.format('  lag of the head behind the camera (frames, + = head later): yaw %s, pitch %s, side %s, up %s', lg('yaw'), lg('pitch'), lg('side'), lg('up')))
    end

    return M
end
