-- Only bz_rev_visions recipients allocate the tunnel, sample the world and
-- hear the score. No control, camera origin or global soundfade changes.
local R=BZ.Revenant
local id='BZ.Revenant.Descent'
local lite=CreateClientConVar('bz_rev_requiem_lite','0',true,false,
    'Reduce FINAL REQUIEM layers and disable framebuffer distortion',0,1)
local score='schultz/requiem/descent.wav'
local textures={}
local scene,screen,start,voice
local function sprite(key,x,y,w,h,ang,a)
    surface.SetMaterial(textures[key])
    surface.SetDrawColor(255,255,255,255*a)
    surface.DrawTexturedRectRotated(x,y,w,h,-ang)
end
local function capture()
    if not screen then
        screen=CreateMaterial('bz_requiem_warp','UnlitGeneric',{
            ['$basetexture']='_rt_FullFrameFB',['$ignorez']='1',['$nocull']='1',['$vertexcolor']='1',['$vertexalpha']='1'
        })
    end
    render.UpdateScreenEffectTexture()
    screen:SetTexture('$basetexture',render.GetScreenEffectTexture())
end
local rim={}
local function edge(i,x,y)
    local pt=rim[i]
    if not pt then pt=Vector(); rim[i]=pt end
    pt.x=x; pt.y=y
end
local middle
local function unveil(cx,cy,n,w,h)
    local function vertex(p)
        mesh.Position(p)
        mesh.TexCoord(0,p.x/w,p.y/h)
        mesh.Color(255,255,255,255)
        mesh.AdvanceVertex()
    end
    middle=middle or Vector()
    middle.x=cx; middle.y=cy
    render.SetMaterial(screen)
    mesh.Begin(MATERIAL_TRIANGLES,n)
    for i=1,n do
        vertex(middle); vertex(rim[i]); vertex(rim[i%n+1])
    end
    mesh.End()
end
local function warp(t,w,h,f)
    capture()
    surface.SetMaterial(screen)
    surface.SetDrawColor(255,255,255,255)
    local step=1/64
    for i=0,63 do
        local y=i*step
        local dy=y-.5
        local zoom=1+f*(.36-.9*dy*dy)
        local u=(1-1/zoom)*.5+f*.017*math.sin(17*y+7*t)
        surface.DrawTexturedRectUV(0,h*y,w,h*step+1,u,.5+dy/zoom,u+1/zoom,.5+(dy+step)/zoom)
    end
end
local function prepare()
    for _,k in ipairs({'chasm','current','miasma','vessels','void','tissue','blood','ember','honey',
        'glaze','glow','lids','maw','pupil','rift','sclera','socket'}) do
        textures[k]=Material('bizarre_anomalies/requiem/'..k..'.png','smooth mips')
    end
    local project=include('bizarre/revenant/cl_descent.lua')
    scene=project({sprite=sprite,warp=warp,capture=capture,edge=edge,unveil=unveil})
end
local grade={
    ['$pp_colour_addr']=0,['$pp_colour_addg']=0,['$pp_colour_addb']=0,
    ['$pp_colour_mulr']=0,['$pp_colour_mulg']=0,['$pp_colour_mulb']=0,
    ['$pp_colour_contrast']=1
}
local function mix(t)
    local x=math.Clamp(math.min(t/.55,(R.C.film-t)/1.45),0,1)
    return x*x*(3-2*x)
end
local function colour()
    local t=CurTime()-start
    if t<0 or t>=R.C.film or t>.72 and t<4.5 then return end
    local f=mix(t)
    if t>=5.5 and lite:GetFloat()==0 then DrawSharpen(.36*f,.75*f) end
    grade['$pp_colour_colour']=1-.94*f
    grade['$pp_colour_brightness']=-.08*f
    DrawColorModify(grade)
end
local function duck(data)
    if data.SoundName==score or data.OriginalSoundName==score then return end
    local t=CurTime()-start
    if t<=0 or t>=R.C.film then return end
    local hush=math.Clamp((t-3.45)*4,0,1)*math.Clamp((5.48-t)*2,0,1)
    data.Volume=(data.Volume or 1)*(1-mix(t)*(.79+.21*hush))
    return true
end
local function draw()
    scene(CurTime()-start,ScrW(),ScrH(),lite:GetFloat()>0)
end
function R.StopDescent()
    if not start then return end
    start=nil
    hook.Remove('RenderScreenspaceEffects',id)
    hook.Remove('DrawOverlay',id)
    hook.Remove('EntityEmitSound',id)
    if voice then voice:Stop(); voice=nil end
end
function R.StartDescent(t)
    if start then return end
    if not scene then prepare() end
    start=t
    local p=LocalPlayer()
    if IsValid(p) and file.Exists('sound/'..score,'GAME') then
        voice=CreateSound(p,score)
        if voice then voice:SetSoundLevel(0); voice:PlayEx(.68,100) end
    end
    hook.Add('RenderScreenspaceEffects',id,colour)
    hook.Add('DrawOverlay',id,draw)
    hook.Add('EntityEmitSound',id,duck)
end
