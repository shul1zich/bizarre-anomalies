local T=BZ.TimeStop
include('bizarre/timestop/cl_clock.lua')
include('bizarre/timestop/cl_wave.lua')
local id='BZ.TS'
local key=CreateClientConVar('bz_ts_key','0',true,false,'TIME STOP key code. 0 = free H / N / G / B')
local function button()
    if key:GetInt()>0 then return key:GetInt() end
    for _,k in ipairs({KEY_H,KEY_N,KEY_G,KEY_B}) do
        if not input.LookupKeyBinding or (input.LookupKeyBinding(k) or '')=='' then return k end
    end
    return KEY_NONE
end
local s,q
local sounds={}
local function stop(k)
    if sounds[k] then sounds[k]:Stop(); sounds[k]=nil end
end
local function play(k,v)
    stop(k)
    local snd=CreateSound(LocalPlayer(),'bizarre_anomalies/timestop/'..T.C.cues[k]..'.wav')
    if not snd then return end
    sounds[k]=snd
    snd:SetSoundLevel(0)
    snd:PlayEx(v or .5,100)
end
local mats,fonts,colors={},{},{}
local function tint(hex)
    if not colors[hex] then colors[hex]=Color(tonumber(hex:sub(1,2),16),tonumber(hex:sub(3,4),16),tonumber(hex:sub(5,6),16)) end
    return colors[hex]
end
local x,y,scale
local function coords()
    scale=math.min(ScrW()/1060,math.Clamp(ScrH()/1550,.52,1.08))
    x=ScrW()-scale*478
    y=ScrH()*.72
end
local api={}
function api.image(name,u,v,w,h,ang,c,alpha)
    if not mats[name] then mats[name]=Material('bizarre_anomalies/timestop/'..name..'.png','smooth mips') end
    surface.SetMaterial(mats[name])
    local col=tint(c)
    surface.SetDrawColor(col.r,col.g,col.b,alpha)
    surface.DrawTexturedRectRotated(x+u*scale,y+v*scale,w*scale,h*scale,-ang)
