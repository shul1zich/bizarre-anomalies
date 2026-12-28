-- One shared screen copy for all visible wall contacts. Keep depth testing
-- on: a ripple is attached to the real face, never projected through cover.
local D=BZ.Diver
local id='BZ.Diver.Faces'
local sin,cos,pi=math.sin,math.cos,math.pi
local ripple,screen,film,stone
local waves,polar={},{}
local function lens(name,hud)
    return CreateMaterial(name,'UnlitGeneric',{
        ['$basetexture']=render.GetScreenEffectTexture():GetName(),
        ['$ignorez']=hud and '1' or '0',['$nocull']='1',
        ['$vertexalpha']='1',['$vertexcolor']='1',['$translucent']='1'})
end
local function vertex(pt,u,v,a)
    mesh.Position(pt)
    mesh.TexCoord(0,u,v)
    mesh.Color(255,255,255,a)
    mesh.AdvanceVertex()
end
local function ripplePoint(v,i,j)
    local a,b=v[i],v[j]
    vertex(a.inner,a.u,a.v,0)
    vertex(a.mid,a.mu,a.mv,a.alpha)
    vertex(b.mid,b.mu,b.mv,b.alpha)
    vertex(b.inner,b.u,b.v,0)
    vertex(a.mid,a.mu,a.mv,a.alpha)
    vertex(a.outer,a.u,a.v,0)
    vertex(b.outer,b.u,b.v,0)
    vertex(b.mid,b.mu,b.mv,b.alpha)
end
local segments=32
local function contact(r,t,w,h)
    local k=math.min(1,(t-r.start)/.78)
    local f=1-(1-k)^3
    local energy=math.min(1,k*12)*(1-k)^1.3
    local points=r.points
    for index=1,segments do
        local v=points[index]
        local d=polar[index]
        local axis=r.right*(d.x*(7+23*f))+r.up*(d.y*(26+17*f))
        local center=r.pt+axis*(1+.045*sin(d.phase+k*6))
        local j=center:ToScreen()
        local scale=math.min(.075,14/r.distance)
        v.inner=center-axis*.42
        v.mid=center; v.outer=center+axis*.3
        v.u=math.Clamp(j.x/w,0,1); v.v=math.Clamp(j.y/h,0,1)
        v.mu=math.Clamp(v.u+scale*.16*d.x*energy,.002,.998)
        v.mv=math.Clamp(v.v+scale*.08*d.y*energy,.002,.998)
        v.alpha=math.floor(220*energy)
    end
    render.SetMaterial(ripple)
    mesh.Begin(MATERIAL_QUADS,segments*2)
    for i=1,segments do ripplePoint(points,i,i%segments+1) end
    mesh.End()
    render.SetMaterial(film)
    mesh.Begin(MATERIAL_QUADS,segments)
    for i=1,segments do
        local a,b=points[i],points[i%segments+1]
        local alpha=math.floor(90*energy*(.55+.45*sin(polar[i].phase+5*k)))
        vertex(a.mid,0,0,alpha); vertex(b.mid,1,0,alpha)
        vertex(b.mid+(b.outer-b.mid)*.18,1,1,0)
        vertex(a.mid+(a.outer-a.mid)*.18,0,1,0)
    end
    mesh.End()
end
local function drawWaves(depth,sky,sky3d)
    if depth or sky or sky3d then return end
    local eye,w,h=EyePos(),ScrW(),ScrH()
    local copied=false
    for _,r in ipairs(waves) do
        local delta=eye-r.pt
        if delta:Dot(r.normal)>30 and delta:LengthSqr()<1250^2 then
            local pixel=r.pt:ToScreen()
            if pixel.visible and pixel.x>=-60 and pixel.x<=w+60 and pixel.y>=-60 and pixel.y<=h+60 then
                if not copied then
                    render.UpdateScreenEffectTexture()
                    ripple=ripple or lens('bz_diver_ripple',false)
                    film=film or CreateMaterial('bz_diver_edge','UnlitGeneric',{['$basetexture']='vgui/white',
                        ['$vertexcolor']='1',['$vertexalpha']='1',['$translucent']='1',['$nocull']='1'})
                    copied=true
                end
                r.distance=delta:Length()
                contact(r,CurTime(),w,h)
            end
        end
    end
end
function D.ClearWaves()
    waves={}
    hook.Remove('Think',id)
    hook.Remove('PostDrawTranslucentRenderables',id)
end
local function expire()
    local t=CurTime()
    for i=#waves,1,-1 do
        if t-waves[i].start>=.78 then table.remove(waves,i) end
    end
    if not waves[1] then D.ClearWaves() end
