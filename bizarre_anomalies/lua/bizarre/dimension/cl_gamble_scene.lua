-- Only the two invited clients build this set. The test room keeps its
-- neutral inspection lighting. No networked props, light entities or particles.
local D=BZ.Dimension
local C={}
D.Scene=C
local X,Y,Z=Vector(1,0,0),Vector(0,1,0),Vector(0,0,1)
local id='BZ.Pocket.Pendant'
local materials,dust
local function palette(mat)
    if materials then return end
    materials={
        mat('pit',{}),
        mat('aggregate',{'concrete/concretewall002a','concrete/concretewall001a','models/props_wasteland/concretewall064b'}),
        mat('planks',{'wood/woodfloor001a','wood/woodwall001a','models/props_c17/furniturewood001a','metal/metalwall001a'}),
        mat('iron',{'metal/metalwall001a','models/props_c17/metalladder001','metal/metalwall003a'}),
        mat('pendant',{})
    }
    dust=Material('sprites/light_glow02_add')
end
local function warmth(n)
    return Color(n,n*.77,n*.51)
end
local function concrete(n)
    return Color(n,n,n+1)
end
-- The diffuse of the panels and planks is baked at the vertices so a
-- shadow-depth cap, absent map lightmaps or a flashlight cannot bleach it.
local function shell(s,q,t)
    local r,h=s.size/2,D.heights[s.size]
    local o=s.center
    local depth=Color(3,3,4)
    for _,axis in ipairs({X,Y,X*-1,Y*-1}) do
        local n=Vector(axis.y,-axis.x,0)
        local p=o-(axis+n)*r
        q(t[1],p-(axis+n+Z)*2,axis,Z,n,2*r+4,h+4,depth)
        for i=0,5 do
            local u=i*r/3
            local a=concrete(12-(i-3)^2)
            local b=concrete(12-(i-2)^2)
            q(t[2],p+axis*u,axis,Z,n,r/3,74,depth,depth,b,a,u,0)
            q(t[2],p+axis*u+Z*74,axis,Z,n,r/3,h-74,a,b,depth,depth,u,74)
        end
    end
    local corner=o-(X+Y)*r
    q(t[1],corner+Z*h,Y,X,Z*-1,s.size,s.size,depth)
    -- Low bounce with a contact shadow directly under the trestle.
    local function floor(x,y)
        local v=math.exp(-(x*x+y*y)/7900)
        local shade=math.min(1,math.max(math.abs(x),math.abs(y))/37)^3
        local bounce=52*v*shade
        return Color(4+bounce,4+.77*bounce,5+.51*bounce)
    end
    local edges={-r,-125,-84,-50,-32,0,32,50,84,125,r}
    for i=1,#edges-1 do
        for j=1,#edges-1 do
            local x,y,a,b=edges[i],edges[j],edges[i+1],edges[j+1]
            q(t[2],o+X*x+Y*y,X,Y,Z,a-x,b-y,floor(x,y),floor(a,y),floor(a,b),floor(x,b),x,y)
        end
    end
end
local function furniture(s,q,t)
    local z=D.RR.tableZ
    local o=s.center
    local function box(x,y,h,w,d,l,top,face)
        local p=o+Vector(x,y,h)
        q(t[4],p+Z*l,X,Y,Z,w,d,top)
        q(t[4],p,X,Z,Y*-1,w,l,face)
        q(t[4],p+X*w,Y,Z,X,d,l,face)
        q(t[4],p+X*w+Y*d,X*-1,Z,Y,w,l,face)
        q(t[4],p+Y*d,Y*-1,Z,X*-1,d,l,face)
    end
    for _,i in ipairs({-1,1}) do
        for _,j in ipairs({-1,1}) do
            box(29*i-1.6,26*j-1.6,0,3.2,3.2,z-3,warmth(33),warmth(22))
        end
        box(29*i-1,-27,6,2,54,1.3,warmth(39),warmth(16))
    end
    box(-35,-31,z-3,70,62,2.88,warmth(25),warmth(89))
    local function light(x,y,k)
        return warmth(k*(.43+.56*math.exp(-(x*x+y*y)/920)))
    end
    for j=0,5 do
        local y=-30+10*j
        local tint=240-9*((j*5)%4)
        for i=-4,3 do
            local x=i*8.5
            q(t[3],o+Vector(x,y,z),X,Y,Z,8.5,9.88,light(x,y,tint),light(x+8.5,y,tint),
                light(x+8.5,y+10,tint),light(x,y+10,tint),x+j*17,y+j*42)
        end
    end
    for _,side in ipairs({-1,1}) do
        box(34.5*side-.5,-31,z-.15,1,62,.3,warmth(134),warmth(63))
        box(-34,30.5*side-.5,z-.15,68,1,.3,warmth(127),warmth(67))
        for _,y in ipairs({-27,-9,9,27}) do
            box(34.5*side-.3,y-.3,z+.15,.6,.6,.12,warmth(192),warmth(69))
        end
    end
