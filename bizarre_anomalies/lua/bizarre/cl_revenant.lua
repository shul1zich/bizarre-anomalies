local S,R=BZ.Schultz,BZ.Revenant
local C=R.C
local id='BZ.Revenant'
local state,assist
local function stop()
    assist=nil
    hook.Remove('CreateMove',id)
end
local wheel=S.NewWheel(id..'.Wheel','bz_rev_cycle',stop,function()
    local p=LocalPlayer()
    return BZ.Body(p)~=p
end)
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

include('bizarre/revenant/cl_hud.lua')
include('bizarre/revenant/cl_visions.lua')
local function hud() R.HUD(state) end
net.Receive('bz_rev_cut',function()
    local a=net.ReadAngle()
    if state and not state.dead then LocalPlayer():SetEyeAngles(a) end
end)
local function aspect()
    if not state then return end
    net.Start('bz_rev_aspect')
    net.WriteUInt(math.min(1023,math.Round(ScrW()/math.max(1,ScrH())*100)),10)
    net.SendToServer()
end
function R.Reset()
    state=nil
    stop()
    wheel(false)
    for event in pairs({HG_MovementCalc_2=true,HUDPaint=true,radialOptions=true,OnScreenSizeChanged=true,OnReloaded=true,PreCleanupMap=true}) do hook.Remove(event,id) end
end
net.Receive('bz_rev_state',function()
    if not net.ReadBool() then return R.Reset() end
    local s={choice=net.ReadUInt(4),quick=net.ReadBool(),ends=net.ReadFloat(),mask=net.ReadUInt(5),drum={}}
    s.cd={}
    for i=2,#C.order do s.cd[C.order[i]]=net.ReadFloat() end
    s.cloneEnd=net.ReadFloat()
    s.lockEnd=net.ReadFloat()
    s.shot=net.ReadUInt(3)
    s.serial=net.ReadUInt(8)
    local turns=state and (s.serial-state.serial)%256 or 0
    s.turns=turns>0 and math.min(5,turns) or state and state.turns or 0
    s.spin=turns>0 and CurTime() or state and state.spin or -1
    s.slide=state and state.choice~=s.choice and CurTime() or state and state.slide or -1
    for i=1,5 do s.drum[i]=net.ReadInt(3) end
    s.dead=s.ends>0
    local first=not state
    if first then
        hook.Add('OnScreenSizeChanged',id,aspect)
        hook.Add('HUDPaint',id,hud)
        hook.Add('HG_MovementCalc_2',id,R.GroundSpeed)
        hook.Add('radialOptions',id,option)
        hook.Add('OnReloaded',id,R.Reset)
        hook.Add('PreCleanupMap',id,R.Reset)
    end
    state=s
    if first then aspect() end
    wheel(not s.dead)
end)
