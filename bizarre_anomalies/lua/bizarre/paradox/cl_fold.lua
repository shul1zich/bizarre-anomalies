local P=BZ.Paradox
local stone,screen,pearl
local sponges={}
local frame,remaining,facets,trails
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
-- the nested tunnels. Inner walls catch violet light, outer faces stay dark.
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
        local tint=inside and Color(54,18,94) or Color(4+i*2,3+i,9+i*5)
        local rim=inside and Color(143,75,200) or Color(35,18,62)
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
    for r,m in pairs(sponges) do m:Destroy(); sponges[r]=nil end
end

-- Two oppositely wound sheets. Trails follow the actual helix a fraction
-- of a beat behind the stone, never crossing to a different fragment.
local function orbit(a,o,side,phase,f,t)
    local u=ease((t-.14*f)/(.99-.14*f))
    local spin=phase+side*(1.6*t+4.2*t*t)
    local r=(26+17*f)*(1-u)
    local offset=side*(a.width*(1-u)+sin(phase*4.3)*sin(u*math.pi)*9)
    return o+a.axis*offset+a.across*(cos(spin)*r*.79)+a.rise*(sin(spin)*r),spin
end
local trace=Color(182,120,250)
function P.Fold(origin,t,seed,light,a)
    if not a.axis then return end
    if frame~=FrameNumber() then frame=FrameNumber(); remaining=44; facets=4; trails=6 end
    if remaining<=0 then return end
    local near=EyePos():DistToSqr(origin)<640^2
    local count=math.min(remaining,near and 20 or 9)
    local pull=ease((t-.48)/.52)
    local beat=ease(1-abs(t-.32)/.10)+ease(1-abs(t-.79)/.14)
    for i=1,count do
        local phase=i*2.39996+seed*.61
        local side=i%2==0 and 1 or -1
        local f=.5+.5*sin(i*91+seed)
        local k=ease((t-.06-f*.21)*5)*(1-pull)
        if k>.005 then
            local p,spin=orbit(a,origin,side,phase,f,t)
            local size=(i<=4 and 10+5*f or 3+5*f)*k
            local detail=near and facets>0 and i<=4 and size>5
            local r=detail and 4 or 1
            if not sponges[r] then build(r) end
            if detail then facets=facets-1 end
            local m=Matrix()
            m:Translate(p); m:Rotate(Angle(spin*57,phase*89-t*135,spin*33))
            local stretch=sin(pull*math.pi)*.68
            m:Scale(Vector(size*(1+stretch),size*(1-stretch*.52),size))
            render.SetMaterial(stone)
            cam.PushModelMatrix(m)
            sponges[r]:Draw()
            cam.PopModelMatrix()
            remaining=remaining-1
            if near and trails>0 and i<=5 and k>.08 then
                trails=trails-1
                render.SetMaterial(light)
                render.StartBeam(7)
                for j=0,6 do
                    local u=j/6
                    local v=orbit(a,origin,side,phase,f,t-(1-u)*(.084+.044*beat))
                    trace.a=(104+102*beat)*u*k
                    render.AddBeam(v,.06+u*k*(1.5+beat),u,trace)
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
-- Build the sampling grid once per selected lens. At its rim the mapping
-- is exactly the identity. The inner caustic contracts with the bodies.
local function warp(x,y,r,amount,phase,rift)
    scene()
    local w,h=ScrW(),ScrH()
    local n=rift and 16 or 24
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
            local ring=1-ease(abs(d-(.28-.21*phase))/.14)
            local pinch=1.05+.55*ring
            local turn=.27+.36*phase
            du,dv=u*pinch-v*turn,v*pinch+u*turn
        end
        sample(px,py,px+r*f*du,py+r*f*dv,w,h)
    end
    mesh.Begin(MATERIAL_QUADS,n*n)
    for i=0,n-1 do for j=0,n-1 do
        point(i,j); point(i+1,j); point(i+1,j+1); point(i,j+1)
    end end
    mesh.End()
