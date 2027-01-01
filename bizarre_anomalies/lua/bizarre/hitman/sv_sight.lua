local H,S=BZ.Hitman,BZ.Schultz
local min,max,abs=math.min,math.max,math.abs
local points={'Head1','Spine2','Pelvis','L_UpperArm','R_UpperArm'}
local weight={.34,.4,.26,.09,.09}
local speeds={1/7,1/4.5,1/3,1/2.5}
-- Rank the four strongest signals. Adding a distant spectator must not
-- dilute a direct stare. Equal, unobstructed observers give the exact table.
function H.Rate(ranks)
    local total=0
    for i,v in ipairs(ranks) do total=total+v*(speeds[i]-(speeds[i-1] or 0)) end
    return total*100
end
local function rank(ranks,val)
    for i=1,4 do
        if not ranks[i] then ranks[i]=val; break end
        if val>ranks[i] then val,ranks[i]=ranks[i],val end
    end
end
local function eligible(q)
    if not IsValid(q) or not q:Alive() or q:IsBot() or q:GetObserverMode()~=OBS_MODE_NONE
        or q.BZPocket or q:GetNWBool('BZ.Hidden') then return false end
    local org=q.organism
    if org and (org.otrub or org.needotrub or org.alive==false or (org.consciousness or 1)<=.1
        or org.blindness==true or type(org.blindness)=='number' and math.Round(org.blindness)==0) then return false end
    return true
end
function H.Eligible(q) return eligible(q) end

-- Shared between owners for a single scan interval. hg.eye contains its
-- own hull trace so call it only AFTER the cheap distance and cone cull.
local function view(q,t)
    if not eligible(q) then return end
    local sample=H.sensors[q]
    local sight=sample and t<sample.expires and sample.sight or 1
    if sight<=0 then return end
    local v=H.views[q]
    if v and t-v.time<.074 then return v end
    local body=BZ.Body(q)
    local a=q:EyeAngles()
    local fov=q:GetFOV()
    local y=math.tan(math.rad(math.Clamp(fov>0 and fov or 90,10,140)*.5))*.75
    v={p=q,body=body,time=t,f=q:GetAimVector(),r=a:Right(),u=a:Up(),height=y,
        width=y*(sample and sample.aspect or 16/9),sight=sight,origin=S.Eyes(q)}
    H.views[q]=v
    return v
end
local function within(v,d,pad)
    local z=d:Dot(v.f)
    if z<=-pad then return false end
    return abs(d:Dot(v.r))<=z*v.width+pad and abs(d:Dot(v.u))<=z*v.height+pad
end
local function target(s)
    local body=BZ.Body(s.p)
    local pos=body:WorldSpaceCenter()
    local limbs={}
    for i,name in ipairs(points) do limbs[i]=S.BonePoint(body,name) end
    -- Models without ValveBiped bones still have an oriented local box.
    if not limbs[2] then limbs[2]=pos end
    return {body=body,pos=limbs[2],limbs=limbs}
end
local function aimed(v,p,near)
    if not near then return false end
    local w=S.Held(v.p)
    if S.Kind(w)~='gun' then return false end
    if w.GetTrace then
        if not v.aimChecked then
            v.aimChecked=true
            v.aimed=S.Muzzle(v.p,w)
        end
        return v.aimed==p
    end
    if not v.p:KeyDown(IN_ATTACK2) then return false end
    if not v.crosshair then
        v.crosshair=util.TraceLine({start=v.eye,endpos=v.eye+v.f*H.range,mask=MASK_SHOT,filter={v.p,v.body,w}})
    end
    return BZ.PlayerOfBody(v.crosshair.Entity)==p
end
local function measure(s,v,b,info)
    local delta=b.pos-v.origin
    local dist2=delta:LengthSqr()
    if dist2>H.range*H.range or not within(v,delta,45) then return 0,'hit.fov' end
    if not v.eye then
        local pos=hg.eye and hg.eye(v.p,1,v.body)
        v.eye=isvector(pos) and pos:DistToSqr(v.origin)<96^2 and pos or v.origin
    end
    local filter={v.p,v.body,s.p,b.body,v.p:GetActiveWeapon()}
    local rays={start=v.eye,mask=MASK_VISIBLE,filter=filter}
    local seen,nearest,mask=0,2,0
    for i=1,5 do
        if i==4 and seen>=.999 then break end
        local pt=b.limbs[i]
        if pt then
            local d=pt-v.eye
            local z=d:Dot(v.f)
            if z>0 then
                local edge=max(abs(d:Dot(v.r))/(z*v.width),abs(d:Dot(v.u))/(z*v.height))
                if edge<=1 then
                    rays.endpos=pt
                    local tr=util.TraceLine(rays)
                    if not tr.Hit and not tr.StartSolid and not tr.AllSolid then
                        nearest=min(nearest,edge)
                        seen=seen+weight[i]; mask=mask+2^(i-1)
                    end
                end
            end
        end
    end
    if info then
        info.mask=mask
        info.angle=math.deg(math.acos(math.Clamp(delta:GetNormalized():Dot(v.f),-1,1)))
    end
    if seen==0 then return 0,'hit.blocked' end
    local direct=aimed(v,s.p,nearest<.36)
    local peripheral=1-.75*H.Smooth((nearest-.19)/.81)
    local distance=1-.92*H.Smooth((math.sqrt(dist2)-550)/(H.range-550))
    return min(seen,1)*peripheral*distance*v.sight*(direct and 1.5 or 1),direct and 'hit.aim' or 'hit.visible'
end

function H.Scan(s,t,list)
    local ranks,count,main,best={},0,nil,0
    local details=H.debug and {} or nil
    local b
    local pending=false
    for _,q in ipairs(list) do
        if q~=s.p and IsValid(q) then
            local v=view(q,t)
            local info=details and {id=q:UserID()}
            local value,reason=0,'hit.blind'
            if v then
                b=b or target(s)
                value,reason=measure(s,v,b,info)
            end
            local a=s.contacts[q]
            if value>0 then
                pending=true
                if not a then a={since=t}; s.contacts[q]=a end
                if t-a.since+1e-6>=H.recognition then
                    rank(ranks,value)
                    count=count+1
                    if value>best then main,best=v,value end
                else reason='hit.recognizing' end
            else
                s.contacts[q]=nil
            end
            if info then info.value,info.reason=value,reason; details[#details+1]=info end
        end
    end
    -- Only a coarse relative sector leaves the server. No observer identity
    -- or stale direction through cover is sent to the HUD.
    local dir=0
    if main then
        dir=math.floor((math.AngleDifference((main.eye-b.pos):Angle().y,s.p:EyeAngles().y)+22.5)/45)%8
    end
    s.details=details
    s.count,s.dir=count,dir
    return H.Rate(ranks),pending
end
function H.Advance(s,t,rate)
    local dt=math.min(.3,math.max(0,t-s.last))
    s.last=t
    if rate>0 then
        s.release=t+.5
        s.x=math.min(100,s.x+rate*dt)
    elseif t>s.release then
        s.x=math.max(0,s.x-30*math.min(dt,t-s.release))
    end
    return dt
end
