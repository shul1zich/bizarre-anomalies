local P,C,G=BZ.Puppet,BZ.PuppetConfig,BZ.NeuralGames
local ID='BZ.Puppet.Client'; local F='BZ.Puppet.'; local state,round,book,ghost,inventory
local oldHooks={}; local scaleBucket,scale=0,1
local hudScale=CreateClientConVar('bz_puppet_hud_scale','1',true,false,BZ.L('settings.bz_puppet_hud_scale'),0.75,1.5)
local fxScale=CreateClientConVar('bz_puppet_fx','1',true,false,BZ.L('settings.bz_puppet_fx'),0,1)
local col=G.Colors; local bg=Color(14,11,16,235); local edge=Color(99,67,79,220); local paper=Color(204,190,165); local ink=Color(46,32,31); local dim=Color(40,31,37); local white=col.white
local function fonts()
    local s=math.min(math.max(0.55,math.min(ScrH()/1080,ScrW()/1280))*math.Clamp(hudScale:GetFloat(),0.75,1.5),ScrW()/720,ScrH()/570); local bucket=math.floor(s*100+0.5)
    if bucket~=scaleBucket then
        scaleBucket=bucket; scale=bucket/100
        for name,info in pairs({Title={28,900},Small={19,700},Label={15,700},Large={34,900},Book={42,900},Serif={18,600},Type={30,600},Huge={80,900}}) do
            surface.CreateFont(F..name,{font=(name=='Book' or name=='Serif') and 'Georgia' or 'Roboto',size=math.floor(info[1]*scale+0.5),weight=info[2],italic=name=='Book',extended=true,antialias=true})
        end
    end
    return scale
end
local function txt(t,font,x,y,c,a) BZ.DrawLabel(ScrW()*.94,t,F..font,x,y,c,a or TEXT_ALIGN_LEFT,TEXT_ALIGN_CENTER) end
local function closeBook() if IsValid(book) then book:Remove() end; book=nil end
local function closeInventory() if IsValid(inventory) then inventory:Remove() end; inventory=nil end
local function removeGhost() if IsValid(ghost) then ghost:Remove() end; ghost=nil end
local function restoreCamera()
    for event,h in pairs(oldHooks) do
        local list=hook.GetTable()[event] or {}
        if list[h.name]==h.wrapper then if h.original then hook.Add(event,h.name,h.original) else hook.Remove(event,h.name) end end
    end
    oldHooks={}
end
local function stop()
    restoreCamera(); removeGhost(); closeBook(); closeInventory(); G.ReleaseInput(round); if state and state.voice then RunConsoleCommand('-voicerecord') end; state=nil; round=nil
    for _,ev in ipairs({'Think','PlayerButtonDown','CreateMove','StartCommand','PlayerBindPress','HUDPaint','PostRenderVGUI','PostDrawTranslucentRenderables','PrePlayerDraw','HUDShouldDraw','RenderScreenspaceEffects'}) do hook.Remove(ev,ID) end
end
-- MANDOM calls this before replacing its camera as a second line of defense.
function P.StopLocal() stop() end
local function gameplay() return state and (state.mode==1 or state.mode==2) end
local function observing() return state and state.role==1 and (state.mode==5 or state.mode==6) end
local function cameraActive() return gameplay() or observing() end
local function externalMenu() return gui.IsGameUIVisible() or gui.IsConsoleVisible() or (chat and chat.IsChatOpen and chat.IsChatOpen()) end
local function menuOpen() return externalMenu() or vgui.CursorVisible() or IsValid(vgui.GetKeyboardFocus()) end
local function createGhost()
    if not state or state.role~=2 or #state.bones==0 or state.model=='' or not util.IsValidModel(state.model) or not ClientsideRagdoll then return end
    removeGhost(); ghost=ClientsideRagdoll(state.model)
    if not IsValid(ghost) then return end
    ghost:SetNoDraw(true); ghost:DrawShadow(false); ghost:SetSkin(state.skin); for _,g in ipairs(state.groups or {}) do ghost:SetBodygroup(g.i,g.value) end; ghost:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
    for i=0,ghost:GetPhysicsObjectCount()-1 do local ph=ghost:GetPhysicsObjectNum(i); if IsValid(ph) then ph:EnableMotion(false); ph:EnableCollisions(false) end end
    state.ghostAt=nil; state.ghostNext=0
end
local function placeGhost()
    if not state or state.role~=2 or not IsValid(ghost) or CurTime()<(state.ghostNext or 0) then return end
    state.ghostNext=CurTime()+0.35
    local p=LocalPlayer(); if not IsValid(p) then return end
    local body=BZ.Body(p); if not IsValid(body) then return end
    local pos=body:WorldSpaceCenter(); local ang=state.viewAngle or p:EyeAngles(); local yaw=Angle(0,ang.y,0)
    -- If the real ragdoll is within sight, don't create an overlapping second body.
    if IsValid(state.rag) and state.rag:WorldSpaceCenter():DistToSqr(pos)<220^2 and (state.rag:WorldSpaceCenter()-pos):Dot(yaw:Forward())>5 then
        local tr=util.TraceLine({start=p:EyePos(),endpos=state.rag:WorldSpaceCenter(),filter={p,body,state.rag},mask=MASK_VISIBLE})
        if not tr.Hit then state.ghostVisible=false; return end
    end
    state.ghostVisible=true
    if state.ghostAt and state.ghostAt:DistToSqr(pos)<180^2 and (state.ghostAt-pos):Dot(yaw:Forward())>5 then return end
    local base=body:GetPos(); local place
    for _,side in ipairs({1,-1,0}) do
        local want=base+yaw:Forward()*85+yaw:Right()*side*85+Vector(0,0,36)
        local wall=util.TraceLine({start=base+Vector(0,0,36),endpos=want,filter={p,body},mask=MASK_SOLID_BRUSHONLY})
        if not wall.Hit then
            local floor=util.TraceLine({start=want,endpos=want-Vector(0,0,110),filter={p,body},mask=MASK_SOLID_BRUSHONLY})
            if floor.Hit and not floor.StartSolid then
                local minZ=0; for _,b in ipairs(state.bones) do minZ=math.min(minZ,b.pos.z) end
                place=floor.HitPos+Vector(0,0,math.Clamp(5-minZ,8,42)); break
            end
        end
    end
    if not place then state.ghostVisible=false; return end
    state.ghostAt=place
    for _,b in ipairs(state.bones) do
        local ph=ghost:GetPhysicsObjectNum(b.i)
        if IsValid(ph) then ph:SetPos(place+b.pos); ph:SetAngles(b.ang); ph:EnableMotion(false) end
    end
