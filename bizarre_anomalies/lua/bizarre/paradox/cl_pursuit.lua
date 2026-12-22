local P=BZ.Paradox
-- One local channel irrespective of the number of owners. The server
-- only sends changes to the strongest proximity signal.
local id='BZ.Parallel.Pursuit'
local channel,patch,generation,volume,desired=nil,nil,0,0,0
function P.StopWarning()
    if desired==0 and not patch and not channel then return end
    generation=generation+1
    if IsValid(channel) then channel:Stop() end
    if patch then patch:Stop() end
    channel,patch,volume,desired=nil,nil,0,0
    hook.Remove('Think',id)
end
local function mix()
    local p=LocalPlayer()
    if not IsValid(p) or not p:Alive() then P.StopWarning(); return end
    volume=volume+(desired-volume)*(1-math.exp(-FrameTime()*6))
    if IsValid(channel) then channel:SetVolume(volume)
    elseif patch then patch:ChangeVolume(volume,.06) end
end
net.Receive('bz_pp_proximity',function()
    local v=net.ReadUInt(8)
    if v==0 then P.StopWarning(); return end
    local start=desired==0
    desired=.035+.39*v/255
    if not start then return end
    local token=generation
    hook.Add('Think',id,mix)
    local function ambient()
        local p=LocalPlayer()
        if token~=generation or not IsValid(p) then return end
        patch=CreateSound(p,'ambient/machines/combine_shield_loop3.wav')
        if patch then patch:PlayEx(0,68) end
    end
    local path='sound/'..P.C.invasion.warningSound
    if not file.Exists(path,'GAME') then ambient(); return end
    sound.PlayFile(path,'noplay noblock',function(ch)
        if not IsValid(ch) then ambient(); return end
        if token~=generation then ch:Stop(); return end
        channel=ch
        ch:EnableLooping(true); ch:SetVolume(volume); ch:Play()
    end)
end)

-- Valve citizen rigs have left/right controllers. Other models may use
-- combined sliders or ARKit names. Pick one family per movement and side.
local faces={}
-- Target, signed left/right difference, aliases. Keep the cheeks low so
-- they don't close the lids. Part, mouth drop and lower lip are distinct
-- on Z-City citizen faces and together expose both rows of teeth.
local curves={
    {1.32,.095,'smile','smiler','mouthsmile','lipcornerpuller','grin'},
    {.31,-.06,'cheekraiser','cheekraise','cheeksquint'},
    {.85,.08,'mouthstretch','lipstretcher','stretch'},
    {.95,.04,'part','lipspart','mouthpart'},
    {.81,-.08,'upperlipraiser','upperlipraise','mouthupperup','upperlip'},
    {.59,.05,'lowerlipdepressor','lowerlip','mouthlowerdown'},
    {.54,-.055,'mouthdrop'},
    {.89,0,'jawdrop','jawopen'},
    {1.12,-.035,'lidraiser','upperlidraiser','eyewide','eyeswide','raiser'},
    {1.08,.085,'outerraiser','outerbrowraiser','browouterup','browraise'},
    {.82,-.09,'innerraiser','innerbrowraiser','browinnerup'},
    {0,0,'blink','eyeblink'},{0,0,'halfclosed'},{0,0,'wrinkler'}
}
local function discover(e)
    local model=e:GetModel()
    if faces[model] then return faces[model] end
    local found,profile={},{}
    local count=math.min(96,e:GetFlexNum())
    if count==0 then faces[model]=profile; return profile end
    for i=0,count-1 do
        local name=(e:GetFlexName(i) or ''):lower():gsub('[^a-z0-9]','')
        found[name]=i
    end
    local citizen=found.jawdrop and found.leftpart and found.rightpart
    local paired=found.jawopen and found.mouthsmileleft and found.mouthsmileright
    for _,curve in ipairs(curves) do
        for j=3,#curve do
            local name=curve[j]
            local l=found['left'..name] or found[name..'left'] or found[name..'l']
            local r=found['right'..name] or found[name..'right'] or found[name..'r']
            if l or r or found[name] then
                local function add(i,side)
                    if not i then return end
                    local lo,hi=e:GetFlexBounds(i)
                    if not lo or not hi or hi<=0 or hi<=lo then return end
                    local peak=math.min(hi,1.45)
                    -- Overshoot only familiar paired unit-range sliders.
                    -- Nonstandard rigs retain their model-defined bounds.
                    if lo==0 and hi==1 and l and r and (citizen or paired) then
                        peak=curve[3]=='smile' and 1.42 or 1.16
                    end
                    local weight=math.Clamp(curve[1]+curve[2]*side,math.max(0,lo),peak)
                    profile[#profile+1]={i,weight}
                end
                if l or r then add(l,1); add(r,-1) else add(found[name],0) end
                break
            end
        end
    end
    faces[model]=profile
    return profile
end
function P.Face(e)
    local t=CurTime()
    if e.ppFaceTime==t then return end
    local hunter=e:GetNWBool('BZ.PP.Immortal')
    local on=hunter or e:GetNWBool('BZ.PP.Grin')
    if not on and not e.ppNeutral then return end
    local dt=math.min(.1,t-(e.ppFaceTime or t))
    e.ppFaceTime=t
    local list=discover(e)
    if not e.ppNeutral then
        local neutral={}
        for _,c in ipairs(list) do neutral[c[1]]=e:GetFlexWeight(c[1]) end
        e.ppNeutral=neutral; e.ppSmile=hunter and 1 or 0
    end
    e.ppSmile=math.Approach(e.ppSmile,on and 1 or 0,dt*(on and 3.8 or 2.4))
    local amount=e.ppSmile^2*(3-2*e.ppSmile)
    for _,c in ipairs(list) do
        local base=e.ppNeutral[c[1]]
        e:SetFlexWeight(c[1],base+(c[2]-base)*amount)
    end
    if e.ppSmile==0 then e.ppNeutral=nil end
    if hunter then
        local q=e:GetNWEntity('BZ.PP.Prey')
        if IsValid(q) and not q:IsDormant() then
            local b=BZ.Body(q)
            local target=b==q and q:EyePos() or b:WorldSpaceCenter()
            e.ppEyes=LerpVector(1-math.exp(-dt*11),e.ppEyes or target,target)
            e:SetEyeTarget(e.ppEyes)
        else e:SetEyeTarget(e:GetPos()+Vector(0,0,63)+e:GetForward()*256) end
    end
end
concommand.Add('bz_pp_flex',function()
    local e=LocalPlayer():GetEyeTrace().Entity
    if not IsValid(e) or e:GetClass()~=P.class then return end
    local map={}
    for _,v in ipairs(discover(e)) do map[v[1]]=v[2] end
    print('[PP]',e:GetModel(),e:GetFlexNum())
    for i=0,e:GetFlexNum()-1 do print(i,e:GetFlexName(i),e:GetFlexWeight(i),map[i] or '-') end
end)
