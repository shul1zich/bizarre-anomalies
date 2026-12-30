-- Collision is six server solids. The inside is one closed opaque shell,
-- shared by the standalone room and the trial. No panel model or alpha pass.
local D=BZ.Dimension
local id='BZ.Pocket.Room'
local materials
local function surfaceMaterial(name,paths)
    local base='vgui/white'
    for _,path in ipairs(paths) do
        local mat=Material(path)
        local tex=not mat:IsError() and mat:GetTexture('$basetexture')
        if tex and (not tex.IsError or not tex:IsError()) then base=tex:GetName();break end
    end
    -- Borrow only the diffuse texture, never the map lightmap, translucency,
    -- cubemap or an inherited $alpha from the original Source shader.
    return CreateMaterial('bz_pd_slab_'..name,'UnlitGeneric',{
        ['$basetexture']=base,['$vertexcolor']='1',['$translucent']='0',
        ['$alphatest']='0',['$nocull']='1',['$ignorez']='0'
    })
end
local function palette()
    if materials then return end
    materials={
        surfaceMaterial('solid',{}),
        surfaceMaterial('cast',{'concrete/concretewall001a','concrete/concretewall002a','models/props_wasteland/concretewall064b'}),
        surfaceMaterial('screed',{'concrete/concretefloor001a','concrete/concretefloor003a','concrete/concretewall001a'})
    }
end
local function grey(v) return Color(v*.91,v*.96,v,255) end
local function vertex(pos,n,u,v,c)
    return {pos=pos,normal=n,u=u/192,v=v/192,color=c}
end
local function quad(t,p,x,y,n,w,h,a,b,c,d,u,v)
    u,v=u or 0,v or 0
    local q,r=p+x*w,p+y*h
    local i=#t
    t[i+1]=vertex(p,n,u,v,a)
    t[i+2]=vertex(q,n,u+w,v,b or a)
    t[i+3]=vertex(q+y*h,n,u+w,v+h,c or a)
    t[i+4]=t[i+1]
    t[i+5]=t[i+3]
    t[i+6]=vertex(r,n,u,v+h,d or a)