end
local function ghostDraw(depth,sky)
    if depth or sky or not state or not state.ghostVisible or not IsValid(ghost) then return end
    render.SetBlend(0.52); render.SetColorModulation(0.88,0.57,0.67); local ok,err=pcall(ghost.DrawModel,ghost); render.SetColorModulation(1,1,1); render.SetBlend(1)
    if not ok then ErrorNoHalt('[BZR Puppet ghost] '..tostring(err)..'\n'); removeGhost() end
end
local function view(fov,znear,zfar)
    if not cameraActive() then return end
    if state.mode==5 then
        -- Follow the actual falling ragdoll's eyes. Do not pan across the map.
        local p=LocalPlayer(); local rag=IsValid(state.rag) and state.rag or BZ.Body(p)
        local pos=state.entryPos or p:EyePos(); local ang=state.entryAngle or p:EyeAngles()
        if IsValid(rag) and rag~=p then
            local i=rag:LookupAttachment('eyes'); local att=i and i>0 and rag:GetAttachment(i)
            pos=att and (att.Pos+att.Ang:Forward()*2) or rag:WorldSpaceCenter()
            ang=att and att.Ang or ang
        end
        state.entryPos=state.entryPos and LerpVector(math.Clamp(FrameTime()*18,0,1),state.entryPos,pos) or pos
        state.entryAngle=LerpAngle(math.Clamp(FrameTime()*14,0,1),state.entryAngle or ang,ang)
        return {origin=state.entryPos,angles=state.entryAngle,fov=fov or 90,znear=znear or 1,zfar=zfar,drawviewer=false}
    end
    local b=state.b; local pos=state.viewPos
    if IsValid(b) and not b:IsDormant() then
        local body=BZ.Body(b)
        if not state.targetRag and body==b then pos=b:EyePos() end
    end
    if not pos then return end
    local ang=state.smoothAngle or state.viewAngle
    if not ang then return end
    return {origin=pos,angles=ang,fov=fov or 90,znear=znear or 1,zfar=zfar,drawviewer=false}
end
local function cameraHook(event,name,fn)
    local original=(hook.GetTable()[event] or {})[name]
    local wrapper=function(...) if cameraActive() then local r=fn(...); if r~=nil then return r end end; if original then return original(...) end end
    oldHooks[event]={name=name,original=original,wrapper=wrapper}; hook.Add(event,name,wrapper)
end
local function installCamera()
    restoreCamera()
    cameraHook('CalcView','homigrad-view',function(_,_,_,fov,znear,zfar) return view(fov,znear,zfar) end)
    cameraHook('RenderScene','jopa',function(_,_,fov)
        if BZ.RenderingAbilityView then return true end
        local v=view(fov); if not v then return end
        v.x=0; v.y=0; v.w=ScrW(); v.h=ScrH(); v.drawviewmodel=state.role==2 and not state.targetRag; v.drawhud=true; v.dopostprocess=true; v.drawmonitors=true
        local b=state.mode~=5 and state.b or NULL; local p=LocalPlayer(); local oldP=IsValid(p) and p.norender; local oldB=IsValid(b) and b.norender
        if IsValid(p) then p.norender=true end; if IsValid(b) then b.norender=true end
        BZ.RenderingAbilityView=true
        local ok,err=pcall(render.RenderView,v)
        BZ.RenderingAbilityView=nil
        if IsValid(p) then p.norender=oldP end; if IsValid(b) then b.norender=oldB end
        if not ok then ErrorNoHalt('[BZR Puppet Camera] '..tostring(err)..'\n'); restoreCamera(); return end
        return true
    end)
