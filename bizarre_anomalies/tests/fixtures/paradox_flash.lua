-- Load a local Z-City checkout at test time. Exercise inherited Arm/Think,
-- M84:Explode and its net receiver. No vendor code is shipped with BZR.
return function(root,objects,viewer,check)
    local function read(name)
        local f=assert(io.open(root..'/lua/entities/ent_hg_grenade'..name))
        local text=f:read('*a'):gsub('\r',''); f:close()
        return text
    end
    local noop=function() end
    local clock,flashes,ring,packets,spoons,impact=0,0,0,0,0,0
    local pos,receive
    local target={valid=true,IsPlayer=function() return true end,Alive=function() return true end,
        GetPos=function() return viewer:GetPos() end,GetShootPos=function() return viewer:EyePos() end,
        AddTinnitus=function() ring=ring+1 end}
    target.organism={owner=target}
    local env=setmetatable({ENT={},Color=noop,AddCSLuaFile=noop,include=noop,
        lply=target,CurTime=function() return clock end,EmitSound=noop,hook={Add=noop},
        hg={EmitAISound=noop,ExplosionDisorientation=function() impact=impact+1 end,
            RunZManipAnim=noop,isVisible=function() return true end,ExplosionTrace=function() return {Hit=false} end,
            AddFlash=function() flashes=flashes+1 end},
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
    run(read('/shared.lua'))
    local base=read('/init.lua')
    run(assert(base:match('function ENT:Think%(%)(.+)%s*local vecCone')):gsub('^','function ENT:Think()'))
    run(read('_flashbang/shared.lua'))
    run(read('_flashbang/init.lua'))
    run(read('_flashbang/cl_init.lua'))
    local create=ents.Create
    ents.Create=function(class)
        local e=create(class)
        if class=='ent_hg_grenade_flashbang' then
            for k,v in pairs(env.ENT) do e[k]=v end
            e.PoopBomb=function() return false end -- deterministic non-dud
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
        local e=objects[#objects]
        check(e.class=='ent_hg_grenade_flashbang' and e.timeToBoom==2.5 and spoons==1,'native M84 armed once')
        clock=t+.47; e:Think()
        check(e.valid and packets==0,'native fuse still live')
        clock=t+.49; e:Think()
        check(not e.valid and packets==1 and ring==1 and flashes==1 and impact==1,'M84 native flashbang packet, client effects, disorientation and removal')
    end
end
