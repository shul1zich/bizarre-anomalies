local R=BZ.Revenant
local C=R.C
local folder='bizarre_anomalies/mori/'
local art={}
local lettering=include('bizarre/revenant/cl_lettering.lua')
local function setting(name,value,description,lo,hi)
    return CreateClientConVar('bz_rev_hud_'..name,tostring(value),true,false,description,lo,hi)
end
local scale=setting('scale',1,BZ.L('settings.bz_rev_hud_scale'),.6,2)
local left=setting('x',.018,BZ.L('settings.bz_rev_hud_x'),0,1)
local center=setting('y',.62,BZ.L('settings.bz_rev_hud_y'),0,1)
local volume=setting('volume',.72,BZ.L('settings.bz_rev_hud_volume'),0,1)
local tracks={}
local audio={}
local fallback={select='buttons/lightswitch2.wav',latch='buttons/button17.wav',clock='buttons/button16.wav',
    ready='buttons/button15.wav',whisper=C.cues.whisper,judgement='ambient/levels/citadel/weapon_disintegrate2.wav'}
local function preload()
    if art.bezel then return end
    for _,name in ipairs(file.Find('materials/'..folder..'*.png','GAME')) do
        art[name:sub(1,-5)]=Material(folder..name,'smooth mips')
    end
    for _,key in ipairs({'select','latch','clock','ready','eye_open','eye_close','whisper','judgement'}) do
        local path='schultz/mori/'..key..'.wav'
        if file.Exists('sound/'..path,'GAME') then audio[key]=path
        elseif fallback[key] and file.Exists('sound/'..fallback[key],'GAME') then audio[key]=fallback[key] end
    end
end
local function tint(c,a)
    surface.SetDrawColor(math.floor(c/65536),math.floor(c/256)%256,c%256,math.floor(a*255+.5))
end
local captions={
    s='mori.seconds',HP='mori.health',
    ['READY']='mori.ready',
    ['ACTIVE']='mori.active',
    ['CHARGED']='mori.charged',
    ['EMPTY']='mori.empty',
    ['FULL DRUM REQUIRED']='mori.drum',
    ['RAGDOLL LOCKED']='mori.rag',
    ['SILENCED']='mori.silenced',
    ['NO TARGET']='mori.target',
    ['COOLDOWN']='mori.cd',
    ['RELOADING']='mori.reload',
    ['DEATH HAS NO CLAIM ON ME']='mori.death',
    ['ACQUIRING']='mori.acquire',
    ['HUNTING']='mori.hunt',
    ['DRAGGING']='mori.drag',
    ['RETURNING']='mori.return',
}
local api={}
local fontSizes={}
function api.caption(id,x,y,h,c,a,limit)
    local key=captions[id]
    if not key or BZ.Language()=='en' then return false end
    local text=BZ.L(key)
    local size=math.Clamp(math.floor(h*1.35+.5),9,42)
    local name=fontSizes[size]
    if not name then
        name='BZ.Mori.Caption.'..size
        surface.CreateFont(name,{font='Roboto',size=size,weight=800,extended=true,antialias=true})
        fontSizes[size]=name
    end
    local color=Color(math.floor(c/65536),math.floor(c/256)%256,c%256,math.floor(a*255+.5))
    BZ.DrawLabel(limit,text,name,x,y,color,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER,1,Color(15,9,10,180*a))
    return true
end
function api.sprite(name,x,y,w,h,ang,c,a)
    if not art[name] then return end
    tint(c,a)
    surface.SetMaterial(art[name])
    surface.DrawTexturedRectRotated(x,y,w,h,-ang)
end
function api.rect(x,y,w,h,c,a)
    tint(c,a)
    surface.DrawRect(x,y,w,h)
end
function api.type(u,v,sw,sh,x,y,w,h,c,a)
    if not art.lettering then return end
    tint(c,a)
    surface.SetMaterial(art.lettering)
    surface.DrawTexturedRectUV(x,y,w,h,u/2048,v/1024,(u+sw)/2048,(v+sh)/1024)
end
function api.sound(name,gain)
    if not audio[name] or volume:GetFloat()<=0 then return end
    local ch=tracks[name]
    if not ch then
        ch=CreateSound(LocalPlayer(),audio[name])
        if not ch then return end
        ch:SetSoundLevel(0)
        tracks[name]=ch
    end
    ch:Stop()
    ch:PlayEx(gain*volume:GetFloat(),100)
end
local renderer=include('bizarre/revenant/cl_mori.lua')(api,C,lettering,R.cue)
function R.HUDState(s,event,shift)
    preload()
    renderer.push(CurTime(),s,event,shift)
end
function R.HUDMarks(n,pulse) renderer.seals(CurTime(),n,pulse) end
function R.HUDThreat() renderer.threat(CurTime()) end
function R.HUDClear()
    renderer.reset()
    for id,ch in pairs(tracks) do ch:Stop(); tracks[id]=nil end
end
-- hgwep reload broadcasts LastReload and the adjusted duration. Mirror
-- Step_Reload's clock, including its rounding, if a frame skips event .38.
-- Only the private server InsertAmmo packet can seat live cartridges.
local function stage(w,t)
    if not IsValid(w) or w:GetClass()~=C.class or not w.reload then return end
    local span=w.StaminaReloadTime
    if not span or span<=0 then return end
    local part=math.Round(1.15-(w.reload-.05-t)/span,2)
    if w.FakeEventPlayed and w.FakeReloadEvents and w.FakeEventPlayed==w.FakeReloadEvents[.38] then
        part=math.max(part,.38)
    end
    return part,w.LastReload
end
-- zChat keeps its panel alive after closing. The newest line has the
-- longest fade, so one entry suffices even for a full chat history.
local function chatTop()
    local panel=hg and hg.chat
    if not IsValid(panel) or not panel.GetPos then return end
    local recent=panel.entries and panel.entries[#panel.entries]
    if panel.bActive or IsValid(recent) and (recent.alpha or 0)+(panel.realAlpha or 255)>263 then
        local x,y=panel:GetPos()
        return y,x,x+panel:GetWide()
    end
end
function R.HUD(s)
    local p=LocalPlayer()
    if not s or not IsValid(p) or not s.dead and not p:Alive() then return end
    local t=CurTime()
    local prone=BZ.Body(p)~=p
    local w=p:GetActiveWeapon()
    if prone and not IsValid(w) then w=p.ActiveWeapon end
    local phase,start=stage(w,t)
    renderer.draw(t,ScrW(),ScrH(),scale:GetFloat(),left:GetFloat(),center:GetFloat(),prone,R.silenced,phase,start,chatTop())
end