end
function api.text(text,u,v,size,c)
    local pixels=math.max(11,math.floor(size*scale+.5))
    if not fonts[pixels] then
        local name='BZ.TS.'..pixels
        surface.CreateFont(name,{font='Roboto',size=pixels,weight=700,extended=true})
        fonts[pixels]=name
    end
    draw.SimpleText(text,fonts[pixels],x+u*scale,y+v*scale,tint(c),TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
end
function api.bar(u,v,w,h,c)
    surface.SetDrawColor(tint(c)); surface.DrawRect(x+u*scale,y+v*scale,w*scale,h*scale)
end
local function hud()
    coords()
    s.q=q and not q.release and (not q.prep or q.owner==LocalPlayer():EntIndex()) and q or nil
    T.Dial(api,s,CurTime(),GetConVar('gmod_language'):GetString())
end
local function inputTick()
    local b=button()
    local down=b~=KEY_NONE and input.IsKeyDown(b)
    if b~=s.b then s.b=b; s.key=b==KEY_NONE and '—' or string.upper(input.GetKeyName(b) or '?'):sub(1,3) end
    if down and not s.down and not gui.IsGameUIVisible() and not vgui.CursorVisible() and not LocalPlayer():IsTyping() then
        net.Start('bz_ts_press'); net.SendToServer()
    end
    s.down=down
end
concommand.Add('bz_ts_use',function()
    if s then net.Start('bz_ts_press'); net.SendToServer() end
end)
local function clearOwner()
    hook.Remove('HUDPaint',id)
    hook.Remove('Think',id..'.Input')
    s=nil
    stop('level')
end
net.Receive('bz_ts_state',function()
    if not net.ReadBool() then clearOwner(); return end
    if not s then
        s={down=input.IsKeyDown(button())}
        hook.Add('HUDPaint',id,hud)
        hook.Add('Think',id..'.Input',inputTick)
    end
    local points=net.ReadFloat()
    if s.score and T.Level(points)>T.Level(s.score) then s.raised=CurTime(); play('level',.47) end
    s.score,s.ready,s.failed=points,net.ReadFloat(),net.ReadFloat()
end)

local function locked(p)
    return q and not q.prep and not q.release and IsValid(p) and p:Alive() and (q.mobile[p:EntIndex()] or 0)<=CurTime()
end
local function unbind()
    for _,name in ipairs({'RenderScreenspaceEffects','PostDrawTranslucentRenderables','EntityEmitSound','CreateMove',
        'InputMouseApply','Move','EntityFireBullets','UpdateAnimation','Think'}) do hook.Remove(name,id) end
end
local function release()
    if not q then return end
    T.Safe(T.EndPose,q)
    if q.held then
        q.held=false
        T.Safe(T.ReleaseBullets,q,CurTime())
        for w,state in pairs(q.weapons) do T.Safe(T.ReleaseWeapon,w,state) end
        for phys,data in pairs(q.shells) do T.Safe(T.Unpin,phys,data) end
        for p,rate in pairs(q.animated) do
            if IsValid(p) and p:GetPlaybackRate()==0 then p:SetPlaybackRate(rate) end
        end
        if IsValid(q.vm) and q.vm:GetPlaybackRate()==0 then q.vm:SetPlaybackRate(q.rate) end
    end
    stop('wind'); stop('stop'); stop('warning')
end
function T.Reset()
    unbind(); release(); clearOwner()
    for k in pairs(sounds) do stop(k) end
    q=nil
end
local function finish()
    release()
    unbind(); q=nil
end
local function update()
    local t=CurTime()
    if q.release then
        if t>=q.release+.53 then finish() end
        return
    end
    if t>q.ends+.35 then finish(); return end -- lost end or Lua hot reload
    if q.prep then T.Pose(q,t); return end
    if not q.warned and q.ends-t<=1 and q.ends>t then
        q.warned=true
        if sounds.wind then sounds.wind:FadeOut(.16) end
        play('warning',.67)
    end
    local lp=LocalPlayer()
    if locked(lp) then
        q.view=q.view or lp:EyeAngles()
        local w=lp:GetActiveWeapon()
        T.HoldWeapon(q,w)
        local state=q.weapons[w]
        if state and state.fields.animtime and (w.animtime==state.fields.animtime or w.animtime==state.shifted) then
            state.shifted=state.fields.animtime+t-state.since; w.animtime=state.shifted
        end
        if not q.vm then
            local vm=lp:GetViewModel()
            if IsValid(vm) then q.vm=vm; q.rate=vm:GetPlaybackRate(); vm:SetPlaybackRate(0) end
        end
    end
    -- hg_shelles is the actual Z-City client registry for brass and magazines.
    if hg_shelles then
        if q.registry~=hg_shelles or q.index>#hg_shelles then q.registry=hg_shelles; q.index=0 end
        for i=q.index+1,#hg_shelles do
            local ent=hg_shelles[i]
            if IsValid(ent) then T.Pin(ent:GetPhysicsObject(),q.shells) end
        end
        q.index=#hg_shelles
    end
end
local function bind()
    hook.Add('Think',id,function() if not T.Safe(update) then finish() end end)
    hook.Add('RenderScreenspaceEffects',id,function() T.Grade(q,CurTime()) end)
    hook.Add('PostDrawTranslucentRenderables',id,function(depth,sky)
        if not depth and not sky and not q.release then T.Scene(q,CurTime()) end
    end)
    if q.prep then return end
    q.held=true
    T.HoldBullets(q)
    hook.Add('CreateMove',id,function(cmd) if locked(LocalPlayer()) then T.LockCommand(cmd,q.view) end end)
    hook.Add('InputMouseApply',id,function() if locked(LocalPlayer()) then return true end end)
    hook.Add('Move',id,function(p,mv) if locked(p) then mv:SetVelocity(vector_origin); return true end end)
    hook.Add('UpdateAnimation',id,function(p)
        if locked(p) then
            q.animated[p]=q.animated[p] or p:GetPlaybackRate()
            p:SetPlaybackRate(0)
            return true
        end
    end)
    hook.Add('EntityFireBullets',id,function() if q.held then return false end end)
    hook.Add('EntityEmitSound',id,function(data)
        local e=data.Entity
        if not q.held or not IsValid(e) or e:IsWorld() or (data.SoundName or ''):find('bizarre_anomalies/timestop/',1,true) then return end
        if e:IsWeapon() then e=e:GetOwner() end
        if IsValid(e) and ((e:IsPlayer() and locked(e)) or e:IsNPC() or e:IsRagdoll() or e:GetMoveType()==MOVETYPE_VPHYSICS) then return false end
    end)
end
net.Receive('bz_ts_phase',function()
    local stage=net.ReadUInt(2)
    if stage==3 then finish(); play('fail',.52); return end
    if stage==0 then
        if not q or q.release then return end
        release()
        q.release=CurTime()
        play('resume',.56)
        return
    end
    local prior=q
    if prior then
        if prior.prep and stage==2 then unbind(); T.EndPose(prior) else finish() end
    end
    q={prep=stage==1,owner=net.ReadUInt(16),start=net.ReadFloat(),ends=net.ReadFloat(),
        center=net.ReadVector(),traces={},mobile={},shells={},index=0,weapons={},animated={}}
    if q.prep then play('wind',.53)
    else
        local i=net.ReadUInt(16)
        while i~=0 do q.mobile[i]=net.ReadFloat(); i=net.ReadUInt(16) end
        q.free=q.mobile[LocalPlayer():EntIndex()] or q.start
        if CurTime()-q.start<.35 then play('stop',.61) end
    end
    if not T.Safe(bind) then finish() end
end)
net.Receive('bz_ts_lock',function()
    local i=net.ReadUInt(16)
    if q then q.mobile[i]=nil; if i==LocalPlayer():EntIndex() then q.free=q.start end end
end)
net.Receive('bz_ts_trace',function()
    if q and q.held and #q.traces<256 then q.traces[#q.traces+1]={p=net.ReadVector(),v=net.ReadNormal()} end
end)
for _,event in ipairs({'ShutDown','PreCleanupMap','OnReloaded'}) do hook.Add(event,id,T.Reset) end
