-- Load only from schultz.lua with the upstream source fixture. Real Z-City
-- FireBullet, FireLuaBullets, Damage, bulletHit, callbackBullet and optional
-- PhysBullet. Only the engine (including geometry) and visuals are simulated.
return function(t)
    local S=BZ.Schultz
    local rev,p,base,check=t.rev,t.p,t.base,t.check
    local function yes() return true end
    local function no() return false end
    local function noop() end
    local function zero() return 0 end
    function GetConVar() return {GetInt=zero,GetFloat=function() return 1 end,GetBool=no} end
    function IsFirstTimePredicted() return true end
    bit={band=function(a,b) return a & b end}
    AMMO_INTERPRET_PLRDAMAGE_AS_DAMAGE_TO_PLAYER=1; AMMO_FORCE_DROP_IF_CARRIED=2
    FIRE_BULLETS_FIRST_SHOT_ACCURATE=1; FIRE_BULLETS_DONT_HIT_UNDERWATER=2
    MASK_WATER=32; MAT_CONCRETE=67; MAT_METAL=77; MAT_WOOD=87
    MAT_COMPUTER=1; MAT_VENT=2; MAT_GRATE=3; MAT_FLESH=4; MAT_ALIENFLESH=5
    MAT_SAND=6; MAT_DIRT=7; MAT_FOLIAGE=8; MAT_TILE=9; MAT_SLOSH=10; MAT_PLASTIC=11; MAT_GLASS=12
    local entity={}
    BZNativeDispatch(base,entity,noop)
    local mt=getmetatable(Vector())
    mt.GetNormal=mt.GetNormalized
    function mt:Mul(n) self.x=self.x*n; self.y=self.y*n; self.z=self.z*n end
    function mt:Normalize() self:Mul(1/self:Length()) end
    armsbones={}; hg.amputeetable={}; hg.bonetohitgroup={}; hg.ragdollFake={}
    gs={random={SetSeed=noop,RandomFloat=zero}}
    util.PointContents=zero
    util.DistanceToLine=function(src) return 0,src-Vector(10) end
    util.QuickTrace=function(src,delta) return util.TraceLine({start=src,endpos=src+delta}) end
    game.GetAmmoData=function() return {flags=0,force=100,dmgtype=DMG_BULLET,tracer=0,npcdmg=0,plydmg=0} end
    local previousDamage=DamageInfo
    function DamageInfo()
        local d=previousDamage()
        d.SetAttacker=function(self,a) self.att=a end
        d.GetAttacker=function(self) return self.att end
        d.SetInflictor=function(self,w) self.inf=w end
        d.GetInflictor=function(self) return self.inf end
        d.GetDamage=function(self) return self.amount end
        return d
    end
    local oldTimer=timer.Simple
    local queue={}
    timer.Exists=no
    timer.Simple=function(delay,cb) if delay==0 then queue[#queue+1]=cb end end
    local function flush()
        for i=1,20 do
            if #queue==0 then return end
            local q=queue; queue={}
            t.tick(.015)
            for _,cb in ipairs(q) do cb() end
        end
        error('unbounded continuation')
    end
    local results
    local world={valid=true,IsPlayer=no,IsNPC=no,IsVehicle=no,IsWorld=yes,DispatchTraceAttack=noop}
    local victim={valid=true,organism={},IsPlayer=yes,IsNPC=no,IsVehicle=no,IsWorld=no,
        GetBoneName=function() return 'Chest' end,TranslatePhysBoneToBone=zero}
    function victim:DispatchTraceAttack(d,tr)
        assert(tr.HitGroup==5 and d.att==p)
        results.hits=results.hits+1
        results.damage=d.amount
        results.inf=d.inf
        results.entry=d.inf and d.inf.bullet
    end
    local invalid={valid=false}
    -- Intersect the actual start/end of each forward ray and reverse exit
    -- query with the same set of solid slabs. No scripted "exit succeeded".
    local function geometry(solids)
        return function(q)
            local a,b=q.start.x,q.endpos.x
            local dir=b>=a and 1 or -1
            local best=math.abs(b-a)
            local tr={StartPos=q.start,HitPos=q.endpos,Hit=false,Fraction=1,StartSolid=false,
                AllSolid=false,Normal=Vector(dir),HitNormal=Vector(-dir),Entity=invalid,PhysicsBone=1}
            for _,slab in ipairs(solids) do
                local lo,hi=slab[1],slab[2]
                local inside=a>lo and a<hi
                local dist=inside and 0 or (dir==1 and lo-a or a-hi)
                if dist>=0 and dist<best then
                    best=dist
                    tr.Hit=true; tr.Entity=slab[3]; tr.HitGroup=5; tr.MatType=slab[4] or MAT_CONCRETE
                    tr.StartSolid=inside; tr.AllSolid=inside and b>lo and b<hi
                    tr.HitPos=q.start+Vector(dir*dist); tr.Fraction=dist/math.abs(b-a)
                end
            end
            local obj=results.bullet
            if obj and obj.PenetratingStartPos and dir<0 and tr.Hit and not tr.StartSolid and not results.reverse then
                results.reverse={entity=tr.Entity,x=tr.HitPos.x}
            end
            return tr
        end
    end
    p.IsValid=yes; p.GetMD5Seed=zero; p.suiciding=false; p.startsuicide=0
    p.GetPhysicsObjectNum=no
    p.GetBoneMatrix=no
    p.GetAngles=Angle
    p.GetNWFloat=zero; p.IsSuperAdmin=no
    p.FakeRagdoll:GetPhysicsObjectNum(0).ApplyForceCenter=noop
    local matrix=p.FakeRagdoll.GetBoneMatrix
    p.FakeRagdoll.GetBoneMatrix=function(q,i) local m=matrix(q,i); m.GetAngles=Angle; return m end
    local function prepare(w)
        w.IsValid=yes; w.EntIndex=function() return 1 end
        w.GetNWEntity=no; w.GetMuzzleAtt=function() return {} end
        w.ShouldUseFakeModel=no; w.WorldModel_Transform=noop
        w.FireLuaBullets=entity.FireLuaBullets
        w.GetWeaponEntity=rev.GetWeaponEntity; w.GetTrace=rev.GetTrace
    end
    prepare(rev)
    local function reference(name,profile)
        local w={valid=true,GetOwner=function() return p end,GetClass=function() return name end,
            Primary=table.Copy(profile.Primary),NumBullet=profile.NumBullet,PostFireBullet=base.PostFireBullet}
        prepare(w)
        return w
    end
    local ptrd=reference('weapon_ptrd',BZPtrd)
    local ptrs=BZPtrs and reference('weapon_ptrs',BZPtrs)
    local oldRun=hook.Run
    local physID='HG.Plugin.List[PhysBullet].Hooks[BulletPostSetup]'
    local physicalMode=false
    local plugin=t.plugin
    local oldPluginRun=plugin.RunHook
    BZInstallReplacement(plugin)
    local oldGlobal=GetGlobalBool
    function GetGlobalBool(k) return k=="PhysBullets_ReplaceDefault" and physicalMode end
    plugin.RunHook=function(_,event,b)
        if event=='BulletPostSetup' then
            results.physical=results.physical+1
            results.bullet=b
            if t.hooks[physID] then t.hooks[physID](b) end
            local orig=b.OnStopped
            b.OnStopped=function(obj,pos,reason,tr)
                results.stop=reason
                if orig then return orig(obj,pos,reason,tr) end
            end
        end
    end
    plugin.SurfaceHardness={[MAT_CONCRETE]=.9,[MAT_WOOD]=.5}
    local function drain()
        flush()
        local b=results.bullet
        if not b then return end
        for i=1,380 do
            if b.Removed then break end
            t.tick(FrameTime())
            b:Think()
            flush()
        end
        assert(b.Removed and results.stop,'no terminal native event')
    end
    function hook.Run(event,w,b)
        if event=='hg_CanDestroyDoor' then return oldRun(event,w) end
        if event=='EntityFireBullets' then
            if w==rev then
                local spread=b.Spread
                assert(isvector(spread) and spread[1]==spread.x and spread[2]==spread.y,
                    'non-vector in external EntityFireBullets listener')
            end
            if b.penetrated==0 then results.roots=results.roots+1 end
            local row=('%d@%.1f/%.4f/%.4f'):format(b.penetrated,b.Src.x,b.Damage,b.Penetration)
            results.path[#results.path+1]=row
            assert(b.Num==1 and b.AmmoType==S.C.sixAmmo and b.Callback==hg.bulletHit)
            assert(not b.Hit and not b.DieOnHit and not b.BZSchultz)
        end
        if event=='PostEntityFireBullets' and w==rev then w.bullet=nil end
        if t.hooks[event] then t.hooks[event](w,b) end
        if event=='EntityFireBullets' and physicalMode then return BZReplacePhysical(w,b) end
    end
    local function settle()
        t.tick(31)
        if t.watch['BZ.Schultz.Six'] then t.watch['BZ.Schultz.Six']() end
        assert(not next(t.watch))
    end
    local normalPost=rev.PostFireBullet
    local function run(w,solids)
        settle()
        results={path={},hits=0,roots=0,physical=0}
        t.setTrace(geometry(solids))
        p.held=w
        if w==rev then
            rev:InsertAmmo()
            local rotations=t.s.ricochets
            assert(S.Use(t.s,'six',CurTime()))
            local start=CurTime()
            rev:Shoot()
            assert(rev.Primary==t.ordinary and not rev.NumBullet and not rev.bullet)
            assert(rev:Clip1()==0 and S.Rounds(rev)==0 and t.s.cd.six==start+30)
            assert(rotations==t.s.ricochets)
        else
            base.FireBullet(w)
        end
        drain()
        if w==rev then
            assert(rev.Primary==t.ordinary and not rev.bullet and not rev.UsePhysBullets
                and rev.PostFireBullet==normalPost and not rev.BZShotSix and not rev.BZShotSpecial)
        end
        assert(results.roots==1 and results.physical==(physicalMode and w~=rev and 1 or 0))
        results.signature=table.concat(results.path,' > ')
        return results
    end
    local function compare(label,solids,expected)
        local a=run(ptrd,solids)
        local b=ptrs and run(ptrs,solids)
        local c=run(rev,solids)
        check(a.hits==expected and c.hits==expected and a.damage==c.damage and a.signature==c.signature and a.stop==c.stop,label..' PTRD vs SIX')
        if b then check(a.hits==b.hits and b.damage==c.damage and b.signature==c.signature and b.stop==c.stop,label..' PTRS vs SIX') end
        if c.hits==1 and not physicalMode then
            check(c.inf==rev and c.entry and c.entry.AmmoType==S.C.sixAmmo,label..' native hit metadata')
        end
        print('[B32 replay]',label,ptrs and 'PTRD=PTRS=SIX' or 'PTRD=SIX',c.signature,'target',c.hits,c.stop or '',c.reverse and 'reverse x='..c.reverse.x or '')
    end
    local near={{320,332,world},{380,404,victim,MAT_FLESH}}
    local path=os.getenv('BZ_SIX_BASELINE')
    if path then
        settle()
        t.setTrace(geometry(near))
        p.held=rev
        results={hits=0,roots=0,physical=0,path={}}
        local legacy=setmetatable({active={},Sync=noop},{__index=S})
        local env=setmetatable({BZ={Schultz=legacy}},{__index=_G})
        assert(loadfile(path,'t',env))()
        local s={p=p,gun=rev,cd={},bullets={},form=1,reasons={}}
        legacy.FireSix(s,{src=Vector(260,0,39),dir=Vector(1),filter={p,rev,p.FakeRagdoll}})
        drain()
        print('[B32 replay] v0.13.5 / wall','target',results.hits,results.stop,results.reverse and results.reverse.x)
        check(results.physical==1 and results.roots==0 and results.hits==0 and results.reverse
            and results.reverse.entity==victim,'v0.13.5 native reverse trace skips target')
    end
    compare('direct',{{380,404,victim,MAT_FLESH}},1)
    p.FakeRagdoll=nil
    S.InputTick(t.s,CurTime())
    local standing=run(rev,near)
    check(standing.hits==1 and p.FakeRagdoll and standing.inf==rev and standing.entry.ShockMultiplier==1,
        'standing SIX retains the firing SWEP across backlash and delayed continuation')
    S.InputTick(t.s,CurTime())
    local printer,diagnostics=print,{}
    print=function(tag,id,name,stage,detail,...)
        if tag~='[SCHULTZ B32]' then return printer(tag,id,name,stage,detail,...) end
        diagnostics[name..' '..stage..' '..tostring(detail)]=true
    end
    S.debug=true
    S.WatchSix()
    compare('one wall',near,1)
    check(diagnostics['weapon_ptrd FireLuaBullets exit'] and diagnostics[rev:GetClass()..' FireLuaBullets exit']
        and (not ptrs or diagnostics['weapon_ptrs FireLuaBullets exit']),'debug reports real follow-up per class')
    compare('two walls',{{320,332,world},{360,370,world,MAT_WOOD},{500,510,victim,MAT_FLESH}},1)
    compare('no exit',{{320,610,world},{680,704,victim,MAT_FLESH}},0)
    compare('empty',{},0)
    t.mount(nil)
    compare('PTRD fallback',near,1)
    t.mount(BZPtrs)
    local oldBlast=t.blastCount()
    local door=t.door
    door.IsVehicle=no; door.IsWorld=no; door.IsNPC=no; door.IsPlayer=no; door.DispatchTraceAttack=noop
    run(rev,{{320,332,door,MAT_WOOD}})
    check(t.blastCount()==oldBlast+1,'actual traced door callback once')
    physicalMode=true
    for _,rifle in ipairs({ptrd,ptrs}) do
        check(run(rifle,{{380,404,victim,MAT_FLESH}}).stop=='organism','native replacement direct')
        local old=run(rifle,near)
        check(old.hits==0 and old.stop=='distance','reference reproduces reverse trace failure')
    end
    local fixed=run(rev,near)
    check(fixed.hits==1 and fixed.inf==rev and fixed.physical==0,'SIX keeps native callback with replacement enabled')
    check(run(rev,{{320,332,world},{360,370,world,MAT_WOOD},{500,510,victim,MAT_FLESH}}).hits==1,
        'every delayed segment opts out of the replacement')
    local blasts=t.blastCount()
    run(rev,{{320,332,door,MAT_WOOD}})
    check(t.blastCount()==blasts+1,'door without SWEP cache and replacement enabled')
    check(diagnostics['weapon_ptrd stop distance'] and diagnostics['weapon_ptrd stop organism'],'replacement logs terminal event')
    printer('[B32 replay] replacement enabled / wall: reference 0, SIX 1, door 1, missing SWEP cache')
    physicalMode=false
    settle()
    S.debug=false
    S.WatchSix()
    print=printer
    check(not t.hooks.PostEntityFireBullets and not t.hooks[physID],'debug observers detached')
    -- Real subsequent PrimaryShoot + FireBullet, after a fresh load.
    local shots,post=0,0
    local previous=hook.Run
    function hook.Run(event,w,b)
        if event=='EntityFireBullets' then
            assert(b.AmmoType==S.C.ammo and b.Damage==40 and w==rev and not b.Hit)
            shots=shots+1
        elseif event~='PostEntityFireBullets' then return previous(event,w,b) end
    end
    hg.ammotypeshuy[S.C.ammo].BulletSettings.Penetration=5.8
    rev.PostFireBullet=function() post=post+1 end
    t.setTrace(geometry({}))
    rev:InsertAmmo()
    rev:Shoot()
    flush()
    check(shots==1 and post==1 and rev:Clip1()==5 and S.Rounds(rev)==5 and rev.bullet.AmmoType==S.C.ammo,
        'normal native shot after SIX, exactly one ordinary chamber spent')
    rev.PostFireBullet=normalPost
    if BZRequiemAmmo and os.getenv('BZ_FORM_I_ONLY')~='1' then
        local first=SWEP
        SWEP={}
        include('bizarre/sh_revenant.lua')
        include('weapons/weapon_bz_schultz_ii/shared.lua')
        local R=BZ.Revenant
        local profile={Primary={Ammo=R.C.ammo,Force=70,Damage=70,Spread=0},NumBullet=1}
        hg.ammotypeshuy[R.C.ammo]={BulletSettings=BZRequiemAmmo}
        local stock=reference(R.C.base,profile)
        local personal=reference(R.C.class,profile)
        personal.FireBullet=SWEP.FireBullet
        SWEP=first
        local function replay(w)
            results={hits=0}
            p.held=w
            local pen
            function hook.Run(event,weapon,b)
                if event=='EntityFireBullets' then
                    assert(weapon==w and b.AmmoType==R.C.ammo)
                    if b.penetrated==0 then pen=b.Penetration end
                end
            end
            t.setTrace(geometry({{320,375,world},{450,475,victim,MAT_FLESH}}))
            if w==personal then w:FireBullet() else base.FireBullet(w) end
            flush()
            return pen,results.hits
        end
        local native,stopped=replay(stock)
        local prev=BZ.Suppressed
        local muted=false
        BZ.Suppressed=function(q) return muted and q==p end
        local enhanced,passed=replay(personal)
        muted=true
        local off,blocked=replay(personal)
        muted=false
        local back,hit=replay(personal)
        BZ.Suppressed=prev
        check(off==native and blocked==0 and back==enhanced and hit==1,'FINAL REQUIEM pauses enhancement then restores access')
        local untouched,again=replay(stock)
        check(native==untouched and untouched==BZRequiemAmmo.Penetration and
            enhanced==native*R.C.penetrationMultiplier,'personal FireBullet multiplier and unchanged WFA')
        check(stopped==0 and passed==1 and again==0,'native callbacks: same test slab, stock vs personal vs stock')
        print('[REQUIEM replay] Z-City FireBullet + synthetic geometry, target hits',stopped,passed,again)
        p.held=rev
    end
    timer.Simple=oldTimer
    hook.Run=oldRun
    plugin.RunHook=oldPluginRun
    GetGlobalBool=oldGlobal
    DamageInfo=previousDamage
end
