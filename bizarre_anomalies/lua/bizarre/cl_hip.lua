local C=BZ.Config
local ID='BZ.Hip.Client'
local mode,target,aim,s=0,nil,nil,nil
function BZ.DuelHUDVisible() return mode>=2 end
local white,red,green=Color(235,235,235),Color(225,65,65),Color(150,225,170)
local muted,amber,track=Color(155,155,160),Color(239,187,115),Color(70,70,75)
local missColor=Color(110,110,120)
local tierColors={[0]=missColor,[1]=red,[2]=amber,[3]=green}
local tierLabels={[0]='hip.miss',[1]='hip.hit',[2]='hip.good',[3]='hip.perfect'}
local gradDown,gradUp
local function ensureVisuals()
    if gradDown then return end
gradDown=Material('gui/gradient_down')
gradUp=Material('gui/gradient_up')
surface.CreateFont('BZ.Duel.Large',{font='Roboto',extended=true,size=46,weight=900})
surface.CreateFont('BZ.Duel.Label',{font='Roboto',extended=true,size=14,weight=700})
surface.CreateFont('BZ.Duel.Title',{font='Roboto',extended=true,size=28,weight=800})
surface.CreateFont('BZ.Duel.Small',{font='Roboto',extended=true,size=19,weight=600})
end
local function stop()
    mode,target,aim,s=0,nil,nil,nil
    for _,ev in ipairs({'StartCommand','PostDrawHUD','HUDShouldDraw','PlayerBindPress'}) do hook.Remove(ev,ID) end
end
local function arc(x,y,r,start,span,width,col)
    surface.SetDrawColor(col); local n=math.max(2,math.ceil(span/5))
    for w=0,width-1 do
        local rr=r+w; local a=math.rad(start-90); local px,py=x+math.cos(a)*rr,y+math.sin(a)*rr
        for i=1,n do a=math.rad(start+span*i/n-90); local nx,ny=x+math.cos(a)*rr,y+math.sin(a)*rr; surface.DrawLine(px,py,nx,ny); px,py=nx,ny end
    end
end
local function beginCheck(now)
    s.checkStart=now; s.origin=s.angle; s.wasDown=input.IsKeyDown(KEY_SPACE)
end
local function submit(now,t)
    local hit,points=BZ.ScoreCheck(t,s.zones[s.index],s.speed)
    s.times[s.index]=t; s.outcomes[s.index]=points; s.hits=s.hits+hit; s.points=s.points+points
    s.feedback=tierLabels[points]; s.feedbackColor=tierColors[points]; s.feedbackUntil=now+0.5; s.flashAt=now; s.flashColor=hit==1 and tierColors[points] or red
    surface.PlaySound(hit==1 and 'buttons/button14.wav' or 'buttons/button10.wav')
    if hit==1 then s.direction=-s.direction end
    net.Start('bz_duel_check'); net.WriteUInt(s.token,32); net.WriteUInt(s.round,16); net.WriteUInt(s.index,5); net.WriteFloat(t); net.SendToServer()
    s.index=s.index+1
    if s.index>#s.zones then
        s.waiting=true
    else beginCheck(now) end
end
local function background(w,h,now)
    surface.SetDrawColor(5,5,7,mode==2 and 255 or 185); surface.DrawRect(0,0,w,h)
    surface.SetDrawColor(0,0,0,215); surface.SetMaterial(gradDown); surface.DrawTexturedRect(0,0,w,h*0.25)
    surface.SetMaterial(gradUp); surface.DrawTexturedRect(0,h*0.75,w,h*0.25)
    if s.flashAt then
        local alpha=math.Clamp(1-(now-s.flashAt)/0.38,0,1)*90
        if alpha>0 then
            local c=s.flashColor
            surface.SetDrawColor(c.r,c.g,c.b,alpha); surface.SetMaterial(gradDown); surface.DrawTexturedRect(0,0,w,h*0.13)
            surface.SetMaterial(gradUp); surface.DrawTexturedRect(0,h*0.87,w,h*0.13)
        end
    end
