-- Two reusable surfaces. The iris, slit and reflection sit on separate
-- curved caps in the eye's local frame, never on a camera-facing panel.
local R=BZ.Revenant
local A=R.C.abyss
local sin,cos,pi=math.sin,math.cos,math.pi
local art,globe,cornea={}
local function material(name)
    if art[name] then return art[name] end
    local source=Material('bizarre_anomalies/requiem/'..name..'.png','smooth mips')
    local texture=source:GetTexture('$basetexture')
    if not texture then art[name]=source; return source end
    local mat=CreateMaterial('bz_abyss_'..name,'UnlitGeneric',{
        ['$basetexture']=texture:GetName(),
        ['$translucent']='1',['$vertexalpha']='1',['$vertexcolor']='1',['$nocull']='1',['$ignorez']='0'
    })
    art[name]=mat
    return mat
end
local function surfaceMesh(full)
    local obj=Mesh()
    local n,m=32,full and 20 or 8
    local function vertex(i,j)
        local a,b=i*pi*(full and 1 or .31)/m,j*2*pi/n
        local y,z=sin(a)*cos(b),sin(a)*sin(b)
        local f=full and .33 or .5/sin(.31*pi)
        mesh.Position(Vector(cos(a),y,z))
        mesh.TexCoord(0,.5+y*f,.5-z*f)
        mesh.Color(255,255,255,255)
        mesh.AdvanceVertex()
    end
    mesh.Begin(obj,MATERIAL_TRIANGLES,n*m*2)
    for i=0,m-1 do
        for j=0,n-1 do
            vertex(i,j); vertex(i+1,j); vertex(i+1,j+1)
            vertex(i,j); vertex(i+1,j+1); vertex(i,j+1)
        end
    end
    mesh.End()
    return obj
end
hook.Add('OnReloaded','BZ.Abyss.Release',function()
    if globe then globe:Destroy(); cornea:Destroy(); globe,cornea=nil,nil end
end)
local function layer(surface,name,pos,ang,x,y,z)
    local matrix=Matrix()
    matrix:SetTranslation(pos); matrix:SetAngles(ang); matrix:SetScale(Vector(x,y,z))
    render.SetMaterial(material(name))
    cam.PushModelMatrix(matrix)
    surface:Draw()
    cam.PopModelMatrix()
end
local smoke=Color(110,44,55,168)
local cord=Color(89,20,28,246)
local shine=Color(255,110,44,66)
local function sinew(p,ang,leg,r,t)
    local v=leg or p-ang:Forward()*r*3.3
    local y,z=ang:Right()*r,ang:Up()*r
    render.SetMaterial(material('tissue'))
    for i=1,6 do
        render.StartBeam(8)
        for j=0,7 do
            local u=j/7
            local spread=(1-u)*.74+.08
            local k=i*4.2+t*2+u*3
            local node=p+(v-p)*u+(y*sin(k)+z*cos(k*1.35))*spread
            render.AddBeam(node,r*(.28+sin(i)*.07)*(leg and 1 or 1-u),.15+.7*u,cord)
        end
        render.EndBeam()
    end
end
local function stop(e)
    if e.breath then e.breath:Stop(); e.breath=nil end
end
net.Receive('bz_rev_ash',function()
    local p=net.ReadVector()
    local emitter=ParticleEmitter(p)
    if not emitter then return end
    for i=1,22 do
        local dark=i<=7
        local offset=VectorRand()*(dark and 3 or A.radius)
        local part=emitter:Add(dark and 'particle/particle_smokegrenade' or 'effects/fleck_tile1',p+offset)
        if part then
            part:SetVelocity(dark and offset*5 or -offset*11)
            part:SetGravity(Vector(0,0,dark and 12 or -72))
            part:SetAirResistance(38); part:SetDieTime(math.Rand(.38,.86))
            part:SetStartSize(dark and 7 or 1.7); part:SetEndSize(dark and 18 or .1)
            part:SetStartAlpha(224); part:SetEndAlpha(0)
            part:SetColor(dark and 12 or 141,5,14); part:SetRollDelta(math.Rand(-4,4))
        end
    end
    emitter:Finish()
end)
return function(eye)
    function eye:Initialize() self:SetRenderBounds(Vector(-40,-40,-40),Vector(40,40,40)) end
    function eye:Think()
        if self:IsDormant() or self:GetNWFloat('launch')<=0 or IsValid(self:GetNWEntity('grip')) then
            stop(self)
        elseif not self.breath then
            self.breath=CreateSound(self,R.C.cues.approach)
            if self.breath then self.breath:SetSoundLevel(68); self.breath:PlayEx(.34,116+self:GetNWInt('leg')*7) end
        end
        self:SetNextClientThink(CurTime()+.09)
        return true
    end
    function eye:OnRemove() stop(self) end
    function eye:DrawTranslucent()
        if not globe then globe=surfaceMesh(true); cornea=surfaceMesh(false) end
        local now=CurTime()
        local born=self:GetNWFloat('birth',now)
        local launch=self:GetNWFloat('launch')
        local f=launch>0 and 1 or math.Clamp((now-born)/A.lock,0,1)
        if f<=0 then return end
        local p,ang=self:GetPos(),self:GetAngles()
        local r=A.radius*math.sqrt(f)
        local side=self:GetNWInt('leg')
        local t=now+side*2.7
        local rag=self:GetNWEntity('grip')
        local foot
        if IsValid(rag) then
            local i=rag:LookupBone('ValveBiped.Bip01_'..(side==1 and 'R_Foot' or 'L_Foot'))
            local m=i and rag:GetBoneMatrix(i)
            foot=m and m:GetTranslation()
        end
        local axis=ang:Forward()
        render.SetMaterial(material('miasma'))
        for i=1,4 do
            local k=t*1.9+i*1.55
            render.DrawSprite(p-axis*r*i*.42+Vector(sin(k),cos(k),sin(k*2))*r*.47,r*4,r*3.9,smoke)
        end
        sinew(p,ang,foot,r,t)
        layer(globe,'tissue',p,ang,r,r,r)
        local blink=math.max(0,cos(t*2.2))^135
        local open=math.Clamp((f-.25)*1.6,0,1)*(1-blink)
        if open<.05 then return end
        -- Thin caps slide along the normal as the lids close.
        local base=p+axis*r*(1-open)*.12
        layer(cornea,side==1 and 'ember' or 'honey',base,ang,r*1.02,r*.89,r*.92*open)
        local iris=p+axis*r*.58
        local focus=launch>0 and .44+.25*math.Clamp((now-launch)/.5,0,1) or 1
        layer(cornea,'pupil',iris,ang,r*.48,r*(focus+.07*sin(5*t)),r*.78*open)
        layer(cornea,'glaze',iris+axis*r*.04,ang,r*.47,r*.8,r*.8*open)
        render.SetMaterial(material('glow'))
        render.DrawSprite(p+axis*r*1.1,r*2,r*2*open,shine)
    end
end
