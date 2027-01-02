-- No cylinder data, local RNG or predicted shots. A prompt is valid for
-- exactly one session and revision, including callbacks held by the wheel.
local D=BZ.Dimension
local R=D.RR
local G={locked=true}
D.Trial=G
local ID='BZ.Pocket.Roulette'
local native='PlayerBindPressExample2huy'
local s,oldBind,bind
local function active()
    return s and D.view and s.stage==1 and s.visible and s.cue==R.ready
end
local function mine()
    return active() and s.owner==LocalPlayer():UserID()
end
local function send(n,seq,action)
    if not mine() or s.id~=n or s.seq~=seq or s.sent and s.sent>RealTime() then return end
    if action==R.turn and s.used or action==R.double and not s.card then return end
    s.sent=RealTime()+1.5
    net.Start('bz_pd_play')
    net.WriteUInt(n,32)
    net.WriteUInt(seq,32)
    net.WriteUInt(action,2)
    net.SendToServer()
end

local function closeWheel()
    if IsValid(s.wheel) then s.wheel:Remove() end
    if hg and hg.radialOptions==s.options then hg.radialOptions={} end
    s.wheel,s.options=nil,nil
end
local light=Color(227,211,182)
local dull=Color(110,106,101)
local function wheelIcons(p,w,h)
    if not s or p~=s.wheel then return end
    -- Z-City replaces text with option[5]. Keep its real labels and
    -- hover sectors. Follow the same sector centers for two or three items.
    local function point(i)
        local a=(i-.5)*math.pi*2/#s.options
        return w*.5+math.sin(a)*h*.15,h*.5-math.cos(a)*h*.15
    end
    local x,y=point(1)
    local r=h*.013
    if s.options[3] then
        local u,v=point(3)
        D.Cards.Icon(8,u,v,r*2.7,light)
    end
    surface.SetDrawColor(s.used and dull or light)
    for i=0,5 do
        local a=math.rad(i*60)
        surface.DrawCircle(x+math.cos(a)*r*.64,y+math.sin(a)*r*.64,r*.21,s.used and dull or light)
    end
    surface.DrawCircle(x,y,r,s.used and dull or light)
    x,y=point(2)
    surface.DrawCircle(x,y-r*.55,r*.49,light)
    surface.SetDrawColor(light)
    surface.DrawLine(x-r,y+r,x-r*.66,y+r*.25)
    surface.DrawLine(x+r,y+r,x+r*.66,y+r*.25)
    surface.DrawLine(x-r*.66,y+r*.25,x+r*.66,y+r*.25)
end
local function openWheel()
    if not mine() or not hg or not hg.CreateRadialMenu then return end
    closeWheel()
    local n,seq=s.id,s.seq
    local function option(key,action,disabled)
        return {function(mouse)
            if mouse==1 and not disabled then send(n,seq,action) end
        end,BZ.L(key),nil,nil,nil,disabled and Color(15,15,16,155) or Color(24,22,20,180),
            disabled and Color(23,22,21,160) or Color(126,84,53,185)}
    end
    s.options={option(s.used and 'pd.used' or 'pd.spin',R.turn,s.used),option('pd.self',R.inward)}
    if s.card then s.options[3]=option('pd.double',R.double) end
    hg.CreateRadialMenu(s.options)
    s.wheel=MENUPANELHUYHUY
    if IsValid(s.wheel) then
        input.SetCursorPos(ScrW()/2,ScrH()/2)
        s.wheel.PaintOver=wheelIcons
    end
end
local function controls(p,key,pressed)
    if not s or not D.view then return end
    if s.wordwar and D.WordUI.Bind(key) then return true end
    if key=='+menu' then
        if pressed then openWheel()
        elseif IsValid(s.wheel) and s.wheel==MENUPANELHUYHUY and hg.PressRadialMenu then
            hg.PressRadialMenu(1)
        end
        return true
    end
    if key=='+menu_context' or key=='invnext' or key=='invprev' or key=='lastinv'
        or key=='drop' or key=='fake' or key:find('^slot%d') or key=='+reload' then return true end
end
local function move(cmd)
    if not s then return end
    local down=cmd:KeyDown(IN_ATTACK)
    local rising=down and not s.held
    s.held=down
    if rising and mine() and not IsValid(s.wheel) and not vgui.CursorVisible() and not gui.IsGameUIVisible()
        and not LocalPlayer():IsTyping() then send(s.id,s.seq,R.shot) end
    cmd:ClearButtons()
    cmd:ClearMovement()
    cmd:SetImpulse(0)
    if s.stage~=1 then return end
    local opening=s.stage==1 and not s.visible and (s.open and (RealTime()-s.open)/R.wake or 0) or nil
    -- Leave the native opening curve intact. Mouse clicks on stakes never
    -- move the gun or aim the player while the cursor is free.
    if not opening and s.deadline and not s.revealed then opening=1 end
    cmd:SetViewAngles(R.ClampView(cmd:GetViewAngles(),s.yaw,opening))
end

local function patch(field,path,volume,pitch)
    if s[field] then s[field]:Stop() end
    local p=CreateSound(LocalPlayer(),path)
    if not p then return end
    p:SetSoundLevel(0)
    p:PlayEx(volume,pitch or 100)
    s[field]=p
    return p
end
local function stock(path,fallback)
    return file.Exists('sound/'..path,'GAME') and path or fallback
end
local function play(path,volume,pitch)
    sound.Play(path,s.center+vector_up*R.tableZ,68,pitch or 100,volume)
end
local function stopScrape()
    if s.scrape then s.scrape:Stop();s.scrape=nil end
