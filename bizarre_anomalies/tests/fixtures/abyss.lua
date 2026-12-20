-- Real Revenant entry points, deterministic movement and collision doubles.
-- No Source physics, bullets or live medicine in this fixture.
return function(R,s,q,step,check)
    local p=s.p
    local previous,trace,hull=player.GetAll,util.TraceLine,util.TraceHull
    local use=p.GetUseEntity
    local occluded=false
    player.GetAll=function() return {p,q} end
    p.GetUseEntity=function() end
    p.pressing=true
    local function cast() return R.Use(s,'abyss',CurTime()) end
    local function wait(seconds)
        local n=math.ceil(seconds/.025)
        for _=1,n do step(seconds/n) end
    end
    local function shoot(i,amount)
        local e=s.eyes[i].e
        R.HitEye(e,{GetDamage=function() return amount end})
        return e
    end
    q.organism.rlegamputated=nil; q.organism.llegamputated=nil
    util.TraceLine=function(t)
        if occluded then return {Hit=true,HitWorld=true,HitPos=t.endpos} end
        return {Hit=true,HitPos=t.endpos,Entity=q}
    end
    check(cast() and s.eyes.phase==1 and not s.cd.abyss,'pair acquire')
    hook.Run('KeyRelease',p,IN_USE)
    check(not s.eyes and not s.cd.abyss,'key release costs nothing')
    occluded=true
    check(not cast(),'blocked acquisition')
    occluded=false
    check(cast(),'acquire again')
    occluded=true; wait(.1)
    check(s.eyes and s.eyes.q==q,'grace')
    wait(.1)
    check(not s.eyes and not s.cd.abyss,'grace expires')
    occluded=false
    check(cast(),'acquire for launch')
    wait(1.23)
    check(s.eyes.phase==2 and math.abs(s.cd.abyss-CurTime()-35)<.04,'starts cooldown at launch')
    occluded=true
    local right=shoot(1,14)
    check(right:Health()==1 and right.valid,'per eye health')
    shoot(1,1)
    check(not right.valid and s.eyes[2].state==2,'right independently destroyed')
    shoot(2,15)
    check(not s.eyes and not IsValid(q.FakeRagdoll) and not cast(),'interception prevents grab')
    step(36)
    occluded=false
    q.organism.llegamputated=true
    check(cast() and s.eyes[1] and not s.eyes[2],'one leg')
    wait(1.25)
    local start=q.pos
    q.pos=Vector(8000,0,0)
    wait(6.1)
    check(not s.eyes,'six second hunt bound')
    q.pos=start; step(35)
    q.organism.rlegamputated=true
    check(not cast(),'no feet')
    q.organism.llegamputated=nil; q.organism.rlegamputated=nil
    check(cast(),'new pair')
    wait(1.25); occluded=true; wait(.76)
    local a=s.eyes
    check(a and a.phase==3 and a[1].state==3 and a[2].state==3,'both arrive through obstruction')
    check(a.rag==q.FakeRagdoll and hook.Run('Should Fake Up',q)==false and not q.organism.otrub,'native hold')
    local body=q.FakeRagdoll
    local obj={valid=true,speed=Vector(),GetMass=function() return 7 end,
        GetPos=function() return q.pos+Vector(0,0,38) end, IsMotionEnabled=function() return true end,
        GetVelocity=function(self) return self.speed end,
        ApplyForceCenter=function(self,v) self.speed=self.speed+v/self:GetMass() end}
    body.GetPhysicsObjectCount=function() return 1 end
    body.GetPhysicsObjectNum=function() return obj end
    util.TraceHull=function() return {Hit=true,Fraction=.05} end
    wait(.45)
    check(obj.speed:Length()==0,'no accumulated wall impulse')
    util.TraceHull=function() return {Hit=false} end
    wait(.025)
    check(obj.speed.x<0 and obj.speed:Length()<=16.26,'mass-normalised acceleration')
    wait(.75)
    check(obj.speed:Length()<=280.001,'speed limit')
    wait(a.ends-CurTime()-.005)
    shoot(1,15); shoot(2,15)
    check(not s.eyes and hook.Run('Should Fake Up',q)==nil,'both destroyed before expiry')
    step(36)
    check(not q.organism.rlegamputated and not q.organism.llegamputated,'saved both legs')
    occluded=false
    check(cast(),'acquire existing body')
    wait(2)
    check(s.eyes.rag==body,'reuse existing body')
    shoot(2,15)
    step(4.01)
    check(not s.eyes and q.organism.rlegamputated and not q.organism.llegamputated,'surviving right only')
    q.organism.rlegamputated=nil; step(35)
    check(cast(),'last cast')
    wait(2.1); step(4.01)
    check(not s.eyes and q.organism.rlegamputated and q.organism.llegamputated,'both survive')
    q.organism.rlegamputated=nil; q.organism.llegamputated=nil
    q.FakeRagdoll=nil
    util.TraceHull=hull; util.TraceLine=trace; p.GetUseEntity=use; player.GetAll=previous
end
