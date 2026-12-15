local S,R=BZ.Schultz,BZ.Revenant
local C=R.C
local id='BZ.Revenant'
local state,layout,assist
local function stop()
    assist=nil
    hook.Remove('CreateMove',id)
end
local wheel=S.NewWheel(id..'.Wheel','bz_rev_cycle',stop)
local function track(cmd)
    local p=LocalPlayer()
    local a=assist.target
    if CurTime()>=assist.ends or not IsValid(p) or not p:Alive() or BZ.Body(p)~=p
        or not IsValid(a) or not a:Alive() or S.Hidden(a) then return stop() end
    local body=BZ.Body(a)
    if not IsValid(body) or body:IsDormant() then return stop() end
    local i=body:LookupBone('ValveBiped.Bip01_Head1')
    local mat=i and body:GetBoneMatrix(i)
    if not mat then return stop() end
    local pos=mat:GetTranslation()
    local w=p:GetActiveWeapon()
    local filter={p,w}
    if IsValid(w) and IsValid(w.worldModel) then filter[#filter+1]=w.worldModel end
    local tr=util.TraceLine({start=p:EyePos(),endpos=pos,mask=MASK_SHOT,filter=filter})
    if tr.StartSolid or tr.Hit and tr.Entity~=body then return stop() end
    local aim=(pos-p:EyePos()):Angle()
    local v=cmd:GetViewAngles()
    local f=1-math.exp(-22*math.min(.05,FrameTime()))
    v.p=math.Clamp(v.p+math.AngleDifference(aim.p,v.p)*f,-89,89)
    v.y=math.NormalizeAngle(v.y+math.AngleDifference(aim.y,v.y)*f)
    cmd:SetViewAngles(v)
end
net.Receive('bz_rev_assist',function()
    stop()
    if not net.ReadBool() or not state or state.dead then return end
    local q,auto,ang,ends=net.ReadEntity(),net.ReadBool(),net.ReadAngle(),net.ReadFloat()
    local p=LocalPlayer()
    if not IsValid(p) or not p:Alive() then return end
    surface.PlaySound(S.C.triggerSound)
    p:SetEyeAngles(ang)
    if not auto and IsValid(q) and ends>CurTime() then
        assist={target=q,ends=ends}
        hook.Add('CreateMove',id,track)
    end
end)
local function option()
    if state and not state.dead and LocalPlayer():Alive() then
        hg.radialOptions[#hg.radialOptions+1]={function()
            if state and not state.dead then net.Start('bz_rev_return'); net.SendToServer() end
        end,'REINCARNATION — Перерождение'}
    end
end

-- A cut steel drum and a narrow, ruled funeral card. All polygons are
-- rebuilt only when the screen changes.
local function create()
    local w,h=ScrW(),ScrH()
    local k=math.min(w/1040,h/670,1.8)
    local l={w=w,h=h,k=k,x=w-431*k,y=h-197*k,disks={}}
    for name,size in pairs({title=22,action=21,small=14,clock=34}) do
        surface.CreateFont(id..name,{font=name=='title' and 'Georgia' or 'Roboto Condensed',
            size=math.max(9,math.Round(size*k)),weight=name=='small' and 600 or 900,antialias=true})
    end
    local function disk(x,y,r)
        local d={}
        for i=0,31 do
            local a=i*math.pi/16
            d[i+1]={x=l.x+(x+math.cos(a)*r)*k,y=l.y+(y+math.sin(a)*r)*k}
        end
        return d
    end
    l.outer=disk(72,79,64); l.inner=disk(72,79,61); l.hub=disk(72,79,9)
    for i=1,5 do
        local a=(i-1)*math.pi*.4-math.pi*.5
        local x,y=72+math.cos(a)*39,79+math.sin(a)*39
        l.disks[i]={disk(x,y,18),disk(x,y,15),disk(x,y,11),disk(x,y,4)}
    end
    layout=l
    return l
end
local ink,paper,wine,iron,ash=Color(10,9,10,240),Color(227,220,201),Color(146,41,49),Color(48,44,44),Color(158,147,135)
local function disk(poly,col)
    draw.NoTexture()
    surface.SetDrawColor(col)
    surface.DrawPoly(poly)
end
local function hud()
    local p=LocalPlayer()
    if not state or not IsValid(p) then return end
    local l=layout and layout.w==ScrW() and layout.h==ScrH() and layout or create()
    local k=l.k
    local function bar(x,y,w,h,col)
        surface.SetDrawColor(col)
        surface.DrawRect(l.x+x*k,l.y+y*k,w*k,math.max(1,h*k))
    end
    local function label(text,font,x,y,col,align)
        draw.SimpleText(text,id..font,l.x+x*k,l.y+y*k,col,align or TEXT_ALIGN_LEFT,TEXT_ALIGN_CENTER)
    end
    if state.dead then
        bar(0,49,406,67,ink); bar(0,49,5,67,wine)
        label('REINCARNATION','title',21,82,paper)
        label(('%.1f'):format(math.max(0,state.ends-CurTime())),'clock',383,82,paper,TEXT_ALIGN_RIGHT)
        bar(0,116,406*math.Clamp((state.ends-CurTime())/C.respawn,0,1),3,wine)
        return
    end
    if not p:Alive() then return end
    bar(0,0,406,156,ink); bar(0,0,406,4,wine); bar(149,16,1,125,iron)
    label('SCHULTZ II','title',163,27,paper)
    label('REVENANT','small',394,28,ash,TEXT_ALIGN_RIGHT)
    bar(163,46,231,1,ash)
    local key=C.order[state.choice]
    local rem=(state.cd[key] or 0)-CurTime()
    local status=key=='quick' and (state.quick and 'ACTIVE' or 'INACTIVE')
        or rem>0 and ('%.1f s'):format(rem) or key=='ricochet' and state.mask~=0 and 'CHARGED' or 'READY'
    local rag=BZ.Body(p)~=p
    if key=='quick' and rag then status='RAGDOLL LOCKED' end
    label(C.names[key],'action',163,68,paper)
    label(status,'small',163,94,ash)
    for i=1,3 do bar(328+(i-1)*23,92,19,4,i==state.choice and paper or iron) end
    bar(163,113,231,1,iron)
    label(rag and 'E ×2  ПРИМЕНИТЬ' or 'E  ПРИМЕНИТЬ','small',163,133,paper)
    label('ALT + ↕','small',394,133,ash,TEXT_ALIGN_RIGHT)
    disk(l.outer,ash); disk(l.inner,iron); disk(l.hub,ink)
    for i,d in ipairs(l.disks) do
        local live=state.drum[i]==1
        local marked=live and S.Charged(state.mask,i)
        disk(d[1],marked and wine or live and paper or ash)
        disk(d[2],live and paper or ink)
        if live or state.drum[i]==-1 then
            disk(d[3],marked and wine or live and ash or iron)
            disk(d[4],live and paper or ink)
        end
    end
end
local function aspect()
    if not state then return end
    net.Start('bz_rev_aspect')
    net.WriteUInt(math.min(1023,math.Round(ScrW()/math.max(1,ScrH())*100)),10)
    net.SendToServer()
end
function R.Reset()
    state=nil; layout=nil
    stop()
    wheel(false)
    for event in pairs({HUDPaint=true,radialOptions=true,OnScreenSizeChanged=true,OnReloaded=true,PreCleanupMap=true}) do hook.Remove(event,id) end
end
net.Receive('bz_rev_state',function()
    if not net.ReadBool() then return R.Reset() end
    local s={choice=net.ReadUInt(2),quick=net.ReadBool(),ends=net.ReadFloat(),mask=net.ReadUInt(5),drum={}}
    s.cd={pipe=net.ReadFloat(),ricochet=net.ReadFloat()}
    for i=1,5 do s.drum[i]=net.ReadInt(3) end
    s.dead=s.ends>0
    local first=not state
    if first then
        hook.Add('OnScreenSizeChanged',id,aspect)
        hook.Add('HUDPaint',id,hud)
        hook.Add('radialOptions',id,option)
        hook.Add('OnReloaded',id,R.Reset)
        hook.Add('PreCleanupMap',id,R.Reset)
    end
    state=s
    if first then aspect() end
    wheel(not s.dead)
end)
