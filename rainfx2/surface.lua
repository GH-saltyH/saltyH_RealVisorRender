-- Static KN5 geometry contract for RainFX2 (ctx.surface): :validate() checks that the baked surface maps in
-- texture/RAIN_GEOMETRY match the loaded KN5 and the boundary mask; .root is that folder (du / dv for the passes).
-- LEGACY-3 (TRAIL_REVIEW3 section 265c): was rain_surface.lua; the v1 sampling / atlas helpers and the metric
-- shader went with v1.
return function(folder,runtime)
    local st={root=folder..'/texture/RAIN_GEOMETRY/',ready=false}
    local function line(file) return (file:read('*l') or ''):gsub('\r$','') end
    function st:validate()
        if self.model==runtime.MODEL_PATH then return self.ready end
        self.model=runtime.MODEL_PATH;self.ready=false;self.status='Checking RainFX KN5/mask hashes'
        local f=io.open(self.root..'surface.verify','rb')
        if not f then self.status='Missing RainFX geometry bake';return false end
        local modelHash=line(f);local maskHash=line(f);local version=line(f);f:close()
        if version~='rain-surface-v2' then self.status='RainFX step limits missing: rebuild geometry';return false end
        for _,name in ipairs({'du.dds','dv.dds','position.dds','surface_bounds.lua','spawn_sites.dds'}) do
            local asset=io.open(self.root..name,'rb')
            if not asset then self.status='Missing RainFX bake: '..name;return false end
            asset:close()
        end
        local function stamps(path,expected,mask)
            local asset=io.open(path,'rb');if not asset then return false end
            local model,alpha=line(asset),line(asset);asset:close()
            return model==expected and (not mask or alpha==mask)
        end
        if not stamps(folder..'/texture/GLASS/FX/atlas.verify',modelHash)
            or not stamps(self.root..'spawn.verify',modelHash,maskHash) then
            self.status='FX atlas or physical birth sites stale: finish KN5 rebuild';return false
        end
        local current=self.model;local modelOK,maskOK=false,false
        local function done()
            if self.model==current then
                self.ready=modelOK and maskOK
                if self.ready then self.status='RainFX KN5 and alpha boundary verified' end
            end
        end
        io.checksumSHA256(folder..'/'..current,function(err,hash)
            if self.model~=current then return end
            modelOK=not err and hash==modelHash;done()
            if not self.ready then self.status=modelOK and 'Waiting for RainFX mask verification' or 'RainFX KN5 changed: rebuild geometry' end
        end)
        io.checksumSHA256(folder..'/texture/RAINFX_ObjNormal_BoundaryMask.dds',function(err,hash)
            if self.model~=current then return end
            maskOK=not err and hash==maskHash;done()
            if not maskOK then self.status='RainFX boundary mask changed: rebuild geometry' end
            if self.ready then self.status='RainFX KN5 and alpha boundary verified' end
        end)
        return self.ready
    end
    return st
end
