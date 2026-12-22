local P=BZ.Paradox
local sponge,stone,screen
local frame,remaining,arcs
local abs,sin,cos=math.abs,math.sin,math.cos
local function ease(t)
    t=math.Clamp(t,0,1)
    return t*t*(3-2*t)
end
local function solid(x,y,z)
    return abs(x)<=1 and abs(y)<=1 and abs(z)<=1 and abs(x)+abs(y)+abs(z)>1
end
-- A single reusable level-one Menger mesh. Discard shared faces and light
-- recessed walls amethyst, with an almost black shell and a narrow rim.
local function build()
    stone=CreateMaterial('bz_pp_obsidian','UnlitGeneric',{
        ['$basetexture']='vgui/white',['$vertexcolor']='1',['$vertexalpha']='1',
        ['$nocull']='1',['$translucent']='1',['$ignorez']='0'
    })
    local axes={Vector(1,0,0),Vector(0,1,0),Vector(0,0,1)}
    local vertices={}
    local function face(o,i,sign)
        local n=axes[i]*sign
        local c=o+n*.5
        local inside=abs(c:Dot(n))<1.4
        local u,v=axes[i%3+1]*.5,axes[(i+1)%3+1]*.5
        local tint=inside and Color(76,29,127) or Color(4+i*3,2+i,9+i*6)
        local rim=inside and Color(142,66,201) or Color(48,24,85)
        for _,corner in ipairs({-u-v,u-v,u+v,-u-v,u+v,v-u}) do
            vertices[#vertices+1]={pos=(c+corner)/3,normal=n,color=corner:Dot(v)>0 and tint or rim,u=0,v=0}
        end
    end
    for x=-1,1 do for y=-1,1 do for z=-1,1 do
        if solid(x,y,z) then
            local o=Vector(x,y,z)
            for i,axis in ipairs(axes) do
                for sign=-1,1,2 do
                    local q=o+axis*sign
                    if not solid(q.x,q.y,q.z) then face(o,i,sign) end
                end
            end
        end
    end end end
    sponge=Mesh(stone)
    sponge:BuildFromTriangles(vertices)
end
function P.FreeFold()
    if sponge then sponge:Destroy(); sponge=nil end
end
local function lightning(a,b,phase,gain,light)
    local axis=(a-b):GetNormalized()
    local right=axis:Cross(EyeAngles():Forward()):GetNormalized()
    local up=axis:Cross(right)
    local nodes={}
    for i=0,10 do
        local d=i*.1
        local k=sin(math.pi*d)
        nodes[i+1]=LerpVector(d,a,b)+(right*sin(i*27.4+phase)*3.1+up*cos(i*17.5+phase)*2.1)*k
    end
    render.SetMaterial(light)
    for layer=1,2 do
        local col=layer==1 and Color(107,26,255,170*gain) or Color(239,180,255,248*gain)
        render.StartBeam(#nodes)
        for i,p in ipairs(nodes) do render.AddBeam(p,layer==1 and 2.8 or .47,(i-1)/10,col) end
        render.EndBeam()
    end
end
function P.Fold(origin,t,seed,after,light,frameAxes)
    if frame~=FrameNumber() then frame=FrameNumber(); remaining=66; arcs=6 end
    if remaining<=0 then return end
    if not sponge then build() end
    local pull=ease((t-.14)/.86)
    local axis=frameAxes and frameAxes.axis
    -- First split the two silhouettes into parallel facets, then wind
    -- their streams in opposite directions and stretch along the crease.
    local near=EyePos():DistToSqr(origin)<720^2
    local count=math.min(remaining,after and 16 or near and 32 or 12)
    local blend=render.GetBlend()
    local last
    local step=t<.345 and 0 or t<.742 and 1 or 2
    local beat=step==0 and .16 or step==1 and .52 or .95
    local pulse=not after and ease(1-abs(t-beat)/.115) or 0
    for i=1,count do
        local phase=i*2.39996+seed*.61
        local f=.5+.5*sin(i*91+seed)
        local k=after and (1-t)^2 or ease((t-f*.2)*5)*(1-pull*.89)
        if k>.015 then
            local a=phase+(i%3==0 and -1 or 1)*(after and t*1.6 or t*2.5+pull*3.1)
            local p
            if axis then
                local side=i%2==0 and 1 or -1
                local depth=sin(phase*4.3)
                local u=ease((t-.12*f)/(.98-.12*f))
                local spin=side*(u*5.7+depth*.7)
                local across,vertical=sin(phase)*13,depth*39
                local strand=side*(frameAxes.width*(1-u)+sin(u*math.pi)*depth*10)
                p=origin+axis*strand+
                    frameAxes.across*((across*cos(spin)-vertical*sin(spin))*(1-u))+
                    frameAxes.rise*((vertical*cos(spin)+across*sin(spin))*(1-u))
            else
                local ring=sin(math.pi*ease(t*1.42))*(1-t)
                local r=after and (1-t)*2+ring*(9+f*21) or (28+f*38)*(1-pull)
                p=origin+Vector(cos(a)*r,sin(a)*r,sin(phase*4.3+t*2.4)*r*.63)
            end
            local scale=(3.1+5*f)*k
            local m=Matrix()
            m:Translate(p); m:Rotate(Angle(a*41,phase*89-t*135,a*33))
            local stretch=after and (1-t)*.65 or sin(pull*math.pi)*.86
            m:Scale(Vector(scale*(1+stretch),scale*(1-stretch*.66),scale))
            render.SetMaterial(stone)
            render.SetBlend(blend*math.min(1,k*3))
            cam.PushModelMatrix(m)
            sponge:Draw()
            cam.PopModelMatrix()
            remaining=remaining-1
            if near and pulse>0 and step>=0 and step<3 and arcs>0 and last and (i==4+step or i==12+step) then
                lightning(last,p,phase+step*17,pulse,light)
                arcs=arcs-1
            end
            last=p
        end
    end
    render.SetBlend(blend)
end

-- Bend the existing scene texture only inside a tapered disc. UVs return
-- exactly to their undistorted values at the boundary, including at the
-- edges of the viewport. One projection per view, even for multiple pulls.
local function warp(x,y,r,amount)
    render.UpdateScreenEffectTexture()
    local tex=render.GetScreenEffectTexture()
    if not screen then
        screen=CreateMaterial('bz_pp_fold_rt','UnlitGeneric',{
            ['$basetexture']=tex:GetName(),['$nocull']='1',['$ignorez']='1'
        })
    end
    screen:SetTexture('$basetexture',tex)
    local w,h=ScrW(),ScrH()
    local function point(i,j)
        local u,v=i/9-1,j/9-1
        local f=math.max(0,1-u*u-v*v)^2*amount
        mesh.Position(Vector(x+u*r,y+v*r,0))
        mesh.TexCoord(0,math.Clamp((x+r*(u+(u*.81-v*.45)*f))/w,0,1),
            math.Clamp((y+r*(v+(v*.81+u*.45)*f))/h,0,1))
        mesh.AdvanceVertex()
    end
    render.SetMaterial(screen)
    mesh.Begin(MATERIAL_QUADS,18*18)
    for i=0,17 do for j=0,17 do
        point(i,j); point(i+1,j); point(i+1,j+1); point(i,j+1)
    end end
    mesh.End()
end
function P.ScreenFold(fx)
    local best,center,power
    local now,eye=CurTime(),EyePos()
    for _,a in ipairs(fx) do
        if a.merge or a.fusion then
            local t=now-a.start-(a.fusion and a.span or 0)
            if t>-.55 and t<.34 then
                local pos=a.center or a.pos+Vector(0,0,35)
                local d=pos:Distance(eye)
                local strength=(1-ease((d-85)/500))*ease((t+.55)/.55)*(1-ease(math.max(0,t)/.34))
                if strength>(power or .01) and (pos-eye):Dot(EyeAngles():Forward())>0 then
                    if now>=(a.checkSight or 0) then
                        local ray=util.TraceLine({start=eye,endpos=pos,mask=MASK_SHOT,
                            filter={LocalPlayer(),a.e,a.body}})
                        a.exposed=not ray.Hit and not ray.StartSolid
                        a.checkSight=now+.06
                    end
                    if a.exposed then best,center,power=d,pos,strength end
                end
            end
        end
    end
    if not best then return end
    local p=center:ToScreen()
    local w,h=ScrW(),ScrH()
    local r=h*math.Clamp(125/math.max(1,best),.16,.78)
    if not p.visible or p.x< -r or p.y< -r or p.x>w+r or p.y>h+r then return end
    cam.Start2D()
    warp(p.x,p.y,r,power)
    cam.End2D()
end