end
local function scoreBar(x,y,w)
    local left=x-w/2; local right=x+w/2
    draw.SimpleText(BZ.L('hip.you'),'BZ.Duel.Label',left,y,muted,TEXT_ALIGN_LEFT,TEXT_ALIGN_CENTER)
    draw.SimpleText(IsValid(target) and string.sub(target:Nick(),1,60) or BZ.L('hip.opponent'),'BZ.Duel.Label',right,y,muted,TEXT_ALIGN_RIGHT,TEXT_ALIGN_CENTER)
    draw.SimpleText(s.mine..'  :  '..s.theirs,'BZ.Duel.Title',x,y,white,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
    local bw=w/2-8; local ratio=math.Clamp(s.mine/math.max(s.mine+s.theirs,1),0,1)
    surface.SetDrawColor(42,43,47); surface.DrawRect(left,y+23,bw,4); surface.DrawRect(x+8,y+23,bw,4)
    if s.mine+s.theirs>0 then surface.SetDrawColor(green); surface.DrawRect(left,y+23,bw*ratio,4); surface.SetDrawColor(red); surface.DrawRect(right-bw*(1-ratio),y+23,bw*(1-ratio),4) end
end
local function hud()
    if not s then return end
    local now=RealTime(); local w,h=ScrW(),ScrH(); local x,y=w/2,h*0.52
    background(w,h,now)
    local r=math.Clamp(h*0.125,50,125)
    local heading=s.round>C.Rounds and (BZ.L('hip.round')..s.round..BZ.L('hip.extra')) or (BZ.L('hip.round')..math.max(s.round,1)..' / '..C.Rounds)
    draw.SimpleText(BZ.L('hip.title'),'BZ.Duel.Label',x,y-r-112,muted,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
    draw.SimpleText(heading,'BZ.Duel.Title',x,y-r-83,s.round>C.Rounds and amber or white,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
    scoreBar(x,y-r-44,math.min(w*0.66,430))
    if s.round==0 then
        draw.SimpleText(tostring(math.max(0,math.ceil(s.begin-now))),'BZ.Duel.Large',x,y,white,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
        draw.SimpleText(BZ.L('hip.prepare'),'BZ.Duel.Small',x,y+50,muted,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER); return
    end
    if s.waiting then
        local msg=s.scored and (s.roundResult==1 and BZ.L('hip.win') or s.roundResult==2 and BZ.L('hip.loss') or BZ.L('hip.draw')) or BZ.L('hip.wait')
        local color=s.scored and (s.roundResult==1 and green or s.roundResult==2 and red or amber) or white
        draw.SimpleText(msg,'BZ.Duel.Title',x,y,color,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
        if s.scored then
            draw.SimpleText(BZ.L('hip.hits')..s.hits..' : '..s.otherHits,'BZ.Duel.Small',x,y+36,white,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
            draw.SimpleText(BZ.L('hip.precision')..s.points..' : '..s.otherPoints,'BZ.Duel.Small',x,y+61,amber,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
            if s.roundResult==0 then draw.SimpleText(BZ.L('hip.again'),'BZ.Duel.Label',x,y+91,amber,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER) end
        else
            draw.SimpleText(BZ.L('hip.hits')..s.hits..' / '..#s.zones..BZ.L('hip.score')..s.points,'BZ.Duel.Small',x,y+36,muted,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
        end
        return
    end
    local elapsed=math.max(now-s.checkStart,0); local travel=elapsed*s.speed*360
    s.angle=(s.origin+s.direction*travel)%360
    local distance=s.zones[s.index]; local zone=(s.origin+s.direction*distance)%360
    local down=input.IsKeyDown(KEY_SPACE)
    local passed=travel>=distance+C.HitArc*0.5
    if passed then submit(now,-1); return
    elseif down and not s.wasDown and not gui.IsGameUIVisible() and not vgui.CursorVisible() then submit(now,elapsed); return end
    s.wasDown=down
    arc(x,y,r,0,360,3,track)
    local half=C.HitArc/2
    local inner=half*C.GreenFraction
    local middle=half*C.YellowFraction
    arc(x,y,r-3,zone-half,half-middle,13,red)
    arc(x,y,r-3,zone-middle,middle-inner,13,amber)
    arc(x,y,r-3,zone-inner,inner*2,13,green)
    arc(x,y,r-3,zone+inner,middle-inner,13,amber)
    arc(x,y,r-3,zone+middle,half-middle,13,red)
    arc(x,y,r+10,zone-0.8,1.6,3,white)
    local a=math.rad(s.angle-90); surface.SetDrawColor(white)
    for i=-1,1 do surface.DrawLine(x+math.cos(a)*(r-22)+i,y+math.sin(a)*(r-22),x+math.cos(a)*(r+14)+i,y+math.sin(a)*(r+14)) end
    draw.SimpleText(s.hits..' / '..#s.zones,'BZ.Duel.Title',x,y-8,white,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
    draw.SimpleText(BZ.L('hip.accuracy')..s.points..' / '..(#s.zones*3),'BZ.Duel.Label',x,y+19,amber,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
    if s.round>=C.SpeedupRound then draw.SimpleText(string.format(BZ.L('hip.boost'),s.speed),'BZ.Duel.Label',x,y+42,muted,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER) end
    for i=1,#s.zones do
        local col=tierColors[s.outcomes[i]] or (i==s.index and white or track)
        draw.RoundedBox(2,x-#s.zones*12+(i-1)*24,y+r+20,19,4,col)
    end
    draw.SimpleText(BZ.L('hip.guide'),'BZ.Duel.Label',x,y+r+42,white,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
    BZ.DrawLabel(110,BZ.L('hip.red'),'BZ.Duel.Label',x-115,y+r+62,red,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
    BZ.DrawLabel(110,BZ.L('hip.yellow'),'BZ.Duel.Label',x,y+r+62,amber,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
    BZ.DrawLabel(110,BZ.L('hip.green'),'BZ.Duel.Label',x+115,y+r+62,green,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
    if s.feedback and now<s.feedbackUntil then draw.SimpleText(BZ.L(s.feedback),'BZ.Duel.Small',x,y+r+85,s.feedbackColor,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER) end
end
net.Receive('bz_hip_state',function()
    local incoming=net.ReadUInt(2); local other=net.ReadEntity(); local token=net.ReadUInt(32); stop()
    if incoming==0 then return end
    mode,target=incoming,other
    if mode>=2 then
        ensureVisuals()
        s={token=token,round=0,mine=0,theirs=0,begin=RealTime()+C.InitialDelay}
        hook.Add('PostDrawHUD',ID,hud)
        hook.Add('HUDShouldDraw',ID,function(name) if mode==2 and (name=='CHudHealth' or name=='CHudBattery' or name=='CHudCrosshair' or name=='CHudAmmo' or name=='CHudSecondaryAmmo') then return false end end)
        hook.Add('PlayerBindPress',ID,function(_,bind,pressed) if pressed and (bind:find('+attack',1,true) or bind:find('+use',1,true) or bind:find('inv',1,true)) then return true end end)
    end
    hook.Add('StartCommand',ID,function(p,cmd) if p~=LocalPlayer() then return end; if mode>=2 then BZ.BlockCommand(cmd) elseif mode==1 and IsValid(target) then aim=BZ.Drive(p,cmd,target,aim) end end)
end)
net.Receive('bz_duel_round',function()
    local token,round,speed,count=net.ReadUInt(32),net.ReadUInt(16),net.ReadFloat(),net.ReadUInt(5)
    if not s or token~=s.token or round~=s.round+1 or count<1 or speed<=0 then return end
    s.zones={}; for i=1,count do s.zones[i]=net.ReadUInt(9) end
    s.round,s.speed,s.index,s.times,s.hits,s.points=round,speed,1,{},0,0
    s.waiting,s.scored,s.angle,s.direction=false,false,0,1; s.feedback=nil; s.outcomes={}; s.flashAt=nil; beginCheck(RealTime())
    surface.PlaySound('buttons/blip1.wav')
end)
net.Receive('bz_duel_score',function()
    local token,round,mine,theirs=net.ReadUInt(32),net.ReadUInt(16),net.ReadUInt(16),net.ReadUInt(16)
    local result=net.ReadUInt(2)
    if not s or token~=s.token or round~=s.round then return end
    s.mine,s.theirs,s.scored,s.waiting=mine,theirs,true,true
    s.roundResult=result
    s.hits,s.points=net.ReadUInt(5),net.ReadUInt(7)
    s.otherHits,s.otherPoints=net.ReadUInt(5),net.ReadUInt(7)
    surface.PlaySound(result==1 and 'buttons/button9.wav' or result==2 and 'buttons/button10.wav' or 'buttons/blip1.wav')
end)
