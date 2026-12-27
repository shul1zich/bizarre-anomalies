local P=BZ.Paradox
local stone,screen,pearl
local sponges={}
local frame,remaining,facets,trails,lastNegative
local abs,sin,cos=math.abs,math.sin,math.cos
local function ease(t)
    t=math.Clamp(t,0,1)
    return t*t*(3-2*t)
end
local function cell(x,y,z)
    return abs(x)+abs(y)+abs(z)>1
end
local function solid(x,y,z,r)
    if abs(x)>r or abs(y)>r or abs(z)>r then return false end
    if r==1 then return cell(x,y,z) end
    local i,j,k=math.floor((x+1)/3),math.floor((y+1)/3),math.floor((z+1)/3)
    return cell(i,j,k) and cell(x-i*3,y-j*3,z-k*3)
end
-- Cache two resolutions. Only the four closest large fragments need
-- the nested tunnels. Adjacent faces have opposite polarity even in unlit rooms.
local function build(r)
    stone=stone or CreateMaterial('bz_pp_obsidian','UnlitGeneric',{
        ['$basetexture']='vgui/white',['$vertexcolor']='1',['$nocull']='1',['$ignorez']='0'
    })
    local axes={Vector(1,0,0),Vector(0,1,0),Vector(0,0,1)}
    local vertices={}
    local function face(o,i,sign)
        local n=axes[i]*sign
        local c=o+n*.5
        local inside=abs(c:Dot(n))<r
        local u,v=axes[i%3+1]*.5,axes[(i+1)%3+1]*.5
        local white=(i==3 or i==1 and sign>0)~=inside
        local tint=white and Color(255,255,255) or Color(2,2,2)
        local rim=white and Color(230,230,230) or Color(15,15,15)
        local a,b,d,e=-u-v,u-v,u+v,v-u
        for _,corner in ipairs({a,b,d,a,d,e}) do
            vertices[#vertices+1]={pos=(c+corner)/(2*r+1),normal=n,color=corner:Dot(v)>0 and tint or rim,u=0,v=0}
        end
    end
    for x=-r,r do for y=-r,r do for z=-r,r do
        if solid(x,y,z,r) then
            local o=Vector(x,y,z)
            for i,axis in ipairs(axes) do
                for sign=-1,1,2 do
                    local q=o+axis*sign
                    if not solid(q.x,q.y,q.z,r) then face(o,i,sign) end
                end
            end
        end
    end end end
    local m=Mesh(stone)
    m:BuildFromTriangles(vertices)
    sponges[r]=m
end
function P.PrepareFold()
    if not sponges[1] then build(1) end
    if not sponges[4] then build(4) end
end
function P.FreeFold()
    lastNegative=nil
    for r,m in pairs(sponges) do m:Destroy(); sponges[r]=nil end
end

-- Separate vaults surround the two bodies at first. Their planes tilt
-- into each other, crossing the centreline on the .325s D4C accent.
-- Every stone shares one terminal contraction, including the trail tips.
local function orbit(a,o,side,phase,f,t,contract)
    local k=math.max(t,0)
    local collide=ease((k-.08)/.66)
    local spin=phase+side*(.53*t+1.32*k*k+3.85*k*k*k)
    local radius=(30+14*f)*(1-.43*collide)
    local lateral=cos(spin)*radius
    local height=sin(spin)*radius
    local tilt=side*(.28+1.83*collide)
    local span=side*(a.width*(1-collide))
    local p=a.axis*(span+lateral*sin(tilt))+
        a.across*(lateral*cos(tilt)+side*height*.31)+a.rise*height
    return o+p*contract,spin
end
local trace=Color(233,233,233)
function P.Fold(origin,t,seed,light,a,gain)
    if not a.axis or t>=1 then return end
    if frame~=FrameNumber() then frame=FrameNumber(); remaining=44; facets=4; trails=6 end
    if remaining<=0 then return end
    local near=EyePos():DistToSqr(origin)<640^2
    local count=math.min(remaining,near and 20 or 10)
    local snap=ease((t-.73)/.27)
    local scale=a.pov and .66 or 1
    local contract=(1-snap)^1.42*scale
    local tension=ease((t+.17)/.91)
    local beat=ease(1-abs(t-.465)/.115)+ease(1-abs(t-.785)/.12)
    for i=1,count do
        local slot=math.floor((i-1)/2)
        local side=i%2==0 and 1 or -1
        local phase=slot*2.39996+seed*.61+side*.32
        local f=.5+.5*sin(slot*91+seed*1.3)
        local k=(gain or 1)*contract*ease((t+1-f*.26)*3.3)
        if k>.004 then
            local p,spin=orbit(a,origin,side,phase,f,t,contract)
            local size=(i<=4 and 13+5*f or 5+6*f)*k
            local detail=near and facets>0 and i<=4 and size>5
            local r=detail and 4 or 1
            if not sponges[r] then build(r) end
            if detail then facets=facets-1 end
            local m=Matrix()
            m:Translate(p)
            m:Rotate(Angle(spin*57,phase*89+side*tension*135,spin*33))
            local stretch=tension*.44+beat*.24
            m:Scale(Vector(size*(1+stretch),size*(.72-stretch*.3),size))
            render.SetMaterial(stone)
            cam.PushModelMatrix(m); sponges[r]:Draw(); cam.PopModelMatrix()
            remaining=remaining-1
            if near and trails>0 and i<=6 and k>.08 and t>.08 then
                trails=trails-1
                render.SetMaterial(light)
                render.StartBeam(9)
                for j=0,8 do
                    local u=j/8
                    local v=orbit(a,origin,side,phase,f,t-(1-u)*(.11+.067*beat),contract)
                    trace.a=(110+95*beat)*u*tension*(1-snap)
                    render.AddBeam(v,.06+u*k*(1.7+beat),u,trace)
                end
                render.EndBeam()
            end
        end
    end
end

local function scene()
    render.UpdateScreenEffectTexture()
    local tex=render.GetScreenEffectTexture()
    screen=screen or CreateMaterial('bz_pp_fold_rt','UnlitGeneric',{
        ['$basetexture']=tex:GetName(),['$nocull']='1',['$ignorez']='1'
    })
    screen:SetTexture('$basetexture',tex)
    render.SetMaterial(screen)
end
local function sample(x,y,u,v,w,h)
    mesh.Position(Vector(x,y,0))
    mesh.TexCoord(0,math.Clamp(u/w,0,1),math.Clamp(v/h,0,1))
    mesh.AdvanceVertex()
end
-- Project the two centres onto one sampling grid. The Jacobian reverses
-- at a moving caustic around each focus. The two curves coalesce shortly
-- before the sound cuts, then the shared lens recoils and rings down.
local function warp(x,y,r,amount,phase,rift,angle,apart,tail)
    scene()
    local w,h=ScrW(),ScrH()
    local n=rift and 16 or 28
    local ca,sa=cos(angle),sin(angle)
    local focus=apart*(1-ease((phase+.12)/.78))
    local spin=.16+.32*ease(phase)
    local ring=.33-.255*ease((phase-.1)/.9)
    local function point(i,j)
        local u,v=i*2/n-1,j*2/n-1
        local d=u*u+v*v
        local f=math.max(0,1-d)^2*amount
        local px,py=x+u*r,y+v*r
        local du,dv
        if rift then
            du=.18*u+.059*sin(math.floor(j*.68)*71+phase*12)
            dv=.24*v
        else
            local along=u*ca+v*sa
            local across=v*ca-u*sa
            local left,right=along-focus,along+focus
            local d1,d2=left*left+across*across,right*right+across*across
            local b1=.44/(.21+3*d1)+.6*ease(1-abs(d1-ring)/.12)
            local b2=.44/(.21+3*d2)+.6*ease(1-abs(d2-ring)/.12)
            local ripple=tail and .26*sin(21*d-16*tail) or 0
            local ax=(left*b1+right*b2)*.75-across*spin+ripple*along
            local ay=across*((b1+b2)*.58+ripple)+along*spin
            du,dv=ax*ca-ay*sa,ax*sa+ay*ca
        end
        sample(px,py,px+r*f*du,py+r*f*dv,w,h)
    end
    mesh.Begin(MATERIAL_QUADS,n*n)
    for i=0,n-1 do for j=0,n-1 do
        point(i,j); point(i+1,j); point(i+1,j+1); point(i,j+1)
    end end
    mesh.End()
end

-- A single, softened photographic negative. For a source grey g this
-- blend gives g*(1-dst)+(1-g)*dst. Do not touch the depth or alpha buffer.
local function invert(a,age,d,w,h)
    if not a.merge or age<0 or age>=.151 or d>=360 then return end
    if lastNegative and lastNegative~=a.start and math.abs(a.start-lastNegative)<.38 then return end
    local weight=(1-ease((d-120)/240))*(1-ease((age-.036)/.115))
    if weight<.02 then return end
    lastNegative=a.start
    local c=math.floor(weight*239)
    surface.SetDrawColor(c,c,c,255)
    render.OverrideBlend(true,BLEND_ONE_MINUS_DST_COLOR,BLEND_ONE_MINUS_SRC_COLOR,BLENDFUNC_ADD,
        BLEND_ZERO,BLEND_ONE,BLENDFUNC_ADD)
    surface.DrawRect(0,0,w,h)
    render.OverrideBlend(false)
end

local lift=Vector(0,0,35)
function P.ScreenFold(fx)
    local best,center,power,phase,rift,chosen,inside
    local now,eye=CurTime(),EyePos()
    for _,a in ipairs(fx) do
        local t=now-a.start
        local split=a.birth or a.dismiss or a.fall
        if a.merge or a.fusion or a.fracture or split then
            local pos=a.center or a.pos+lift
            local d=pos:Distance(eye)
            local pov=P.Inside(a,pos)
            local strength,u
            if split then
                u=a.birth and t or 1.22-(t-(a.fall and .45 or 0))*.8
                strength=.5*ease(u/.15)*(1-ease((u-.95)/.27))*(.54+.46*ease(1-abs(u-P.lockTime)/.15))
            elseif a.merge then
                u=1
                strength=1.32*(1-ease(t/.90))^2
            else
                local gain
                u,gain=P.Phase(a,t)
                strength=gain*(.32+.39*ease(u/.65)+.54*ease((u-.7)/.3))
            end
            strength=strength*(1-ease((d-85)/500))
            if strength>(power or .01) and (pov or (pos-eye):Dot(EyeAngles():Forward())>0) then
                if not pov and now>=(a.checkSight or 0) then
                    local ray=util.TraceLine({start=eye,endpos=pos,mask=MASK_SHOT,filter={LocalPlayer(),a.e,a.body}})
                    a.exposed=not ray.Hit and not ray.StartSolid
                    a.checkSight=now+.06
                end
                if pov or a.exposed then best,center,power,phase,rift,chosen,inside=d,pos,strength,u,split,a,pov end
            end
        end
    end
    if not best then return end
    local w,h=ScrW(),ScrH()
    local x,y,angle,apart=w*.5,h*.5,0,.31
    local r=h*math.Clamp((rift and 49 or 105+(chosen.width or 0)*.54)/math.max(1,best),.06,rift and .49 or .88)
    if inside then
        r=h*1.04
    else
        cam.Start3D()
        local p=center:ToScreen()
        local q=chosen.axis and (center+chosen.axis*chosen.width):ToScreen()
        cam.End3D()
        x,y=p.x,p.y
        if not p.visible or x< -r or y< -r or x>w+r or y>h+r then return end
        if q and q.visible then
            local dx,dy=q.x-x,q.y-y
            angle=math.atan2(dy,dx)
            apart=math.Clamp(math.sqrt(dx*dx+dy*dy)/r,.13,.58)
        end
    end
    local age=now-chosen.start
    cam.Start2D()
    warp(x,y,r,power,phase,rift,angle,apart,chosen.merge and age)
    if x>=0 and x<=w and y>=0 and y<=h then invert(chosen,age,best,w,h) end
    cam.End2D()
end

-- Owner only. Treat the current world image as the lining of a short
-- tunnel. The three displaced cross-sections accelerate towards the eye:
-- their apparent radii are inversely proportional to their depth.
local transit='BZ.Parallel.Transit'
local circle,steps={},52
local shutter
local function prepare()
    if circle[1] then return end
    for i=1,steps+1 do
        local a=math.pi*2*(i-1)/steps
        circle[i]={x=cos(a),y=sin(a),light=.73+.26*cos(a*3-.7)}
    end
    local params={['$basetexture']='vgui/white',['$vertexcolor']='1',['$vertexalpha']='1',
        ['$translucent']='1',['$nocull']='1',['$ignorez']='1'}
    pearl=CreateMaterial('bz_pp_transit','UnlitGeneric',params)
    params['$basetexture']=render.GetScreenEffectTexture():GetName()
    shutter=CreateMaterial('bz_pp_shutter','UnlitGeneric',params)
end
local function strip(n,point)
    mesh.Begin(MATERIAL_QUADS,steps*(n-1))
    for i=1,steps do for j=1,n-1 do
        point(circle[i],j); point(circle[i+1],j)
        point(circle[i+1],j+1); point(circle[i],j+1)
    end end
    mesh.End()
end

-- Three shutter samples from the same frame. No temporal accumulation
-- or blur texture survives the swap. Leave the reticle region untouched.
local field={.12,.27,.48,.73,1.02}
local function peripheral(w,h,gain)
    scene()
    shutter:SetTexture('$basetexture',render.GetScreenEffectTexture())
    render.SetMaterial(shutter)
    for pass=1,3 do
        local function point(v,j)
            local u=field[j]
            local r=u*math.min(w*.5/math.max(.001,abs(v.x)),h*.5/math.max(.001,abs(v.y)))
            local d=gain*ease((u-.12)/.88)
            local move=r*(1-d*pass*.034)
            mesh.Color(255,255,255,math.floor(97*d))
            sample(w*.5+r*v.x,h*.5+r*v.y,w*.5+move*v.x,h*.5+move*v.y,w,h)
        end
        strip(#field,point)
    end
end
local stops={-1,-.48,-.15,0,.17,.45,1}
local ray={0,-.28,-.63,.9,.53,.16,0}
local rim={0,.06,.24,1,.43,.14,0}
local function section(w,h,r,u,layer,gain,fracture,phase,echo)
    local span=r*(.162-.053*u)
    local tilt=.12*sin(3.1*u)
    local function point(v,j)
        -- Perspective divide on the slanted tube. The iris is attached
        -- to the refracted scene, not drawn in HUDPaint or on the HUD.
        local depth=1+tilt*(v.x*.78-v.y*.63)
        local radius=(r+span*stops[j])/depth
        local cx,cy=w*.5+r*tilt*.28,h*.5-r*tilt*.18
        if fracture then
            -- Continuous harmonics keep the seams closed as the rim buckles.
            local bend=sin(phase+v.x*6+v.y*3)
            radius=radius*(1+fracture*(.046*bend+.019*cos(phase*1.6-v.y*12)))
            cx=cx+span*fracture*.29*cos(phase)
            cy=cy+span*fracture*.17*sin(phase*1.3)
            if echo then radius=radius+span*fracture*(.46+.33*bend) end
        end
        local px,py=cx+radius*v.x,cy+radius*v.y
        if layer==2 then
            if echo then
                local arc=ease(.4+.9*cos(phase*.6+3*v.y-2*v.x))
                mesh.Color(222,141,255,math.floor(145*gain*rim[j]*arc))
            else mesh.Color(234,228,255,math.floor(190*gain*rim[j]*v.light)) end
            mesh.Position(Vector(px,py,0))
            mesh.TexCoord(0,.5,.5); mesh.AdvanceVertex()
        else
            local shift=-span*gain*ray[j]*(fracture and 1+.47*fracture or 1)
            sample(px,py,px+shift*(v.x-.21*v.y),py+shift*(v.y+.21*v.x),w,h)
        end
    end
    strip(#stops,point)
end
function P.StopSwap()
    hook.Remove('RenderScreenspaceEffects',transit)
end
function P.StartSwap(t,dest,cue,emergency)
    -- Reliable state may precede the origin snapshot. Latch sound and
    -- refraction on the first frame in the new space, never move the view.
    local started
    local function begin(at)
        started=at
        if cue then cue() end
    end
    if not dest or LocalPlayer():GetPos():DistToSqr(dest)<28^2 then begin(t) end
    hook.Add('RenderScreenspaceEffects',transit,function()
        local now,p=CurTime(),LocalPlayer()
        if not IsValid(p) or not p:Alive() then P.StopSwap(); return end
        if not started then
            if now-t>.3 then P.StopSwap(); return end
            if p:GetPos():DistToSqr(dest)>(28+(now-t)*p:GetVelocity():Length())^2 then return end
            begin(now)
        end
        local age=now-started
        local duration=emergency and .33 or .224
        if age<0 or age>=duration then P.StopSwap(); return end
        prepare()
        local w,h=ScrW(),ScrH()
        local r0=math.sqrt(w*w+h*h)*.62
        cam.Start2D()
        local fade=1-ease((age-.17)/(duration-.17))
        peripheral(w,h,(.4+.6*sin(math.pi*age/duration))*fade*(emergency and 1.28 or 1))
        scene()
        for layer=1,2 do
            if layer==2 then render.SetMaterial(pearl) end
            for i=0,2 do
                local u=(age-i*.034)/.156
                if u>=0 and u<1 then
                    local r=r0*(.053+.947*u/(2.4-1.4*u))
                    local gain=(.4+.6*ease(u/.28))*(1-ease((r/r0-.91)/.09))
                    if gain>.001 then
                        local fracture=emergency and fade
                        local phase=age*83+i*2.35
                        section(w,h,r,u,layer,gain,fracture,phase)
                        if fracture and layer==2 and i~=1 then section(w,h,r,u,layer,gain,fracture,phase,true) end
                    end
                end
            end
        end
        cam.End2D()
    end)
end

-- Two offset samples of a single frame, never a feedback buffer. Keep
-- the entire frame equally exposed and leave the player's angles alone.
local shockId='BZ.Parallel.Shock'
local shock
local grade={
    ['$pp_colour_addr']=0,['$pp_colour_addg']=0,['$pp_colour_addb']=0,
    ['$pp_colour_mulr']=0,['$pp_colour_mulg']=0,['$pp_colour_mulb']=0,
    ['$pp_colour_brightness']=0,['$pp_colour_contrast']=1,['$pp_colour_colour']=1
}
local function intensity(t)
    return (shock.initial+(1-shock.initial)*ease((t-shock.start)/.48))*ease((shock.finish-t)/1.15)
end
function P.StopShock()
    if not shock then return end
    hook.Remove('RenderScreenspaceEffects',shockId)
    shock=nil
end
local cols,rows=12,18
local lattice={}
local function shockFrame()
    local t,p=CurTime(),LocalPlayer()
    if not IsValid(p) or not p:Alive() or t>=shock.finish then P.StopShock(); return end
    local strength=intensity(t)
    if strength<=0 then return end
    prepare()
    grade['$pp_colour_colour']=1-.32*strength
    DrawColorModify(grade)
    local w,h=ScrW(),ScrH()
    local scale=h*strength
    local sep=scale*(.0055+.0025*cos(t*4.6))
    for j=0,rows do
        local y=j/rows
        local wave=sin(y*14-t*3.1)
        local slip=scale*(.003*wave+.004*sin(y*25+t*4)*cos(y*8-t*2)^12)
        for i=0,cols do
            local x=i/cols
            local index=j*(cols+1)+i
            local v=lattice[index] or {}
            lattice[index]=v
            v.x,v.y=x*w,y*h
            v.u=v.x+slip+scale*.003*sin(x*11+y*7+t*2.7)
            v.v=v.y+scale*.0025*cos(x*10+y*5-t*3.5)
            v.dx,v.dy=sep*(1+.27*wave),sep*.42*sin(y*8+t*4)
        end
    end
    cam.Start2D()
    scene()
    for pass=1,2 do
        local ghost=pass==2
        if ghost then
            shutter:SetTexture('$basetexture',render.GetScreenEffectTexture())
            render.SetMaterial(shutter)
        end
        local alpha=math.floor(62*strength)
        local function vertex(k)
            local v=lattice[k]
            if ghost then
                mesh.Color(235,219,255,alpha)
                sample(v.x,v.y,v.u+v.dx,v.v+v.dy,w,h)
            else sample(v.x,v.y,v.u,v.v,w,h) end
        end
        mesh.Begin(MATERIAL_QUADS,rows*cols)
        for j=0,rows-1 do
            for i=0,cols-1 do
                local k=j*(cols+1)+i
                vertex(k); vertex(k+1); vertex(k+cols+2); vertex(k+cols+1)
            end
        end
        mesh.End()
    end
    cam.End2D()
end
net.Receive('bz_pp_shock',function()
    local t,finish=CurTime(),net.ReadFloat()
    if finish<=t then P.StopShock(); return end
    local initial=shock and intensity(t) or 0
    if not shock then hook.Add('RenderScreenspaceEffects',shockId,shockFrame) end
    shock={start=t,finish=finish,initial=initial}
end)