end
local function sendRound()
    if not round or round.sent then return end; round.sent=true
    G.ReleaseInput(round)
    if round.sim.spec.kind<=2 then
        net.Start('bz_pm_submit'); net.WriteUInt(state.id,32); net.WriteUInt(round.number,4); net.WriteUInt(#round.edges,8)
        for _,k in ipairs(round.edges) do net.WriteUInt(k,G.EdgeBits) end
    else
        net.Start('bz_pm_trial'); net.WriteUInt(state.id,32); net.WriteUInt(round.number,4); net.WriteUInt(#round.events,11)
        for _,e in ipairs(round.events) do net.WriteUInt(e[1],12); net.WriteUInt(e[2],4); net.WriteUInt(e[3],12); net.WriteUInt(e[4],12) end
    end
    net.SendToServer()
end
local function tickGame()
    if not round or round.sent then return end
    if round.sim.spec.kind>2 then
        if G.TickTrial(round,externalMenu()) then sendRound() end; return
    end
    local raw=input.IsKeyDown(KEY_SPACE)
    if not raw then round.blockHeld=false end
    if CurTime()<round.start then round.blockHeld=raw; return end
    local a=round.sim; local k=math.Clamp(math.floor((CurTime()-round.start)*G.Hz),0,G.Steps)
    local held=raw and not round.blockHeld and not menuOpen()
    while a.k<k do G.Step(a,round.held) end
    -- Sample and score the current tick immediately; do not wait for a later frame.
    if k<G.Steps and a.k==k then
        if held~=round.held and #round.edges<G.MaxEdges then
            round.edges[#round.edges+1]=k; round.held=held
        end
        G.Step(a,round.held)
    end
    if a.lastGradeTick~=round.lastGrade then
        round.lastGrade=a.lastGradeTick
        if a.lastGrade~=nil then surface.PlaySound(a.lastGrade>0 and 'buttons/button14.wav' or 'buttons/button10.wav') end
    end
    if k>=G.Steps then sendRound() end
end
local function think()
    if not state then return end
    if not IsValid(LocalPlayer()) or not LocalPlayer():Alive() or CurTime()>state.untilTime+3 then stop(); return end
    if cameraActive() then
        if state.viewAngle then state.smoothAngle=LerpAngle(1-math.exp(-FrameTime()*(state.mode==1 and 10 or 22)),state.smoothAngle or state.viewAngle,state.viewAngle) end
        if state.mode==1 then tickGame() end
        if state.role==1 then
            local down=input.IsKeyDown(KEY_F6)
            if state.mode==2 then
                local t=input.IsKeyDown(KEY_T); if t and not state.tDown and not externalMenu() then
                    if IsValid(inventory) then closeInventory() elseif not menuOpen() then net.Start('bz_pm_inventory_request'); net.WriteUInt(state.id,32); net.SendToServer() end
                end; state.tDown=t
                local fake=input.IsKeyDown(KEY_F8); if fake and not state.fakeDown and not menuOpen() then net.Start('bz_pm_fake'); net.WriteUInt(state.id,32); net.SendToServer() end; state.fakeDown=fake
                local drop=input.IsKeyDown(KEY_F7); if drop and not state.dropDown and not menuOpen() then state.slot=-3 end; state.dropDown=drop
            end
            if down and not state.exitDown and not externalMenu() then net.Start('bz_pm_exit'); net.WriteUInt(state.id,32); net.SendToServer() end
            state.exitDown=down
            local space=input.IsKeyDown(KEY_SPACE)
            if state.mode==6 and CurTime()>=state.arrivedAt and space and not state.spaceDown and not menuOpen() then
                net.Start('bz_pm_engage'); net.WriteUInt(state.id,32); net.SendToServer()
            end
            state.spaceDown=space
        end
    end
    if gameplay() then
        local voice=input.IsKeyDown(KEY_F9) and not externalMenu()
        if voice~=not not state.voice then RunConsoleCommand(voice and '+voicerecord' or '-voicerecord'); state.voice=voice end
    end
    if state.role==2 then placeGhost() end
end
local function createMove(cmd)
    if not cameraActive() or cmd:CommandNumber()==0 then return end
    if observing() then cmd:ClearButtons(); cmd:ClearMovement(); cmd:SetImpulse(0); return end
    if state.mode==1 or state.role==2 then
        cmd:ClearButtons(); cmd:ClearMovement(); cmd:SetImpulse(0)
        if state.viewAngle then cmd:SetViewAngles(state.viewAngle) end
        return
    end
    local open=menuOpen(); local f,side=cmd:GetForwardMove(),cmd:GetSideMove(); local buttons=bit.band(cmd:GetButtons(),P.AllMask)
    if open then f,side,buttons=0,0,0; state.dx,state.dy,state.pulse=0,0,0; state.slot=nil
    else
        state.dx=math.Clamp((state.dx or 0)-cmd:GetMouseX()/50,-90,90); state.dy=math.Clamp((state.dy or 0)+cmd:GetMouseY()/50,-90,90); state.pulse=bit.bor(state.pulse or 0,bit.band(buttons,P.ActionMask))
    end
    if CurTime()>=(state.nextInput or 0) then
        state.nextInput=CurTime()+C.InputRate; state.seq=((state.seq or 0)+1)%65536
        net.Start('bz_pm_input',true); net.WriteUInt(state.id,32); net.WriteUInt(state.seq,16)
        net.WriteInt(math.Clamp(math.floor(f),-10000,10000),16); net.WriteInt(math.Clamp(math.floor(side),-10000,10000),16)
        net.WriteInt(math.floor((state.dx or 0)*100),16); net.WriteInt(math.floor((state.dy or 0)*100),16)
        net.WriteUInt(bit.bor(buttons,state.pulse or 0),32); net.WriteInt(state.slot or 0,5); net.SendToServer(); state.dx,state.dy,state.slot,state.pulse=0,0,nil,0
    end
    cmd:ClearButtons(); cmd:ClearMovement(); cmd:SetImpulse(0)
end
local function bindPress(_,bind,pressed)
    if not cameraActive() or not pressed then return end
    if observing() then
        if bind:find('inv',1,true) or bind:match('^slot%d+$') or bind:find('drop',1,true) then return true end
        return
    end
    if state.mode==1 then
        if bind:find('inv',1,true) or bind:match('^slot%d+$') or bind:find('drop',1,true) or bind=='fake' or bind=='+attack' or bind=='+attack2' or bind=='+use' or bind=='+jump' then return true end
        return
    end
    if state.role==1 then
        if bind=='fake' then net.Start('bz_pm_fake'); net.WriteUInt(state.id,32); net.SendToServer(); return true end
        if bind=='invnext' then state.slot=-1; return true elseif bind=='invprev' then state.slot=-2; return true end
        local slot=tonumber(bind:match('^slot(%d+)$')); if slot and slot<=10 then state.slot=slot; return true end
        if bind:find('drop',1,true) then state.slot=-3; return true end
    elseif (bind:find('inv',1,true) or bind:match('^slot%d+$') or bind:find('drop',1,true) or bind=='fake') then return true end
end
local function hud()
    if not state then return end
    local s=fonts(); local w=650*s; local h=390*s; local x=(ScrW()-w)/2; local y=ScrH()-h-34*s; local mid=x+w/2
    if state.mode==5 or state.mode==6 then
        local alpha
        if state.mode==5 then
            local progress=math.Clamp(1-(state.untilTime-CurTime())/C.EntryTime,0,1)
            alpha=math.Clamp((progress-0.08)/0.86,0,1)
        else alpha=math.Clamp((state.arrivedAt-CurTime())/C.ArrivalTime,0,1) end
        alpha=alpha*alpha*(3-2*alpha)
        if alpha>0 then surface.SetDrawColor(0,0,0,math.floor(alpha*255)); surface.DrawRect(0,0,ScrW(),ScrH()) end
        if state.mode==5 then return end
        if CurTime()<state.arrivedAt then return end
        local yy=ScrH()-126*s
        draw.RoundedBox(6,x,yy,w,96*s,bg)
        txt(BZ.L('puppet.observe'),'Title',mid,yy+22*s,col.gold,TEXT_ALIGN_CENTER)
        txt(BZ.L('puppet.takeover'),'Label',mid,yy+53*s,white,TEXT_ALIGN_CENTER)
        txt(BZ.L('puppet.link')..math.max(0,math.ceil(state.untilTime-CurTime()))..BZ.L('puppet.seconds'),'Label',mid,yy+77*s,col.muted,TEXT_ALIGN_CENTER)
        return
    end
    if state.mode==3 then
        if gui.IsGameUIVisible() or gui.IsConsoleVisible() then return end
        surface.SetDrawColor(0,0,0,255); surface.DrawRect(0,0,ScrW(),ScrH()); txt(BZ.L('puppet.broken'),'Large',ScrW()/2,ScrH()*0.48,col.red,TEXT_ALIGN_CENTER)
        txt(string.format(BZ.L('puppet.recovery'),math.max(0,math.ceil(state.untilTime-CurTime()))),'Title',ScrW()/2,ScrH()*0.54,white,TEXT_ALIGN_CENTER); return
    end
    if state.mode==4 then
        draw.RoundedBox(4,x,y+h-55*s,w,55*s,bg); txt(BZ.L('puppet.repelled'),'Title',mid,y+h-35*s,col.cyan,TEXT_ALIGN_CENTER)
        txt(BZ.L('puppet.echo')..math.max(0,math.ceil(state.untilTime-CurTime()))..BZ.L('puppet.seconds'),'Label',mid,y+h-13*s,col.muted,TEXT_ALIGN_CENTER); return
    end
    if state.mode==2 then
        if state.role==1 then surface.SetDrawColor(col.gold); surface.DrawRect(ScrW()/2-1,ScrH()/2-1,2,2) end
        draw.RoundedBox(4,x,y+h-81*s,w,81*s,bg); txt(state.role==1 and BZ.L('puppet.seized') or BZ.L('puppet.lost'),'Title',mid,y+h-59*s,col.red,TEXT_ALIGN_CENTER)
        txt(string.format(BZ.L('puppet.time'),math.max(0,math.ceil(state.untilTime-CurTime())),state.role==1 and BZ.L('puppet.attacker') or BZ.L('puppet.spectate')), 'Small',mid,y+h-31*s,white,TEXT_ALIGN_CENTER)
        if state.role==1 and IsValid(state.weapon) then local n=state.weapon:Clip1(); txt((state.weapon:GetPrintName() or state.weapon:GetClass())..(n>=0 and '  •  '..n or ''),'Label',mid,y+h-12*s,col.muted,TEXT_ALIGN_CENTER) end
        return
    end
    -- Open, full-screen composition: visible world at center, contrast at edges.
    local W,H=ScrW(),ScrH(); local now=CurTime(); mid=W/2
    local r=state.lastResult; local resting=r and now<r.untilTime and (r.winner~=0 or not round or round.number==r.number or now<round.start)
    local current=round and round.number or 0
    local a=state.control
    if r then
        local t=math.Clamp((now-r.at)/0.70,0,1); t=t*t*(3-2*t)
        local target=r.winner==1 and 100 or r.winner==2 and 0 or r.to; a=r.from+(target-r.from)*t
    end
    local intensity=a/100*math.Clamp(fxScale:GetFloat(),0,1)
    surface.SetDrawColor(12,31,24,76+math.floor(intensity*24)); surface.DrawRect(0,0,W,H)
    -- Bounded soft vignette, not a flashing overlay. No extra render pass.
    for i=0,11 do
        local yy=H*0.015*i; local xx=W*0.012*i; local alpha=math.floor((1-i/12)*(18+intensity*11)); surface.SetDrawColor(12,5,11,alpha)
        surface.DrawRect(xx,yy,W-xx*2,H*0.015+1); surface.DrawRect(xx,H-yy-H*0.015,W-xx*2,H*0.015+1)
        surface.DrawRect(xx,yy,W*0.012+1,H-yy*2); surface.DrawRect(W-xx-W*0.012,yy,W*0.012+1,H-yy*2)
    end
    local margin=math.max(W*0.09,36*s); local bw=W-2*margin; local top=H*0.065; local display=math.floor(a+0.5)
    txt('PUPPET MASTER  /  '..(state.role==1 and BZ.L('puppet.runner') or BZ.L('puppet.defender')),'Label',margin,top-19*s,col.white)
    txt(BZ.L('puppet.round')..(resting and r.number or current)..' / '..G.MaxRounds,'Label',W-margin,top-19*s,col.gold,TEXT_ALIGN_RIGHT)
    txt(display..BZ.L('puppet.runnerBar'),'Title',margin,top+14*s,col.red); txt(BZ.L('puppet.victimBar')..(100-display)..'%','Title',W-margin,top+14*s,col.cyan,TEXT_ALIGN_RIGHT)
    draw.RoundedBox(3,margin,top+38*s,bw,8*s,col.cyan); if a>0 then draw.RoundedBox(3,margin,top+38*s,bw*a/100,8*s,col.red) end
    local footer=H*0.95
    if resting then
        local final=r.winner~=0; local left=math.max(0,r.untilTime-now); local yy=H*0.42
        txt(final and BZ.L('puppet.final') or BZ.L('puppet.result'),'Title',mid,yy-70*s,col.white,TEXT_ALIGN_CENTER)
        txt(r.a..'%','Huge',mid-W*0.17,yy,col.red,TEXT_ALIGN_CENTER); txt(r.b..'%','Huge',mid+W*0.17,yy,col.cyan,TEXT_ALIGN_CENTER)
        local who=r.delta>0 and BZ.L('puppet.runnerScore')..r.delta or r.delta<0 and BZ.L('puppet.victimScore')..(-r.delta) or BZ.L('puppet.draw')
        txt(who..(r.delta~=0 and BZ.L('puppet.points') or ''),'Title',mid,yy+68*s,r.delta>0 and col.red or r.delta<0 and col.cyan or col.gold,TEXT_ALIGN_CENTER)
        txt(final and (r.winner==1 and BZ.L('puppet.seized') or BZ.L('puppet.repelled')) or BZ.L('puppet.next')..(round and BZ.L('trialName.'..round.sim.spec.kind) or '…'),'Large',mid,yy+130*s,white,TEXT_ALIGN_CENTER)
        txt(string.format('%.1f',left),'Title',mid,yy+177*s,col.gold,TEXT_ALIGN_CENTER)
    elseif round then
        local sp=round.sim.spec; local lead=round.start-now; local dur=sp.steps/G.Hz
        txt(BZ.L('trialName.'..sp.kind),'Large',mid,H*0.18,white,TEXT_ALIGN_CENTER)
        if lead>0 then txt(string.format(BZ.L('puppet.prepare'),lead),'Huge',mid,H*0.48,col.gold,TEXT_ALIGN_CENTER)
        elseif round.sent and (sp.kind<=2 or not round.sim.done and not round.timedOut) then txt(BZ.L('puppet.syncing'),'Title',mid,H*0.5,col.muted,TEXT_ALIGN_CENTER)
        elseif sp.kind<=2 then
            local gs=math.min(H/540,W/900)*math.Clamp(hudScale:GetFloat(),0.75,1.5); gs=math.min(gs,H/440,W/770)
            local gw=math.min(W*0.86,760*gs); local gh=230*gs; G.Draw(round.sim,mid-gw/2,H*0.5-gh/2,gw,gh,gs,F,(now-round.start)*G.Hz)
        else G.DrawTrial(round,F,s) end
        if sp.kind~=8 and sp.kind~=4 and not G.IsBoard(sp.kind) then txt(lead>0 and '' or round.sent and BZ.L('puppet.wait') or string.format(BZ.L('puppet.clock'),math.Clamp(round.start+dur-now,0,dur)),'Small',W-margin,H*0.18,col.gold,TEXT_ALIGN_RIGHT) end
        txt(BZ.L('instruction.'..sp.kind),'Small',mid,footer-34*s,white,TEXT_ALIGN_CENTER)
    end
    txt(state.role==1 and BZ.L('puppet.exit') or BZ.L('puppet.defend'),'Label',mid,footer,col.muted,TEXT_ALIGN_CENTER)

end
local function startHooks()
    hook.Add('Think',ID,think); hook.Add('PostRenderVGUI',ID,hud)
    if state.mode==1 then
        hook.Add('PlayerButtonDown',ID,function(p,key)
            if p~=LocalPlayer() or key~=KEY_SPACE or not round or round.sim.spec.kind~=4 then return end
            if IsFirstTimePredicted and not IsFirstTimePredicted() then return end
            if not round.spaceDown then G.PressReaction(round,externalMenu()) end
            round.spaceDown=true
        end)
    end
    if state.mode==1 then
        hook.Add('RenderScreenspaceEffects',ID,function()
            if not state or state.mode~=1 or not DrawColorModify then return end
            local p=state.control/100*math.Clamp(fxScale:GetFloat(),0,1); if p<=0 then return end
            DrawColorModify({['$pp_colour_addr']=0.018*p,['$pp_colour_addg']=0,['$pp_colour_addb']=0.022*p,['$pp_colour_brightness']=-0.018*p,['$pp_colour_contrast']=1+0.11*p,['$pp_colour_colour']=1-0.24*p,['$pp_colour_mulr']=0,['$pp_colour_mulg']=0,['$pp_colour_mulb']=0})
        end)
    end
    if cameraActive() then
        hook.Add('CreateMove',ID,createMove); hook.Add('PlayerBindPress',ID,bindPress)
        installCamera()
    end
    if state.role==2 then createGhost(); hook.Add('PostDrawTranslucentRenderables',ID,ghostDraw) end
end
net.Receive('bz_pm_state',function()
    local id,mode,role=net.ReadUInt(32),net.ReadUInt(3),net.ReadUInt(2)
    local a,b,rag=net.ReadEntity(),net.ReadEntity(),net.ReadEntity(); local untilTime,control=net.ReadFloat(),net.ReadUInt(7)
    local ang,reason=net.ReadAngle(),net.ReadString(); local model,skin,groupCount=net.ReadString(),net.ReadUInt(8),net.ReadUInt(6); local groups={}
    for i=1,groupCount do groups[i]={i=net.ReadUInt(5),value=net.ReadUInt(8)} end
    local count=net.ReadUInt(6); local bones={}
    for i=1,count do bones[i]={i=net.ReadUInt(5),pos=net.ReadVector(),ang=net.ReadAngle()} end
    if mode==0 then if state and state.id==id then local wasQuiet=observing(); stop(); if not wasQuiet then surface.PlaySound('buttons/button19.wav') end end; return end
    local old=state and state.id==id and state or nil
    stop(); state={id=id,mode=mode,role=role,a=a,b=b,rag=rag,untilTime=untilTime,control=control,viewAngle=ang,smoothAngle=old and old.mode~=5 and old.smoothAngle or ang,
        viewPos=old and old.mode~=5 and old.viewPos or (IsValid(b) and b:EyePos()),model=model,skin=skin,groups=groups,bones=bones,seq=old and old.seq or 0,lastResult=old and old.lastResult,exitDown=input.IsKeyDown(KEY_F6),dropDown=input.IsKeyDown(KEY_F7),spaceDown=input.IsKeyDown(KEY_SPACE),arrivedAt=mode==6 and (untilTime-C.ObserveTime) or 0,entryPos=mode==5 and LocalPlayer():EyePos() or nil,entryAngle=mode==5 and LocalPlayer():EyeAngles() or nil}
    startHooks(); if mode~=5 and mode~=6 then surface.PlaySound(mode==3 and 'ambient/energy/zap9.wav' or 'buttons/blip1.wav') end
end)
net.Receive('bz_pm_round',function()
    local id,n,kind,seed,start,control=net.ReadUInt(32),net.ReadUInt(4),net.ReadUInt(4),net.ReadUInt(31),net.ReadFloat(),net.ReadUInt(7)
    if not state or state.id~=id or state.mode~=1 or n<1 or n>G.MaxRounds or kind<1 or kind>G.Count then return end
    G.ReleaseInput(round); state.control=control; round={session=id,role=state.role,number=n,start=start,sim=G.New(G.Spec(kind,seed,n)),edges={},events={},held=false,blockHeld=input.IsKeyDown(KEY_SPACE),lastGrade=-100}; if kind~=10 then surface.PlaySound('buttons/blip1.wav') end
end)
net.Receive('bz_pm_result',function()
    local id,n,a,b,control,winner,untilTime=net.ReadUInt(32),net.ReadUInt(4),net.ReadUInt(7),net.ReadUInt(7),net.ReadUInt(7),net.ReadUInt(2),net.ReadFloat()
    if not state or state.id~=id or not round or round.number~=n then return end
    G.ReleaseInput(round); state.lastResult={number=n,a=a,b=b,from=state.control,to=control,delta=control-state.control,at=CurTime(),untilTime=untilTime,winner=winner}; state.control=control
    if round.sim.spec.kind~=10 then surface.PlaySound(a==b and 'buttons/blip1.wav' or ((state.role==1 and a>b or state.role==2 and b>a) and 'buttons/button9.wav' or 'buttons/button10.wav')) end
end)
net.Receive('bz_pm_board_state',function()
    local id,n,serial,turn,deadline=net.ReadUInt(32),net.ReadUInt(4),net.ReadUInt(6),net.ReadUInt(2),net.ReadFloat()
    if not state or state.id~=id or not round or round.number~=n or not G.IsBoard(round.sim.spec.kind) then return end
    local done,loser,placing,collision=net.ReadBool(),net.ReadUInt(2),net.ReadBool(),net.ReadBool()
    local own,last,moves=net.ReadUInt(5),net.ReadUInt(6),net.ReadUInt(5); local cells={}; local old=round.board; local now=CurTime()
    local animations=old and old.animations or {}
    for i=1,G.BoardCount(round.sim.spec.kind) do
        cells[i]=net.ReadUInt(2)
        if old and cells[i]~=old.cells[i] then
            local delay=0
            if round.sim.spec.kind==12 and last>0 then local side=G.BoardSize(12); delay=(math.abs((i-1)%side-(last-1)%side)+math.abs(math.floor((i-1)/side)-math.floor((last-1)/side)))*0.035 end
            animations[i]=now+delay
        end
    end
    round.board={serial=serial,turn=turn,deadline=deadline,done=done,loser=loser,placing=placing,collision=collision,own=own,last=last,moves=moves,cells=cells,animations=animations}
    if done then G.ReleaseInput(round); surface.PlaySound(loser>0 and 'ambient/energy/zap9.wav' or 'buttons/button15.wav')
    elseif old and (old.serial~=serial or own~=old.own) then surface.PlaySound('buttons/button15.wav') end
end)
net.Receive('bz_pm_inventory',function()
    local id,n=net.ReadUInt(32),net.ReadUInt(7); local list={}
    for i=1,n do list[i]={class=net.ReadString(),name=net.ReadString(),clip=net.ReadInt(16)} end
    if not state or state.id~=id or state.mode~=2 or state.role~=1 then return end
    closeInventory(); local s=fonts(); local frame=vgui.Create('DFrame'); inventory=frame; frame:SetSize(math.min(ScrW()*0.80,640*s),math.min(ScrH()*0.80,650*s)); frame:Center(); BZ.BindText(frame,'SetTitle','puppet.inventory'); frame:MakePopup(); frame:SetDraggable(false)
    frame.Paint=function(self,W,H) draw.RoundedBox(4,0,0,W,H,Color(17,19,23,245)); surface.SetDrawColor(col.cyan); surface.DrawOutlinedRect(0,0,W,H); txt(BZ.L('puppet.select'),'Title',W/2,51*s,col.white,TEXT_ALIGN_CENTER) end
    local scroll=vgui.Create('DScrollPanel',frame); scroll:SetPos(16*s,82*s); scroll:SetSize(frame:GetWide()-32*s,frame:GetTall()-100*s)
    for _,row in ipairs(list) do local b=scroll:Add('DButton'); b:Dock(TOP); b:DockMargin(0,0,0,4*s); b:SetTall(47*s); b:SetText(''); b.Paint=function(self,W,H) draw.RoundedBox(2,0,0,W,H,self:IsHovered() and Color(57,80,89) or Color(29,34,41)); txt(row.name,'Small',12*s,H/2,col.white); if row.clip>=0 then txt(tostring(row.clip),'Label',W-12*s,H/2,col.gold,TEXT_ALIGN_RIGHT) end end; b.DoClick=function() net.Start('bz_pm_inventory_select'); net.WriteUInt(id,32); net.WriteString(row.class); net.SendToServer(); closeInventory() end end
end)
net.Receive('bz_pm_echo',function()
    local id,n=net.ReadUInt(32),net.ReadUInt(6); local bones={}
    for i=1,n do bones[i]={i=net.ReadUInt(5),pos=net.ReadVector(),ang=net.ReadAngle()} end
    if not state or state.id~=id or state.role~=2 then return end
    state.bones=bones; state.ghostAt=nil; state.ghostNext=0; if not IsValid(ghost) then createGhost() end
end)
net.Receive('bz_pm_view',function()
    local id,ang,pos,w,rag=net.ReadUInt(32),net.ReadAngle(),net.ReadVector(),net.ReadEntity(),net.ReadBool(); local snap=net.ReadBool() -- only during the successful final countdown
    if not state or state.id~=id or not cameraActive() or snap and state.mode~=1 then return end
    state.viewAngle=ang; state.viewPos=pos; state.weapon=w; state.targetRag=rag
    if snap and state.mode==1 then state.smoothAngle=ang end
end)
-- Identity trace remains after the possession UI is gone. It never changes player commands.
local traces={}; local weak; local traceActive=false; local TraceID='BZ.Puppet.IdentityTrace'
local function stopTraces()
    traces={}; weak=nil; traceActive=false; hook.Remove('PostRenderVGUI',TraceID); hook.Remove('PreDrawHalos',TraceID)
end
local function traceHUD()
    local ply=LocalPlayer(); if not IsValid(ply) or not ply:Alive() then stopTraces(); return end
    local now=CurTime(); local s=fonts(); local W,H=ScrW(),ScrH(); local slot=0
    for id,r in pairs(traces) do
        if now>=r.ends then traces[id]=nil else
            slot=slot+1; local alpha=math.floor(255*math.min(1,(now-r.began)*2,(r.ends-now)*1.5)); local c=Color(218,139,178,alpha)
            local pos=IsValid(r.body) and not r.body:IsDormant() and r.body:WorldSpaceCenter() or r.pos
            local point=pos:ToScreen(); local X,Y=math.Clamp(point.x,48*s,W-48*s),math.Clamp(point.y,95*s,H-80*s)
            -- Behind-camera points are projected to the edge instead of the center.
            if not point.visible and point.x>=0 and point.x<=W and point.y>=0 and point.y<=H then X=point.x<W/2 and 48*s or W-48*s end
            surface.SetDrawColor(c); local a=13*s+2*s*math.sin(now*4); surface.DrawLine(X-a,Y,X,Y-a); surface.DrawLine(X,Y-a,X+a,Y); surface.DrawLine(X+a,Y,X,Y+a); surface.DrawLine(X,Y+a,X-a,Y)
            txt(r.name,'Small',X,Y+27*s,c,TEXT_ALIGN_CENTER)
            txt(BZ.L('puppet.imprint')..math.ceil(r.ends-now)..BZ.L('puppet.seconds'),'Label',W/2,H*0.12+(slot-1)*21*s,c,TEXT_ALIGN_CENTER)
        end
    end
    if weak then
        if now>=weak.expires then weak=nil
        elseif not ply.organism or not ply.organism.otrub then
            weak.at=weak.at or now; local age=now-weak.at
            if age>=9 then weak=nil else local a=math.floor(230*math.min(1,age*2,(9-age)*0.7)); local c=Color(215,187,190,a)
                txt(BZ.L('puppet.what'),'Title',W/2,H*0.22,c,TEXT_ALIGN_CENTER)
                txt(BZ.L('puppet.trace')..weak.blood..BZ.L('puppet.ml'),'Label',W/2,H*0.22+32*s,c,TEXT_ALIGN_CENTER)
            end
        end
    end
    if not next(traces) and not weak then stopTraces() end
end
local function traceHooks()
    if traceActive then return end; traceActive=true
    hook.Add('PostRenderVGUI',TraceID,traceHUD)
    hook.Add('PreDrawHalos',TraceID,function()
        if not halo or not halo.Add then return end
        local list={}; for _,r in pairs(traces) do if CurTime()<r.ends and IsValid(r.body) and not r.body:IsDormant() then list[#list+1]=r.body end end
        if #list>0 then halo.Add(list,Color(197,105,159),2,2,1,true,true) end
    end)
end
net.Receive('bz_pm_reveal',function()
    local id,clear=net.ReadUInt(32),net.ReadBool(); if clear then traces[id]=nil; if not next(traces) and not weak then stopTraces() end; return end
    local body,pos,name,ends=net.ReadEntity(),net.ReadVector(),net.ReadString(),net.ReadFloat()
    if ends<=CurTime() then return end
    local old=traces[id]; traces[id]={body=body,pos=pos,name=name,ends=ends,began=old and old.began or CurTime()}; traceHooks()
    if not old then surface.PlaySound('buttons/blip1.wav') end
end)
net.Receive('bz_pm_weak',function() weak={blood=net.ReadUInt(11),expires=CurTime()+120}; traceHooks() end)
function P.DrawWeaponHUD(w)
    if state or not IsValid(LocalPlayer()) then return end
    local s=fonts(); local x,y=ScrW()-302*s,ScrH()*0.53
    draw.RoundedBox(4,x,y,278*s,81*s,bg); txt('PUPPET MASTER','Title',x+13*s,y+19*s,white)
    txt(BZ.L('puppet.notebook'),'Small',x+13*s,y+47*s,col.gold)
    txt(BZ.L('puppet.once'),'Label',x+13*s,y+68*s,col.muted)

end
net.Receive('bz_pm_book',function()
    local w,n=net.ReadEntity(),net.ReadUInt(8); local list={}
    for i=1,n do list[i]={p=net.ReadEntity(),available=net.ReadBool()} end
    if state or not IsValid(w) then return end
    closeBook(); local s=fonts(); local p=LocalPlayer(); local selected
    book=vgui.Create('DFrame'); book:SetSize(math.min(ScrW()-40,650*s),math.min(ScrH()-40,660*s)); book:Center(); book:SetTitle(''); book:ShowCloseButton(false); book:MakePopup(); book:SetDraggable(false)
    local frame=book; frame.Paint=function(self,W,H)
        draw.RoundedBox(8,0,0,W,H,Color(13,11,13)); surface.SetDrawColor(83,52,48); surface.DrawOutlinedRect(7,7,W-14,H-14,2)
        txt('PUPPET MASTER','Book',W/2,42*s,white,TEXT_ALIGN_CENTER); txt('THE BOOK OF CONSCIOUSNESS','Label',W/2,75*s,col.muted,TEXT_ALIGN_CENTER)
        draw.RoundedBox(3,22*s,100*s,W-44*s,H-170*s,paper); surface.SetDrawColor(142,119,99); surface.DrawLine(W/2,106*s,W/2,H-77*s)
        txt(BZ.L('puppet.once'),'Label',W/2,H-54*s,col.gold,TEXT_ALIGN_CENTER)
    end
    local close=vgui.Create('DButton',frame); close:SetSize(36*s,30*s); close:SetPos(frame:GetWide()-48*s,12*s); close:SetText(''); close.Paint=function(self,W,H) txt('×','Title',W/2,H/2,white,TEXT_ALIGN_CENTER) end; close.DoClick=closeBook
    local scroll=vgui.Create('DScrollPanel',frame); scroll:SetPos(32*s,112*s); scroll:SetSize(frame:GetWide()-64*s,frame:GetTall()-202*s)
    table.sort(list,function(a,b) return (IsValid(a.p) and a.p:Nick() or ''):lower()<(IsValid(b.p) and b.p:Nick() or ''):lower() end)
    for _,row in ipairs(list) do
        if IsValid(row.p) then
            local line=scroll:Add('DButton'); line:Dock(TOP); line:DockMargin(0,0,0,4*s); line:SetTall(40*s); line:SetText('')
            line.Paint=function(self,W,H)
                local valid=IsValid(row.p) and row.p:Alive() and row.available and not row.p:GetNWBool('BZ.Puppet.Busy',false)
                if selected==row.p or self:IsHovered() and valid then draw.RoundedBox(3,0,0,W,H,Color(157,122,105,145)) end
                txt(IsValid(row.p) and ((row.p:IsBot() and BZ.L('puppet.bot') or '')..string.sub(row.p:Nick(),1,50)) or BZ.L('puppet.unavailable'),'Serif',10*s,H/2,valid and ink or Color(123,111,106))
                txt(valid and BZ.L('puppet.available') or BZ.L('puppet.closed'),'Label',W-10*s,H/2,valid and Color(85,57,51) or Color(130,113,106),TEXT_ALIGN_RIGHT)
                surface.SetDrawColor(151,128,107,130); surface.DrawLine(5,H-1,W-5,H-1)
            end
            line.DoClick=function() if IsValid(row.p) and row.p:Alive() and row.available then selected=row.p; surface.PlaySound('buttons/button15.wav') end end
        end
    end
    local start=vgui.Create('DButton',frame); start:SetPos(24*s,frame:GetTall()-41*s); start:SetSize(frame:GetWide()-48*s,30*s); start:SetText('')
    start.Paint=function(self,W,H) local ok=IsValid(selected) and selected:Alive(); draw.RoundedBox(3,0,0,W,H,ok and Color(91,38,47) or dim); txt(BZ.L('puppet.enter'),'Small',W/2,H/2,ok and white or col.muted,TEXT_ALIGN_CENTER) end
    start.DoClick=function() if not IsValid(selected) or not selected:Alive() then return end; net.Start('bz_pm_select'); net.WriteEntity(w); net.WriteEntity(selected); net.SendToServer(); closeBook() end
    frame.Think=function() if not IsValid(w) or not p:Alive() or p:GetActiveWeapon()~=w then closeBook() end end
end)

local whispers={
    'puppet.whisper1',
    'puppet.whisper2',
    'puppet.whisper3',
    'puppet.whisper4'
}
local whisperID='BZ.Puppet.Whisper'
net.Receive('bz_pm_whisper',function()
    local id=whispers[net.ReadUInt(3)]; if not id then return end
    local start=RealTime(); local lines,sw,ss,text
    hook.Add('PostRenderVGUI',whisperID,function()
        local age=RealTime()-start; if age>=7 then hook.Remove('PostRenderVGUI',whisperID); return end
        local lp=LocalPlayer(); if not IsValid(lp) or not lp:Alive() then hook.Remove('PostRenderVGUI',whisperID); return end
        local s=fonts(); local alpha=math.Clamp(math.min(age/0.75,(7-age)/1.25),0,1); alpha=alpha*alpha*(3-2*alpha)
        if sw~=ScrW() or ss~=s or text~=BZ.L(id) then
            text=BZ.L(id)
            sw,ss=ScrW(),s; lines={}; surface.SetFont(F..'Small'); local line=''; local width=math.min(sw*0.78,720*s)
            for word in text:gmatch('%S+') do
                local nextLine=line=='' and word or line..' '..word
                if line~='' and surface.GetTextSize(nextLine)>width then lines[#lines+1]=line; line=word else line=nextLine end
            end
            if line~='' then lines[#lines+1]=line end
        end
        local y=math.max(42*s,ScrH()*0.13)-8*s*(1-alpha)
        local fg=Color(219,217,229,math.floor(230*alpha)); local sh=Color(0,0,0,math.floor(165*alpha))
        for i,line in ipairs(lines) do draw.SimpleTextOutlined(line,F..'Small',ScrW()/2,y+(i-1)*25*s,fg,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER,1,sh) end
    end)
end)