end
-- Revolve a continuous profile about the cord. Shade, reflector and bulb share a local origin at the ceiling suspension point.
local function pendant(s,t)
    local height=D.heights[s.size]
    local function ring(mesh,r1,z1,r2,z2,c1,c2)
        local function v(i,r,z,c)
            local a=math.pi*i/12
            local normal=Vector(math.cos(a),math.sin(a),0)
            return {pos=normal*r+Z*(z-height),normal=normal,u=i/24,v=z/128,color=c}
        end
        for i=0,23 do
            local a,b,c,d=v(i,r1,z1,c1),v(i+1,r1,z1,c1),v(i+1,r2,z2,c2),v(i,r2,z2,c2)
            local n=#mesh
            mesh[n+1],mesh[n+2],mesh[n+3]=a,b,c
            mesh[n+4],mesh[n+5],mesh[n+6]=a,c,d
        end
    end
    local profile={{.32,height+1,19},{.32,139,23},{3,138,41},{3,132,27},
        {5,131,54},{7,128,42},{14,121,29},{14.4,120.4,94},{14.4,119,38},
        {13.7,119,201},{6,127,245},{2,127,215}}
    for j=2,#profile do
        local a,b=profile[j-1],profile[j]
        ring(t[5],a[1],a[2],b[1],b[2],warmth(a[3]),warmth(b[3]))
    end
    local white=Color(255,244,208)
    ring(t[5],2,127,3,121,warmth(239),white)
    ring(t[5],3,121,1,118,white,white)
    ring(t[5],1,118,.01,117.9,white,white)
    -- No translucent cone in front of the camera. Its six discrete
    -- alpha steps covered the far wall, especially with HDR enabled.
    -- The projected spot and falloff still light the table and players.
end
local function haze(s,depth,sky)
    if depth or sky or not D.view or not s.scene or not D.Inside(s,EyePos(),12) then return end
    local a=s.scene
    render.SetMaterial(dust)
    local t=CurTime()
    for i,p in ipairs(a.dust) do
        local pos=p+Vector(1.7*math.sin(t*.51+i),math.cos(t*.8+i*4),2*math.cos(t*.59+i*3))
        render.DrawSprite(pos,.32,.32,a.tint)
    end
end
function C.Build(s,q,mat)
    palette(mat)
    local t={{},{},{},{},{}}
    shell(s,q,t)
    furniture(s,q,t)
    if s.wordwar then D.WordBoard.Build(s,q,t) end
    pendant(s,t)
    for i,list in ipairs(t) do
        local m=Mesh()
        s.meshes[i]=m
        m:BuildFromTriangles(list)
    end
    local a={matrix=Matrix(),dust={},tint=Color(241,194,139,50),nextLight=0}
    s.scene=a
    a.matrix:SetTranslation(s.center+Z*D.heights[s.size])
    for i=1,17 do
        local theta=i*2.4
        a.dust[i]=s.center+Vector(math.cos(theta)*i,math.sin(theta)*i,48+(i*29)%61)
    end
    hook.Add('PostDrawTranslucentRenderables',id,function(depth,sky) haze(s,depth,sky) end)
end
function C.Draw(s)
    for i=1,4 do
        render.SetMaterial(materials[i])
        s.meshes[i]:Draw()
    end
    render.SetMaterial(materials[5])
    cam.PushModelMatrix(s.scene.matrix)
    s.meshes[5]:Draw()
    cam.PopModelMatrix()
    if s.wordwar then D.WordBoard.Draw(s) end
end
function C.Light(s)
    local a,t=s.scene,CurTime()
    if a.nextLight>t then return end
    a.nextLight=t+.03
    local length=D.heights[s.size]-118
    local tilt=Angle(1.3*math.sin(t*1.72)*74/length,0,.68*math.cos(t*1.46)*74/length)
    a.matrix:SetAngles(tilt)
    local down=tilt:Up()*-1
    local bulb=s.center+Z*D.heights[s.size]+down*length
    if not a.started then
        a.started=true
        a.spot=ProjectedTexture()
        if IsValid(a.spot) then
            a.spot:SetTexture('effects/flashlight001')
            a.spot:SetColor(Color(255,191,128))
            a.spot:SetBrightness(1.8)
            a.spot:SetFOV(114)
            a.spot:SetNearZ(3)
            a.spot:SetFarZ(146)
            a.spot:SetEnableShadows(true)
        end
    end
    local dim=s.wordwar and D.WordBoard.Light(s,t) or 1
    if IsValid(a.spot) then
        if s.wordwar and a.dim~=dim then a.spot:SetBrightness(1.8*dim);a.dim=dim end
        a.spot:SetPos(bulb)
        a.spot:SetAngles(down:Angle())
        a.spot:Update()
    end
    local l=DynamicLight(32590)
    if l then
        l.pos=bulb+down*36
        l.r,l.g,l.b=255,202,155
        l.size=125;l.decay=0;l.brightness=1.38*dim;l.dietime=t+.14
    end
end
function C.Free(s)
    hook.Remove('PostDrawTranslucentRenderables',id)
    if IsValid(s.scene.spot) then s.scene.spot:Remove() end
    local l=DynamicLight(32590)
    if l then l.dietime=CurTime() end
    s.scene,s.board=nil,nil
end
