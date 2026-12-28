local A=BZ.Axis
local materials={}
local function stepPath(tr,foot)
    local id=tr.SurfaceProps
    local pair=id and materials[id]
    if id and not pair then
        local data=util.GetSurfaceData(id)
        pair={}
        if data then
            for i=0,1 do
                local script=i==0 and data.stepLeftSound or data.stepRightSound
                if script and script~='' then
                    local props=sound.GetProperties(script)
                    pair[i]=props and props.sound or string.find(script,'/',1,true) and script
                end
            end
        end
        materials[id]=pair
    end
    local path=pair and pair[foot]
    if type(path)=='table' then path=#path>0 and path[math.random(#path)] end
    if path and path~='' then return (path:gsub('^[*#@><^]+','')) end
    local mat=tr.MatType
    local fallback=mat==MAT_METAL and 'metal' or mat==MAT_WOOD and 'wood'
        or mat==MAT_GRATE and 'metalgrate' or mat==MAT_DIRT and 'dirt'
        or mat==MAT_GLASS and 'glass' or mat==MAT_SAND and 'sand' or 'concrete'
    return 'player/footsteps/'..fallback..math.random(4)..'.wav'
end

-- Move bypasses Source's step scheduler. Feed actual contacts back into
-- Z-City, which owns material overrides, stealth, armour and leg pain.
function A.Step(s,mv,dt)
    local p=s.p
    if not s.floor or s.paused or IsValid(p.FakeRagdoll) or s.turn and (s.turn.free or s.turn.catch or s.turn.hold) then
        s.stride=nil
        return
    end
    local n=A.Up(s,CurTime())
    local v=A.Plane(mv:GetVelocity(),n)
    local speed=v:Length()
    if speed<8 then s.stride=nil; return end
    local gait=A.Gait(s,speed,s.duck,mv)
    local length=s.duck and 43 or gait=='run' and 105 or 70
    if s.stride and s.stepLength~=length then s.stride=s.stride*length/(s.stepLength or length) end
    s.stepLength=length
    s.stride=(s.stride or length*.55)+A.StrideSpeed(s,v,n,speed)*dt
    if s.stride<length or (p.lastStepTime or 0)>CurTime() then return end
    local pos=mv:GetOrigin()
    local tr=util.TraceLine({start=pos+n*5,endpos=pos-n*7,filter=p,mask=MASK_PLAYERSOLID})
    if not tr.Hit or tr.StartSolid or tr.HitNormal:Dot(n)<.65 then return end
    s.stride=0; s.foot=s.foot==0 and 1 or 0
    s.steps=(s.steps or 0)+1
    s.surface=tr.SurfaceProps
    local rf=RecipientFilter()
    rf:AddPAS(tr.HitPos); rf:AddPlayer(p)
    hook.Run('PlayerFootstep',p,tr.HitPos,s.foot,stepPath(tr,s.foot),math.Clamp(speed/270,.24,1),rf)
end
