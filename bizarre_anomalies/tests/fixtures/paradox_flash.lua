-- Load a local Z-City checkout at test time. Exercise inherited Arm/Think,
-- M84:Explode and its net receiver. No vendor code is shipped with BZR.
return function(root,viewer,check,zarya)
    local function read(name)
        local f=assert(io.open(root..'/lua/entities/ent_hg_grenade'..name))
        local text=f:read('*a'):gsub('\r',''); f:close()
        return text
    end
    local noop=function() end
    local clock,ring,packets,spoons,impact=0,0,0,0,0
    local pos,receive
    local target={valid=true,IsPlayer=function() return true end,Alive=function() return true end,
        GetPos=function() return viewer:GetPos() end,GetShootPos=function() return viewer:EyePos() end,
        AddTinnitus=function() ring=ring+1 end}
    target.organism={owner=target}
    local env=setmetatable({ENT={},Color=noop,AddCSLuaFile=noop,include=noop,
        lply=target,CurTime=function() return clock end,EmitSound=noop,hook={Add=noop},
        hg={EmitAISound=noop,ExplosionDisorientation=function() impact=impact+1 end,
            RunZManipAnim=noop,isVisible=function() return true end,ExplosionTrace=function() return {Hit=false} end,
            flashes={}},
        net={Start=function(k) assert(k=='flashbang') end,Receive=function(k,f) assert(k=='flashbang'); receive=f end,
            WriteVector=function(v) pos=v end,ReadVector=function() return pos end,
            Send=function(p) assert(p==target); packets=packets+1; receive() end},
        EffectData=function() return {SetOrigin=noop,SetNormal=noop,SetScale=noop} end,
        util={AddNetworkString=noop,Effect=noop},timer={Simple=noop},
        render={GetViewSetup=function()
            return {origin=target:GetShootPos(),angles={Forward=function() return (pos-target:GetShootPos()):GetNormalized() end}}
        end},
        ents={Create=function(k)
            assert(k=='ent_hg_spoon'); spoons=spoons+1
            return {SetModel=noop,SetPos=noop,SetAngles=noop,SetCollisionGroup=noop,Spawn=noop,EmitSound=noop}
        end,FindInSphere=function() return {target} end}
    },{__index=_G})
    local function run(code)
        code=code:gsub('//','--'):gsub('!=','~='):gsub('!','not ')
        -- GLua's two continue statements are inside the same player loop.
        code=code:gsub('continue end','goto skip end'):gsub('(ipairs%(ents.FindInSphere.- do)','%1 do')
            :gsub('    end\n\n    self:Remove%(%)','    end ::skip:: end\n\n    self:Remove()')
        assert(load(code,'@zcity_m84','t',env))()
    end
    local client=assert(io.open(root..'/lua/homigrad/cl_utility.lua'))
    local utility=client:read('*a'):gsub('\r',''); client:close()
    run(assert(utility:match('(function hg%.AddFlash%b().-\n\tend)')))
    run(read('/shared.lua'))
    local base=read('/init.lua')
    run(assert(base:match('function ENT:Think%(%)(.+)%s*local vecCone')):gsub('^','function ENT:Think()'))
    run(read('_flashbang/shared.lua'))
    run(read('_flashbang/init.lua'))
    run(read('_flashbang/cl_init.lua'))
    local expected=zarya and 'ent_hg_grenade_zarya' or 'ent_hg_grenade_flashbang'
    if zarya then
        local f=assert(io.open(zarya..'/entities/ent_hg_grenade_zarya.lua'))
        local text=f:read('*a'); f:close()
        run(text:sub((text:find('ENT.Base',1,true))))
        assert(env.ENT.Base=='ent_hg_grenade_flashbang')
    end
    local create,projectile=ents.Create
    ents.Create=function(class)
        local e=create(class)
        if class==expected then
            projectile=e
            for k,v in pairs(env.ENT) do e[k]=v end
            e.PoopBomb=function() return true end -- hostile native roll, must be armed by carrier
            e.NextThink=noop; e.GetAngles=function() return Angle() end
            e.Arm=function(self,t)
                self.armed=(self.armed or 0)+1
                self.CreateTime=t+self.timeToBoom-.48
                env.ENT.Arm(self,t)
            end
        end
        return e
    end
    return function(t)
        ents.Create=create
        local e=assert(projectile)
        check(e.class==expected and e.timeToBoom==(zarya and 4 or 2.5) and spoons==1,'native arm once '..expected)
        e.pos.ToScreen=function() return {x=512,y=384} end
        clock=t+.47; e:Think()
        check(e.valid and packets==0,'native fuse still live')
        clock=t+.49; e:Think()
        check(not e.valid and packets==1 and ring==1 and #env.hg.flashes==1 and env.hg.flashes[1].size>0 and impact==1,expected..' native packet, flash list entry, disorientation and removal')
    end
end