end
local function build(s)
    if D.Scene and s.id then return D.Scene.Build(s,quad,surfaceMaterial) end
    palette()
    local solid,wall,floor={},{},{}
    local size,center=s.size,s.center
    local r,h=size*.5,D.heights[size]
    local X,Y,Z=Vector(1,0,0),Vector(0,1,0),Vector(0,0,1)
    local shadow,grout,edge=grey(16),grey(33),grey(53)
    -- Seam backing and a second closed shell beyond the near clipping
    -- plane for low ragdoll cameras pressed against a panel.
    local function backing(p,x,y,n,w,height)
        for _,k in ipairs({1,18}) do
            quad(solid,p-(x+y+n)*k,x,y,n,w+2*k,height+2*k,k==1 and grout or shadow)
        end
    end
    local count=math.ceil(size/132)
    local width=size/count
    local rows={0,7,h*.24,h*.56,h*.86,h-6,h}
    local levels={55,75,105,126,150,99,53}
    for _,axis in ipairs({X,Y,X*-1,Y*-1}) do
        local normal=Vector(axis.y,-axis.x,0)
        local p=center-(axis+normal)*r
        backing(p,axis,Z,normal,size,h)
        for i=0,count-1 do
            local u=width*i
            local function tone(j,col)
                local falloff=1-.31*(2*col/count-1)^2
                return grey(levels[j]*falloff)
            end
            for j=1,#rows-1 do
                local v=rows[j]
                local joint=(j==3 or j==5) and .55 or 0
                quad(wall,p+axis*(u+.3)+Z*v,axis,Z,normal,width-.6,rows[j+1]-v-joint,
                    tone(j,i),tone(j,i+1),tone(j+1,i+1),tone(j+1,i),u,v)
            end
        end
        -- Recessed plinth with a narrow reflected edge.
        quad(solid,p+normal*.38,axis,Z,normal,size,5.5,shadow,shadow,grout,grout)
        quad(solid,p+normal*.38+Z*5.5,axis,Z,normal,size,.65,edge)
    end
    local p=center-(X+Y)*r
    local top=p+Z*h
    backing(p,X,Y,Z,size,size)
    backing(top,Y,X,Z*-1,size,size)
    local function spill(i,j)
        local dx,dy=2*i/count-1,2*j/count-1
        return grey(81+56*(1-dx*dx)*(1-dy*dy))
    end
    for i=0,count-1 do
        for j=0,count-1 do
            local u,v=width*i,width*j
            quad(floor,p+X*(u+.2)+Y*(v+.2),X,Y,Z,width-.4,width-.4,
                spill(i,j),spill(i+1,j),spill(i+1,j+1),spill(i,j+1),u,v)
        end
    end
    quad(wall,top,Y,X,Z*-1,size,size,grey(71))
    s.lights={}
    for _,side in ipairs({-1,1}) do
        local origin=top+X*(r+side*size*.21)+Y*(size*.18)
        local function strip(z,w,trim,tint)
            quad(solid,origin-X*(w/2)-Z*z+Y*trim,Y,X,Z*-1,size*.64-2*trim,w,tint)
        end
        strip(1,23,0,shadow)
        strip(2,18,2,grey(104))
        strip(3,14,4,Color(188,210,226))
        strip(4,11,5,Color(231,245,255))
        s.lights[#s.lights+1]=center+X*(side*size*.21)+Z*(h*.77)
    end
    for i,t in ipairs({solid,wall,floor}) do
        local mesh=Mesh()
        s.meshes[i]=mesh
        mesh:BuildFromTriangles(t)
    end
end
function D.FreeRoom(s)
    if not s or not s.meshes then return end
    if s.scene then D.Scene.Free(s) end
    for _,mesh in ipairs(s.meshes) do mesh:Destroy() end
    s.meshes=nil
    -- Don't let a light survive a fast return or a map cleanup.
    if s.lit then
        for i=1,#s.lights do
            local light=DynamicLight(32590+i)
            if light then light.dietime=CurTime() end
        end
        s.lit=nil
    end
end
function D.BuildRoom(s)
    s.meshes={}
    local ok,err=xpcall(build,debug.traceback,s)
    if not ok then
        D.FreeRoom(s)
        ErrorNoHalt('[POCKET] interior: '..tostring(err)..'\n')
        return false
    end
    return true
end
function D.DrawRoom(s)
    if not s.meshes or not D.Inside(s,EyePos(),12) then return false end
    if s.scene then D.Scene.Draw(s);return true end
    for i,mesh in ipairs(s.meshes) do
        render.SetMaterial(materials[i])
        mesh:Draw()
    end
    return true
end
function D.LightRoom(s)
    if not s.meshes or not D.Inside(s,EyePos(),12) then return end
    if s.scene then D.Scene.Light(s);return end
    for i,pos in ipairs(s.lights) do
        local light=DynamicLight(32590+i)
        if light then
            s.lit=true
            light.pos=pos
            light.r,light.g,light.b=216,232,255
            light.brightness=2.1;light.decay=0;light.size=s.size*.75
            light.dietime=CurTime()+.12
        end
    end
end

-- Debug contours belong exclusively to the standalone admin test.
local room
local outline=Color(117,220,255)
local function reset()
    hook.Remove('PostDrawOpaqueRenderables',id)
    hook.Remove('PostDrawTranslucentRenderables',id)
    hook.Remove('Think',id)
    D.FreeRoom(room)
    room=nil
end
D.CloseTest=reset
net.Receive('bz_pd_room',function()
    reset()
    if not net.ReadBool() then return end
    local c,size,debugging=net.ReadVector(),net.ReadUInt(12),net.ReadBool()
    if not D.heights[size] then return end
    room={center=c,size=size}
    if not D.BuildRoom(room) then return end
    hook.Add('Think',id,function() D.LightRoom(room) end)
    hook.Add('PostDrawOpaqueRenderables',id,function(depth,sky)
        if not depth and not sky then D.DrawRoom(room) end
    end)
    if not debugging then return end
    local boxes=D.Panels(c,size)
    hook.Add('PostDrawTranslucentRenderables',id,function(depth,sky)
        if depth or sky or D.Inside(room,EyePos(),0) then return end
        for _,box in ipairs(boxes) do
            render.DrawWireframeBox(box[1],angle_zero,-box[2],box[2],outline,true)
        end
    end)
end)
hook.Add('PreCleanupMap',id,reset)
hook.Add('OnReloaded',id,reset)
hook.Add('ShutDown',id,reset)
