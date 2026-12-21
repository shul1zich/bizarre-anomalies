local C=BZ.Config
local ID='BZ.Hip.Notice'
local notice
local fontReady=false
local function stop() notice=nil; hook.Remove('PostDrawHUD',ID) end
net.Receive('bz_hip_notice',function()
    if not fontReady then fontReady=true; surface.CreateFont('BZ.Hip.Notice',{font='Roboto',size=23,weight=600,extended=true}) end
    notice={key=net.ReadBool() and C.HipMessages.on or C.HipMessages.off,start=RealTime()}
    hook.Add('PostDrawHUD',ID,function()
        if not notice then stop(); return end
        local age=RealTime()-notice.start
        if age>=C.NoticeDuration then stop(); return end
        local a=math.Clamp(math.min(age/0.4,(C.NoticeDuration-age)/0.7),0,1)
        a=a*a*(3-2*a)
        local y=math.max(42,ScrH()*0.085)-9*(1-a)
        if notice.screenWidth~=ScrW() or notice.text~=BZ.L(notice.key) then
            notice.text=BZ.L(notice.key)
            surface.SetFont('BZ.Hip.Notice')
            local maxWidth=math.max(80,ScrW()-64)
            local w,h=surface.GetTextSize(notice.text)
            local lines={notice.text}
            if w>maxWidth then
                lines={}; local line=''
                for word in string.gmatch(notice.text,'%S+') do
                    local candidate=line=='' and word or line..' '..word
                    if line~='' and surface.GetTextSize(candidate)>maxWidth then lines[#lines+1]=line; line=word else line=candidate end
                end
                if line~='' then lines[#lines+1]=line end
                w=0; for _,text in ipairs(lines) do w=math.max(w,surface.GetTextSize(text)) end
            end
            notice.screenWidth=ScrW(); notice.lines=lines; notice.w=math.min(w+48,ScrW()-16); notice.h=h
        end
        local lines,w,h=notice.lines,notice.w,notice.h
        draw.RoundedBox(7,(ScrW()-w)/2,y-9,w,h*#lines+18,Color(10,11,13,185*a))
        local fg,shadow=Color(244,239,233,255*a),Color(0,0,0,170*a)
        for i,text in ipairs(lines) do draw.SimpleTextOutlined(text,'BZ.Hip.Notice',ScrW()/2,y+(i-1)*h,fg,TEXT_ALIGN_CENTER,TEXT_ALIGN_TOP,1,shadow) end
    end)
end)