end
local function reportLight()
    local side=s.owner==LocalPlayer():UserID() and 1 or -1
    if s.yaw==180 then side=-side end
    local light=DynamicLight(32589)
    if not light then return end
    light.pos=s.center+Vector(-side*(s.inward and 49 or 23),-side*6,59)
    light.r,light.g,light.b=255,202,138
    light.size=113;light.brightness=3;light.decay=1600
    light.dietime=CurTime()+.07
    s.flash=true
end
local function sounds(cue)
    stopScrape()
    if cue==R.spin then
        play('weapons/357/357_spin1.wav',.63,94)
    elseif cue==R.dry then
        play(stock('zcitysnd/sound/weapons/revolver/handling/revolver_empty.wav','weapons/pistol/pistol_empty.wav'),.82,91)
    elseif cue==R.take then
        play('schultz/394500__mobeyee__metal-click.wav',.27,93)
    elseif cue==R.self then
        play(stock('weapons/universal/uni_crawl_r_05.wav','weapons/357/357_reload1.wav'),.27,91)
    elseif cue==R.live then
        reportLight()
        play(stock('zcitysnd/sound/weapons/revolver/revolver_fp.wav','weapons/357/357_fire2.wav'),.9,95)
        local ears=patch('ring','bizarre_anomalies/dimension/aftershot.wav',.52)
        if ears then ears:ChangeVolume(0,.76) end
    end
end
local function tick()
    if not s or s.stage~=1 then return end
    if s.wordwar then D.WordUI.Tick() end
    if s.open and not s.soundOn then
        s.soundOn=true
        local hum=patch('hum',stock('ambient/machines/fluorescent_hum_1.wav','ambient/machines/transformer_loop.wav'),0,88)
        if hum then hum:ChangeVolume(.15,R.wake*.83) end
        local breath=patch('breath','player/breathe1.wav',.16,96)
        if breath then breath:ChangeVolume(0,R.wake) end
    end
    local t=CurTime()-(s.cueTime or 0)
    if s.cue==R.spin and not s.accent and t>=.88 then
        s.accent=true
        play('schultz/394500__mobeyee__metal-click.wav',.43,103)
    elseif s.cue==R.pass then
        if not s.accent and t>=R.setDown then
            s.accent=true
            play('physics/metal/metal_grenade_impact_hard1.wav',.42,82)
            if t<1.04 then
                local slide=patch('scrape','physics/metal/metal_box_scrape_rough_loop1.wav',.085,116)
                if slide then slide:ChangeVolume(0,.66) end
            end
        end
        if t>=1.12 then stopScrape() end
    end
end
local function hud()
    if not active() then return end
    local age=RealTime()-s.receive
    local opacity=R.Ease(age/.19)
    local own=mine()
    local x,y=ScrW()/2,ScrH()*.8
    draw.SimpleText(BZ.L(own and 'pd.mine' or 'pd.theirs'),'Trebuchet24',x,y,
        own and Color(232,212,182,214*opacity) or Color(197,195,186,156*opacity),TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
    if own and s.hint and RealTime()<s.hint then
        local key=string.upper(input.LookupBinding('+menu') or 'Q')
        draw.SimpleText(BZ.L('pd.controls',key),'Trebuchet18',x,y+25,
            Color(205,197,182,170*opacity*R.Ease((s.hint-RealTime())/.5)),TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
    end
end
net.Receive('bz_pd_turn',function()
    local id,seq=net.ReadUInt(32),net.ReadUInt(32)
    if not s or s.wordwar or s.id~=id or s.stage~=1 or seq<=(s.seq or 0) then return end
    closeWheel()
    s.seq,s.cue,s.owner=seq,net.ReadUInt(4),net.ReadUInt(32)
    s.used,s.inward,s.cueTime=net.ReadBool(),net.ReadBool(),net.ReadFloat()
    s.card=net.ReadBool()
    s.receive,s.sent,s.accent=RealTime(),nil,nil
    if s.cue==R.ready and s.owner==LocalPlayer():UserID() and not s.hint then s.hint=RealTime()+3.25 end
    sounds(s.cue)
end)
function G.Enter(room)
    s=room
    s.held=true
    if s.wordwar then D.WordUI.Enter(s) end
    if IsValid(MENUPANELHUYHUY) then MENUPANELHUYHUY:Remove() end
    -- Use HG's real radial wheel. Its default builder repopulates
    -- inventory and unload actions every 250ms unless given explicit options.
    oldBind=(hook.GetTable().PlayerBindPress or {})[native]
    local base=oldBind
    bind=function(p,key,pressed,...)
        local handled=controls(p,key,pressed)
        if handled then return true end
        if base then return base(p,key,pressed,...) end
    end
    hook.Add('PlayerBindPress',native,bind)
    hook.Add('CreateMove',ID,move)
    if not s.wordwar then hook.Add('HUDPaint',ID,hud) end
    hook.Add('Think',ID,tick)
end
function G.Close()
    if not s then return end
    if s.wordwar then D.WordUI.Close() end
    stopScrape()
    closeWheel()
    for _,field in ipairs({'hum','breath'}) do
        if s[field] then s[field]:ChangeVolume(0,D.closeTime*.85) end
    end
end
function G.Exit()
    if not s then return end
    if s.wordwar then D.WordUI.Exit() end
    closeWheel()
    for _,field in ipairs({'hum','breath','ring','scrape'}) do if s[field] then s[field]:Stop() end end
    if s.flash then
        local light=DynamicLight(32589)
        if light then light.dietime=CurTime() end
    end
    if (hook.GetTable().PlayerBindPress or {})[native]==bind then
        if oldBind then hook.Add('PlayerBindPress',native,oldBind) else hook.Remove('PlayerBindPress',native) end
    end
    for _,event in ipairs({'CreateMove','HUDPaint','Think'}) do hook.Remove(event,ID) end
    s,bind,oldBind=nil,nil,nil
end