end
net.Receive('bz_diver_wave',function()
    local pos,n=net.ReadVector(),net.ReadNormal()
    if pos:DistToSqr(EyePos())>1250^2 then return end
    local points={}
    for i=1,segments do
        if not polar[i] then
            local rad=2*pi*i/segments
            polar[i]={x=cos(rad),y=sin(rad),phase=rad*3}
        end
        points[i]={}
    end
    if not waves[1] then
        hook.Add('PostDrawTranslucentRenderables',id,drawWaves)
        hook.Add('Think',id,expire)
    elseif #waves>=6 then table.remove(waves,1) end
    local axis=math.abs(n.z)>.95 and Vector(0,1,0) or vector_up
    waves[#waves+1]={pt=pos,normal=n,right=n:Cross(axis),up=axis,start=CurTime(),points=points}
end)

-- A shallow refracting band at the screen edges. No framebuffer feedback
-- or screen copy while the opaque mineral layer covers the camera.
local corners={{-1,-1},{1,-1},{1,1},{-1,1}}
local function edge(i,r,k,gain,w,h)
    local c=corners[i]
    local x,y=c[1]*r,c[2]*r
    local scale=1-gain*.022*sin(r*11-k*14)
    local u=math.Clamp(.5+.5*x*scale,0,1)
    local v=math.Clamp(.5+.5*y*scale,0,1)
    vertex(Vector(w*(.5+.5*x),h*(.5+.5*y),0),u,v,math.floor(gain*205))
end
local function distort(w,h,k,strength)
    render.UpdateScreenEffectTexture()
    screen=screen or lens('bz_diver_film',true)
    render.SetMaterial(screen)
    mesh.Begin(MATERIAL_QUADS,16)
    for i=1,4 do
        for j=0,3 do
            local r=.64+j*.09
            local a=strength*j/4
            local b=strength*(j+1)/4
            edge(i,r,k,a,w,h); edge(i%4+1,r,k,a,w,h)
            edge(i%4+1,r+.09,k,b,w,h); edge(i,r+.09,k,b,w,h)
        end
    end
    mesh.End()
end
-- Refract only the mineral sample on the opaque stretch. Adjacent quads
-- share vertices. Their phase is distance, so backing up unwinds the bend.
local strips={}
local function strata(w,h,k,u,v,span,y)
    local previous
    for i=0,12 do
        local x=i/12
        local step=strips[i]
        if not step then
            step={top={},bottom={}}
            if previous then step.quad={previous.top,step.top,step.bottom,previous.bottom} end
            strips[i]=step
        end
        local amount=(x*2-1)^4
        local dx=.013*amount*sin(i*1.6-12*k)
        local dy=.036*amount*cos(i*.9+10*k)
        local a,b=step.top,step.bottom
        a.x=x*w; b.x=a.x; a.y=0; b.y=h
        a.u=u+x*span+dx; b.u=a.u-dx*2
        a.v=v+dy; b.v=v+y-dy
        if previous then surface.DrawPoly(step.quad) end
        previous=step
    end
end
function D.Matter(q,level,k)
    if level<=0 then return end
    local w,h=ScrW(),ScrH()
    if level<1 then distort(w,h,k,4*level*(1-level)) end
    stone=stone or Material('bizarre_anomalies/diver/strata.png','smooth noclamp')
    local look=EyeAngles():Forward()
    local lateral=q.vertical and look.x or q.dir:Cross(vector_up):Dot(look)
    local u=.14+.045*lateral
    local v=.14-.04*look.z
    -- Two mineral layers at different depths. The parallax reverses with
    -- progress and comes to rest if the player stops in the material.
    local z=.69-.16*k
    local ratio=math.min(1,2*h/w)
    local y=z*ratio
    local alpha=math.floor(level*255)
    surface.SetDrawColor(15,25,34,alpha)
    surface.DrawRect(0,0,w,h)
    if stone:IsError() then return end
    surface.SetMaterial(stone)
    surface.SetDrawColor(255,255,255,alpha)
    strata(w,h,k,u+(q.vertical and 0 or .08*k),v+(q.vertical and .19 or .11)*k,z,y)
    surface.SetDrawColor(191,226,240,math.floor(78*level))
    local span=.27+.22*k
    u=.32-.20*k+.09*lateral
    v=.32-.14*k-.08*look.z
    surface.DrawTexturedRectUV(0,0,w,h,u,v+span*ratio,u+span,v)
end