end
local lift=Vector(0,0,35)
function P.ScreenFold(fx)
    local best,center,power,phase,rift
    local now,eye=CurTime(),EyePos()
    for _,a in ipairs(fx) do
        local t=now-a.start
        local split=a.birth or a.dismiss or a.fall
        if a.merge or a.fusion or split then
            local pos=a.center or a.pos+lift
            local d=pos:Distance(eye)
            local strength,u
            if split then
                u=a.birth and t or 1.22-(t-(a.fall and .45 or 0))*.8
                strength=.5*ease(u/.15)*(1-ease((u-.95)/.27))*(.54+.46*ease(1-abs(u-P.lockTime)/.15))
            elseif a.fusion then
                u=ease(t/a.span)
                strength=u
            else
                u=1-ease(t/.86)
                strength=u*u
            end
            strength=strength*(1-ease((d-85)/500))
            if strength>(power or .01) and (pos-eye):Dot(EyeAngles():Forward())>0 then
                if now>=(a.checkSight or 0) then
                    local ray=util.TraceLine({start=eye,endpos=pos,mask=MASK_SHOT,filter={LocalPlayer(),a.e,a.body}})
                    a.exposed=not ray.Hit and not ray.StartSolid
                    a.checkSight=now+.06
                end
                if a.exposed then best,center,power,phase,rift=d,pos,strength,u,split end
            end
        end
    end
    if not best then return end
    cam.Start3D()
    local p=center:ToScreen()
    cam.End3D()
    local w,h=ScrW(),ScrH()
    local r=h*math.Clamp((rift and 49 or 105)/math.max(1,best),.06,rift and .49 or .78)
    if not p.visible or p.x< -r or p.y< -r or p.x>w+r or p.y>h+r then return end
    cam.Start2D()
    warp(p.x,p.y,r,power,phase,rift)
    cam.End2D()
end

-- Owner-only transit. Project three approaching hoops in perspective.
-- Refract only the annuli, then lay a feathered pearl lip on the near edge.
local transit='BZ.Parallel.Transit'
local circle={}
local steps=60
local stops={-1,-.38,0,.24,1}
local ray={0,-.38,1,.46,0}
local rim={0,.09,1,.32,0}
local function hoop(x,y,r,band,gain,lit)
    local w,h=ScrW(),ScrH()
    local function point(i,j)
        local dir=circle[i]
        local radius=r+band*stops[j]
        local px,py=x+dir.x*radius,y+dir.y*radius
        if lit then
            mesh.Position(Vector(px,py,0))
            mesh.TexCoord(0,.5,.5)
            mesh.Color(242,239,255,math.floor(106*gain*rim[j]))
            mesh.AdvanceVertex()
        else
            local d=radius+band*gain*.38*ray[j]
            sample(px,py,x+dir.x*d,y+dir.y*d,w,h)
        end
    end
    mesh.Begin(MATERIAL_QUADS,steps*4)
    for i=1,steps do for j=1,4 do
        point(i,j); point(i+1,j); point(i+1,j+1); point(i,j+1)
    end end
    mesh.End()
end
function P.StopSwap()
    hook.Remove('RenderScreenspaceEffects',transit)
end
function P.StartSwap(t)
    hook.Add('RenderScreenspaceEffects',transit,function()
        local age=CurTime()-t
        if age<0 or age>=.335 or not IsValid(LocalPlayer()) or not LocalPlayer():Alive() then P.StopSwap(); return end
        if not circle[1] then
            for i=1,steps+1 do
                local a=math.pi*2*(i-1)/steps
                circle[i]={x=cos(a),y=sin(a)}
            end
            pearl=CreateMaterial('bz_pp_transit','UnlitGeneric',{
                ['$basetexture']='vgui/white',['$vertexcolor']='1',['$vertexalpha']='1',
                ['$translucent']='1',['$nocull']='1',['$ignorez']='1'
            })
        end
        local w,h=ScrW(),ScrH()
        cam.Start2D()
        for layer=1,2 do
            if layer==1 then scene() else render.SetMaterial(pearl) end
            for i=0,2 do
                local u=(age-i*.06)/.215
                if u>0 and u<1 then
                    local r=h*.14/(1.08-u)
                    local gain=ease(u/.37)*(1-ease((u-.89)/.11))
                    hoop(w*.5,h*.5,r,r*(.042+.085*u*u),gain,layer==2)
                end
            end
        end
        cam.End2D()
    end)
end
