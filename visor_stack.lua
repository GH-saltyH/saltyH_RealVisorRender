-- R-2' VISOR LAYER STACK (docs/RAINFX_V2_TRAIL_REVIEW3.md sections 214 B, 226). The visor's optics as ONE layer list
-- (eye -> outside); every consumer reads its angle LUT (shaders/visorStackLut.hlsl), never its own Fresnel. A preset or
-- coat toggle only rebuilds the LUT (no rebake). Adding a layer (Pinlock, wet film) = one more entry in layers().
return function(d)
    local r=d.runtime
    local M={}
    -- Presets: tint = normal transmittance of the tinted body (RGB, whole thickness); mirrorOut / mirrorIn = normal
    -- reflectance of the outer mirror coating seen from outside / from inside (through the PC). New coating = one row.
    M.PRESETS={
        {name='Clear (baseline)',extAmount=1.0},   -- 277: exterior tint amount x this (clear visors read too dark at 1)
        {name='Light smoke',tint={.5,.5,.5}},
        {name='Dark smoke',tint={.2,.2,.2}},
        {name='Iridium blue',tint={.45,.45,.45},mirrorOut={.10,.16,.34},mirrorIn={.05,.06,.08}},
        {name='Iridium gold',tint={.45,.45,.45},mirrorOut={.38,.28,.10},mirrorIn={.08,.07,.05}},
        {name='User RGB',user=true},
        -- section 263: appended (saved indices stay valid). ext = exterior-only extras (GLASS_EXT_MRR tint pass): a mirror
        -- gradient top -> bottom along the visor's v; the stack LUT (first person) uses mirrorOut (the mean).
        {name='Iridium red',tint={.28,.22,.22},mirrorOut={.34,.08,.12},mirrorIn={.06,.04,.04}},
        {name='Golden rose',tint={.38,.30,.26},mirrorOut={.42,.24,.15},mirrorIn={.07,.06,.05},
            ext={top={.48,.34,.10},bottom={.40,.13,.20}}},
        {name='Clear tone (blue)',tint={.93,.95,.985},extAmount=0.99},   -- 276: half the absorption of the first cut (.86 .90 .97), same hue
    }
    -- Config tab order (UX): clear first, then light -> dark, then mirrors, user last
    M.ORDER={1,9,2,3,4,7,5,8,6}
    local K='RAIN_VISOR_OPTICS_STACK_'
    function M.presetIndex() return math.max(1,math.min(#M.PRESETS,math.floor((r[K..'PRESET'] or 1)+.5))) end
    function M.coated() return M.presetIndex()>1 end
    local function preset()
        local p=M.PRESETS[M.presetIndex()]
        if p.user then
            return {tint={r[K..'TINT_R'] or .5,r[K..'TINT_G'] or .5,r[K..'TINT_B'] or .5},
                mirrorOut=(r[K..'MIRROR'] or 0)>0 and {r[K..'MIRROR_R'] or .2,r[K..'MIRROR_G'] or .2,r[K..'MIRROR_B'] or .2} or nil,
                mirrorIn=(r[K..'MIRROR'] or 0)>0 and {r[K..'MIRROR_IN'] or .06,r[K..'MIRROR_IN'] or .06,r[K..'MIRROR_IN'] or .06} or nil,
                ext=(r[K..'MIRROR'] or 0)>0 and (r[K..'MIRROR_GRAD'] or 0)>0 and {
                    top={r[K..'MIRROR_R'] or .2,r[K..'MIRROR_G'] or .2,r[K..'MIRROR_B'] or .2},
                    bottom={r[K..'MIRROR2_R'] or .2,r[K..'MIRROR2_G'] or .2,r[K..'MIRROR2_B'] or .2}} or nil}
        end
        return p
    end
    M.preset=preset
    -- section 263: exterior view (GLASS_EXT_MRR tint pass). tint = body T at normal incidence (RGB), top / bottom = outer
    -- mirror reflectance at normal incidence (RGB; no coating -> the bare PC surface). nil = clear (pass skipped).
    -- 264: always = the clear visor too (the native EXT glass is cleared to alpha 0 outside; the pass owns its look).
    function M.exterior(always)
        if not always and not M.coated() then return nil end
        local p=preset();local n=r[K..'PC_N'] or 1.586;local t=r[K..'PC_T'] or .98
        local f=((n-1)/(n+1))^2
        local bare={f,f,f}
        local tint=p.tint or {1,1,1}
        local top=p.ext and p.ext.top or p.mirrorOut or bare
        local bottom=p.ext and p.ext.bottom or top
        return {tint={t*tint[1],t*tint[2],t*tint[3]},top=top,bottom=bottom,bare=f,n=n,amount=p.extAmount or 1}
    end
    -- swatch colour for the Config tab: the mirror (as seen from outside) if any, else the tint
    function M.swatch(i)
        local p=M.PRESETS[i]
        if p.user then p=preset() end
        local c=p.ext and {(p.ext.top[1]+p.ext.bottom[1])*.5,(p.ext.top[2]+p.ext.bottom[2])*.5,(p.ext.top[3]+p.ext.bottom[3])*.5}
            or p.mirrorOut or p.tint
        if not c then return rgbm(.85,.88,.9,.35) end
        local m=math.max(c[1],c[2],c[3],1e-3)
        local k=p.mirrorOut and 1/m or 1
        return rgbm(c[1]*k,c[2]*k,c[3]*k,1)
    end
    -- layer list, eye -> outside. kind 1 interface (to index n), 2 absorber (a = normal T), 3 coating (a = R in, b = R out)
    function M.layers(coat)
        local n=r[K..'PC_N'] or 1.586;local t=r[K..'PC_T'] or .98
        local p=coat and preset() or {}
        local tint=p.tint or {1,1,1}
        local L={{kind=1,n=n},{kind=2,a={t*tint[1],t*tint[2],t*tint[3]}}}
        if p.mirrorOut then L[#L+1]={kind=3,a=p.mirrorIn or {.04,.04,.04},b=p.mirrorOut,n=1}
        else L[#L+1]={kind=1,n=1} end
        return L
    end
    local function bind(values,prefix,L)
        for i=0,3 do
            local l=L[i+1] or {kind=0}
            values[prefix..i..'K']=l.kind
            values[prefix..i..'A']=vec3(l.a and l.a[1] or 0,l.a and l.a[2] or 0,l.a and l.a[3] or 0)
            values[prefix..i..'B']=vec3(l.b and l.b[1] or 0,l.b and l.b[2] or 0,l.b and l.b[3] or 0)
            values[prefix..i..'N']=l.n or 1
        end
    end
    -- CPU fold at normal incidence (UI readout only; the shader folds every angle)
    function M.normal(coat)
        local out={r1={},g={},t={}}
        for ch=1,3 do
            local acc,r1,n=nil,nil,1
            for _,l in ipairs(M.layers(coat)) do
                local f,b,tt
                if l.kind==1 or l.kind==3 then
                    local R=((n-l.n)/(n+l.n))^2
                    if l.kind==3 then f=math.max(l.a[ch],R);b=math.max(l.b[ch],R);tt=1-b else f=R;b=R;tt=1-R end
                    n=l.n
                else f=0;b=0;tt=l.a[ch] end
                if not acc then acc={f=f,b=b,t=tt};r1=f
                else local dd=1-acc.b*f;acc={f=acc.f+acc.t*acc.t*f/dd,b=b+tt*tt*acc.b/dd,t=acc.t*tt/dd} end
            end
            out.r1[ch]=r1;out.g[ch]=acc.f-r1;out.t[ch]=acc.t
        end
        return out
    end
    -- section 229: replaces GLASS_TRANSMISSION (trace passes: one crossing of the CLEAR visor, scalar, so a preset change
    -- never rebakes) and TINT_R/G/B (interior lighting: T(active) / T(clear) at normal incidence, RGB)
    function M.clearT()
        local t=M.normal(false).t;return (t[1]+t[2]+t[3])/3
    end
    function M.tintRatio()
        local a,c=M.normal(M.coated()).t,M.normal(false).t
        return rgb(a[1]/math.max(c[1],1e-3),a[2]/math.max(c[2],1e-3),a[3]/math.max(c[3],1e-3))
    end
    local function key()
        local p=preset();local parts={M.presetIndex(),r[K..'PC_N'] or 1.586,r[K..'PC_T'] or .98}
        for _,v in ipairs({p.tint,p.mirrorOut,p.mirrorIn}) do
            if v then for i=1,3 do parts[#parts+1]=string.format('%.4f',v[i]) end else parts[#parts+1]='-' end
        end
        return table.concat(parts,',')
    end
    -- LUT canvas (16 x 8): rebuilt only when the stack changes
    function M.update()
        local k=key()
        if M.lut and M.lutKey==k then return true end
        M.lut=M.lut or ui.ExtraCanvas(vec2(16,8),1,render.AntialiasingMode.None,render.TextureFormat.R16G16B16A16.Float)
        M.params=M.params or {async=true,blendMode=render.BlendMode.Opaque,textures={},values={},shader=d.shader('visorStackLut')}
        bind(M.params.values,'gA',M.layers(true));bind(M.params.values,'gB',M.layers(false))
        if M.lut:updateWithShader(M.params)==false then return false end
        M.lutKey=k;return true
    end
    function M.dispose() if M.lut then M.lut:dispose();M.lut=nil;M.lutKey=nil end end
    function M.ui()
        local changed=false
        ui.separator();ui.text("R-2' visor stack (reflection / double image / transmission; TRAIL_REVIEW3 section 226)")
        for i,p in ipairs(M.PRESETS) do
            if i>1 then ui.sameLine() end
            if ui.radioButton(p.name,M.presetIndex()==i) then r[K..'PRESET']=i;changed=true end
        end
        local function slider(label,key,lo,hi,fmt,def)
            local v,e=ui.slider(label,r[K..key] or def,lo,hi,fmt);if e then r[K..key]=v;changed=true end
        end
        slider('  PC refractive index','PC_N',1.3,1.8,'%.3f',1.586)
        slider('  PC body transmittance (normal, whole thickness)','PC_T',.5,1,'%.3f',.98)
        if M.PRESETS[M.presetIndex()].user then
            slider('  tint R','TINT_R',0,1,'%.2f',.5);slider('  tint G','TINT_G',0,1,'%.2f',.5);slider('  tint B','TINT_B',0,1,'%.2f',.5)
            local on=(r[K..'MIRROR'] or 0)>0
            if ui.checkbox('  mirror coating',on) then r[K..'MIRROR']=on and 0 or 1;changed=true end
            if on then
                slider('  mirror R (outside)','MIRROR_R',0,.8,'%.2f',.2);slider('  mirror G (outside)','MIRROR_G',0,.8,'%.2f',.2)
                slider('  mirror B (outside)','MIRROR_B',0,.8,'%.2f',.2);slider('  mirror reflectance from inside','MIRROR_IN',0,.5,'%.3f',.06)
            end
        end
        local on=r[K..'TRANSMIT']~=false
        if ui.checkbox('  darken the transmitted scene by T(coat) / T(clear) (coat on only)',on) then r[K..'TRANSMIT']=not on;changed=true end
        local s=M.normal(M.coated())
        ui.text(string.format('  normal incidence: R1 %.3f %.3f %.3f | G %.3f %.3f %.3f | T %.3f %.3f %.3f',
            s.r1[1],s.r1[2],s.r1[3],s.g[1],s.g[2],s.g[3],s.t[1],s.t[2],s.t[3]))
        return changed
    end
    return M
end
