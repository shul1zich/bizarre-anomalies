-- HG/WFA derive both the rendered weapon and the ballistic muzzle from
-- WorldModel_Transform -> PosAngChanges. Change that one frame, never
-- bullet.Dir, GetTrace, the player's metatable or a stored SWEP base.
local A=BZ.Axis
local links=setmetatable({},{__mode='k'})

local function release(link)
    local w=link.weapon
    link.state.gunLink=nil
    link.state=nil
    links[w]=nil
    if IsValid(w) and w.PosAngChanges==link.pose then
        w.PosAngChanges=link.prior
        w.cache_trace=nil
    end
end

function A.ReleaseGun(s)
    if s.gunLink then release(s.gunLink) end
end

local function pose(link,w,p,pos,ang,plain,...)
    local s=link.state
    if not s or s.p~=p or A.Active(p)~=s or p.suiciding or w:GetOwner()~=p then
        return link.native(w,p,pos,ang,plain,...)
    end
    local n=A.WeaponUp(s,CurTime())
    if n.z>.99999 then return link.native(w,p,pos,ang,plain,...) end

    -- These are the HG reference frame fields also used by CloseAnim.
    -- Do not use a previous frame when HG can't find the neck this tick.
    local at,facing=link.native(w,p,pos,ang,plain,...)
    local anchor,frame=w.fuckingfuckpos,w.fuckingfuckangle
    if not at or not facing or not anchor or not frame then return at,facing end

    -- The command already contains WORLD aim. Only its roll is lost on
    -- remote players. Apply HG's pitch relaxation about local right and
    -- keep the native hand-space animation, ADS, stance and recoil offsets.
    local eyes=p:EyeAngles()
    local f=eyes:Forward()
    if not plain and w.pitch and w.pitch~=0 then
        local pitch=math.asin(math.Clamp(f:Dot(n),-1,1))
        f=A.Rotate(f,A.Flat(f,n):Cross(n),-pitch*math.Clamp(w.pitch,0,1))
    end
    local aim=A.Look(f,n)
    local sway=w.prankang or angle_zero
    local roll=math.AngleDifference(frame.r,eyes.r+90)
    local _,basis=LocalToWorld(vector_origin,Angle(sway.p,sway.y,roll+90),vector_origin,aim)

    -- HG starts at eyeTrace.StartPos minus one unit of world-up in
    -- the unrolled aim frame. Recover that eye, preserving neck motion
    -- where valid. Discard a stale upright neck outside the rotated hull.
    local eye=p:GetPos()+n*(s.duck and s.lowEye.z or s.eye.z)
    local head=anchor+p:GetAimVector():Angle():Up()
    local offset=head-eye
    local blend=1-A.Smooth((offset:Length()-14)/20)
    local origin=eye+A.Limit(offset,16)*blend-aim:Up()
    local delta,angles=WorldToLocal(at,facing,anchor,frame)
    w.fuckingfuckpos,w.fuckingfuckangle=origin,basis
    return LocalToWorld(delta,angles,origin,basis)
end

-- Called from the existing command / remote pose passes for active
-- owners only. Switching weapons (including direct transfers) unlinks
-- the old instance. A subsequent third-party override wins on release.
function A.BindGun(s)
    local p=s.p
    local w=p.GetActiveWeapon and p:GetActiveWeapon()
    if s.gunLink then
        if s.gunLink.weapon==w and IsValid(w) then return end
        release(s.gunLink)
    end
    if not IsValid(w) or not w.ishgweapon or not w.PosAngChanges or w:GetOwner()~=p then return end
    if links[w] then release(links[w]) end
    local link={state=s,weapon=w,native=w.PosAngChanges,prior=w:GetTable().PosAngChanges}
    link.pose=function(...) return pose(link,...) end
    s.gunLink,links[w]=link,link
    w.PosAngChanges=link.pose
    w.cache_trace=nil
end
